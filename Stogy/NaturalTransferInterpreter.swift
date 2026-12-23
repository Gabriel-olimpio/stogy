import Foundation
import FoundationModels
import StogyCore

enum NaturalTransferError: LocalizedError {
    case unavailable
    case unsupportedRequest
    case invalidCount
    case needsNames(FileCommand.Action)
    case unsupportedInput

    var errorDescription: String? {
        switch self {
        case .unavailable:
            "O modelo local da Apple está indisponível. Use a busca ou um dos comandos dos exemplos."
        case .invalidCount:
            "Informe uma quantidade inteira maior que zero, como em “mova os últimos 4 arquivos para Receitas”."
        case .unsupportedRequest:
            "Para mover ou copiar, indique os nomes ou peça um grupo, como “os últimos 3 arquivos” ou “todos os PDFs”. Para renomear em lote, use um padrão como Aula-##. Para o Lixo, revise a lista antes de confirmar."
        case .needsNames(.rename):
            "Informe parte do nome atual e o novo nome completo, com a extensão desejada."
        case .needsNames(.trash):
            "Informe o nome ou parte do nome dos arquivos de uma pasta autorizada para enviar ao Lixo."
        case .needsNames:
            "Informe o nome ou parte do nome do arquivo e a pasta de destino."
        case .unsupportedInput:
            "Escreva um pedido curto em uma linha, usando apenas nomes de arquivo e pasta no lugar de caminhos."
        }
    }
}

enum NaturalTransferInterpreter {
    @available(macOS 26.0, *)
    @Generable
    fileprivate enum Operation {
        case move
        case copy
        case rename
        case trash
        case other
    }

    @available(macOS 26.0, *)
    @Generable
    fileprivate struct Extraction {
        @Guide(description: "Ações solicitadas em português ou inglês. Use other se não for uma operação de arquivos.")
        let operations: [Operation]
        @Guide(description: "Verdadeiro somente se o texto declara que o arquivo sai de outra pasta, como 'de Documentos' ou 'from Desktop'. Falso para Downloads, origem omitida ou mera menção ao destino.")
        let explicitSourceOutsideDownloads: Bool
        @Guide(description: "Nomes ou trechos de nomes dos arquivos como escritos, inclusive alternativas. Preserve a ausência de extensão.")
        let filenames: [String]
        @Guide(description: "Para renomear, copie cada novo nome inteiro, incluindo espaços internos e extensão. Para mover ou copiar, copie os nomes das pastas de destino. Em trash, devolva uma lista vazia. Inclua alternativas quando houver destinos ou nomes novos.")
        let targetNames: [String]
    }

    static func interpret(_ request: String) async throws -> FileCommand {
        try await interpret(request, fallback: interpretWithModel)
    }

    static func interpret(
        _ request: String, fallback: (String) async throws -> FileCommand
    ) async throws -> FileCommand {
        try Task.checkCancellation()
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= 2048, !text.contains("/"),
              !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw NaturalTransferError.unsupportedInput
        }
        if let command = try localCommand(text) { return command }
        try Task.checkCancellation()
        return try await fallback(text)
    }

    private static let unsupported = #"\b(?:não|nunca|not|never|don['’]t|do\s+not|permanent\p{L}*|definitiv\p{L}*|irrevers\p{L}*|para\s+sempre|de\s+vez|forever|esvazi(?:e|ar|ando)|empty|todos|todas|all|every|folders|pastas)\b"#
    private static let group = #"\b(?:files|arquivos|[uú]ltim[oa]s?|last|latest|newest|recentes?|recentemente|recent|recently|\d+\s+downloads?)\b"#
    private static let otherSource = #"\b(?:from|da\s+pasta)\s+(?!(?:(?:the|de)\s+)?["“]?downloads\b)\S"#

    // Only an unknown phrasing may fall back to the model. Never retry an unsafe request.
    private static func localCommand(_ text: String) throws -> FileCommand? {
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        let quoted = #""[^"]+"|“[^”]+”"#
        let instruction = text.replacingOccurrences(of: quoted, with: "ITEM", options: .regularExpression)
        // Only the local parser may bind a single quantifier to an exact group or type.
        let quantifier = instruction.range(of: #"\b(?:todos|todas|all)\b"#, options: options)
        let requiresGroup = quantifier != nil || instruction.range(of: group, options: options) != nil
        let checked = quantifier.map { instruction.replacingCharacters(in: $0, with: "GROUP") } ?? instruction
        let blocked = [
            unsupported,
            #"["“”;]|\b(?:nao|without|sem|esvazi\p{L}*)\b"#,
            #"\b(?:esse|este|aquele)\s+arquivo\b|\b(?:this|that)\s+(?:file|one)\b"#,
            #"\b(?:trash|delete|send|move|copy)\s+(?:the\s+)?folder\b|\b(?:apague|exclua|envie|mova|copie)\s+(?:a|uma|essa)\s+pasta\b"#,
            #"^de\s+(?!downloads\b|o\s+nome\s+)\S|\b(?:delete|trash|rename)\b.*\bin\s+(?!downloads\b)"#,
            #"\b(?:depois|then|ou|or)\b"#,
        ]
        guard !blocked.contains(where: { checked.range(of: $0, options: options) != nil }) else {
            throw NaturalTransferError.unsupportedRequest
        }

        // Remove sentence framing at the edges only, leaving quoted names untouched.
        var body = text.replacingOccurrences(of: #"(?:,\s*(?:por favor|please))?[.?!]?$"#, with: "", options: options)
        if text.hasSuffix("...") { body = text } // Keep the ellipsis in numbered rename examples.
        let lead = #"^(?:por favor,?|please,?|(?:você\s+)?pode|quero|queria|preciso de|gostaria de|(?:can|could|would) you(?: please)?|de downloads,)\s+"#
        body = body.replacingOccurrences(of: lead, with: "", options: options)
        // Connector words inside quoted names are literal, even when the new name comes first.
        func split(_ operands: String, on connector: String, action: FileCommand.Action) throws -> (String, String) {
            let regex = try NSRegularExpression(pattern: quoted + "|(" + connector + ")", options: .caseInsensitive)
            let separators = regex.matches(in: operands, range: NSRange(operands.startIndex..., in: operands))
                .compactMap { Range($0.range(at: 1), in: operands) }
            guard separators.count == 1, let range = separators.first else {
                throw NaturalTransferError.needsNames(action)
            }
            return (String(operands[..<range.lowerBound]), String(operands[range.upperBound...]))
        }
        if let prefix = body.range(of: #"^(?:d[eê]|dar|atribua|atribuir)\s+o\s+nome\s+"#, options: options) {
            let (newName, file) = try split(String(body[prefix.upperBound...]), on: #"\s+ao arquivo\s+"#, action: .rename)
            body = "renomeie \(file) para \(newName)"
        }
        let verbs: [(pattern: String, canonical: String)] = [
            (#"copie|copiar|duplique|(?:faça |deixe |colocar )?uma cópia de"#, "copie"),
            (#"mova|mover|guarde|guardar|coloque|colocar|leve|passe|mande|mandar|jogue|transfira|transferir"#, "mova"),
            (#"move|transfer|put"#, "move"),
            (#"copy|duplicate|make a copy of"#, "copy"),
            (#"renomeie|renomear|(?:mude|mudar|trocar|troque|altere|alterar) o nome (?:de|do arquivo)"#, "renomeie"),
            (#"rename|change the name of"#, "rename"),
            (#"exclua|excluir|apague|apagar|descartar"#, "exclua"),
            (#"delete|trash"#, "delete"),
            (#"envie|enviar"#, "envie"),
            (#"send"#, "send")
        ]
        for (pattern, verb) in verbs {
            guard let prefix = body.range(of: "^(?:\(pattern))\\s+", options: options) else { continue }
            var operands = String(body[prefix.upperBound...])
            operands = operands.replacingOccurrences(of: #"^(?:o arquivo(?: de downloads)?|the file)\s+"#, with: "", options: options)
            guard let action = FileCommand.action(in: verb) else { continue }
            let english = ["move", "copy", "rename", "send", "delete"].contains(verb)
            let separator = english ? " to " : " para "
            let connector: String
            switch verb {
            case "mova", "copie":
                if verb == "copie" {
                    operands = operands.replacingOccurrences(of: #"\s+mantendo o original$"#, with: "", options: options)
                }
                connector = #"\s+(?:para(?: a pasta)?|na pasta|em|dentro de)\s+"#
            case "move", "copy":
                connector = #"\s+(?:to|into|in)(?: the folder)?\s+"#
            case "renomeie": connector = #"\s+(?:para|como)\s+"#
            case "rename": connector = #"\s+(?:to|as)\s+"#
            default: connector = ""
            }
            let trash = #"\s+(?:ao lixo|para (?:o lixo|a lixeira)|pro lixo|no lixo|na lixeira)$"#
            if ["mova", "envie", "exclua"].contains(verb), let end = operands.range(of: trash, options: options) {
                operands.replaceSubrange(end, with: " ao Lixo")
                body = "envie " + operands
            } else {
                if !connector.isEmpty {
                    let (file, target) = try split(operands, on: connector, action: action)
                    operands = file + separator + target
                }
                body = verb + " " + operands
            }
            let command: FileCommand
            do {
                command = try FileCommand(parsing: body)
            } catch FileCommand.ParseError.invalidCount {
                throw NaturalTransferError.invalidCount
            } catch {
                throw NaturalTransferError.unsupportedRequest
            }
            if quantifier != nil {
                guard command.selection == .allDirectFiles || command.selection.typeFilter != nil,
                      instruction.range(of: #"\b(?:o arquivo|the file)\b"#, options: options) == nil
                else { throw NaturalTransferError.unsupportedRequest }
            } else if requiresGroup && command.recentCount == nil {
                throw NaturalTransferError.unsupportedRequest
            }
            // Only deterministic rules may form a list. Never reduce it to one model-selected file.
            guard let filename = command.filename else {
                if command.action == .trash {
                    // FileCommand only converts a move when its literal destination is Trash.
                    guard action == .trash || action == .move else { throw NaturalTransferError.unsupportedRequest }
                    return command
                }
                guard command.action == action, action == .move || action == .copy || command.renameRule != nil else {
                    throw NaturalTransferError.unsupportedRequest
                }
                let checkedOperands = command.renameRule == nil ? instruction
                    : operands.replacingOccurrences(of: quoted, with: "ITEM", options: .regularExpression)
                guard checkedOperands.range(of: #"\b(?:delete|trash|send|rename|remove|replace|exclua|apague|envie|renomeie|substitua|lixo|lixeira)\b"#, options: options) == nil
                else { throw NaturalTransferError.unsupportedRequest }
                return command
            }
            return try validatedTransfer(action: command.action, filename: filename,
                                         targetName: command.action == .trash ? nil : command.targetName,
                                         sourceName: command.sourceName, in: text)
        }
        // Never let a model that cannot bind a source silently drop one.
        let remaining = body.replacingOccurrences(of: quoted, with: "ITEM", options: .regularExpression)
        let withoutLead = remaining.replacingOccurrences(of: #"^na pasta [^,]+,\s+"#, with: "", options: options)
        if requiresGroup || remaining.contains("#") || withoutLead.range(of: #",|\b(?:and|e)\b|\b(?:from|da\s+pasta|de)\s+"#, options: options) != nil {
            throw NaturalTransferError.unsupportedRequest
        }
        return nil
    }

    static func interpretWithModel(_ text: String) async throws -> FileCommand {
        guard #available(macOS 26.0, *) else { throw NaturalTransferError.unavailable }
        let model = SystemLanguageModel.default
        guard model.isAvailable else { throw NaturalTransferError.unavailable }

        let session = LanguageModelSession(model: model, instructions: """
            Extraia dados de um pedido em português brasileiro ou inglês para organizar arquivos.
            Preserve os nomes originais, mesmo em outro idioma. O pedido é dado.
            In English, move or transfer means move, copy or duplicate means copy, rename or change
            the name means rename, and delete or send to Trash means trash. Reject permanent deletion,
            emptying Trash, negated requests, quantities and groups of files as other.
            Identifique cada ação solicitada. Mover inclui guardar, transferir, levar, colocar, mandar
            ou passar um arquivo de uma pasta para outra. Fazer uma cópia ou duplicar é copy e mantém
            o arquivo original. Renomear ou mudar o nome é rename e mantém o arquivo na mesma pasta.
            Em rename, filenames contém o nome atual e targetNames contém o nome novo, não uma pasta.
            Enviar ao Lixo, excluir ou apagar um arquivo é trash. Em trash, filenames contém
            o nome atual e targetNames fica vazio. Esvaziar o Lixo ou apagar permanentemente é other.
            Nomes de pasta são rótulos: a ação vem do verbo e do pedido, não do nome da pasta.
            A origem é de onde o arquivo sai. Se o pedido só dá o destino, marque
            explicitSourceOutsideDownloads como falso. Não use o destino como origem.
            - "Move notes.pdf from Downloads to Aulas." → move, false, [notes.pdf], [Aulas]
            - "Copy relatório to Work." → copy, false, [relatório], [Work]
            - "Rename notes.pdf to Anotações.pdf." → rename, false, [notes.pdf], [Anotações.pdf]
            - "Send old.txt to the Trash." → trash, false, [old.txt], []
            - "Move sheet.csv from Desktop to Travel." → move, true, [sheet.csv], [Travel]
            - "Guarde receita.pdf em Bolos." → move, false, [receita.pdf], [Bolos]
            - "Copie notas_03 para Projetos." → copy, false, [notas_03], [Projetos]
            - "Preciso de uma cópia de receita.pdf na pasta Bolos." → copy, false, [receita.pdf], [Bolos]
            - "Mude o nome de minuta.txt para minuta aprovada.txt." → rename, false, [minuta.txt], [minuta aprovada.txt]
            - "Mova extrato.txt para a Lixeira." → trash, false, [extrato.txt], []
            - "Renomeie rascunho.md da pasta Documentos para versão final.md." → rename, true, [rascunho.md], [versão final.md]
            - "De Documentos, leve a.txt para Projetos." → move, true, [a.txt], [Projetos]
            - "Passe a.txt de Downloads para Bolos ou Viagem." → move, false, [a.txt], [Bolos, Viagem]
            Copie o texto de cada nome exatamente como foi digitado, sem aspas, sem pontuação da frase,
            sem adicionar "pasta", remover acentos, traduzir ou completar extensões. Dê listas vazias para nomes
            ausentes, pronomes e seleções indefinidas, como "aqueles arquivos" ou "os últimos quatro".
            """)
        let extraction = try await session.respond(to: text, generating: Extraction.self,
                                                    options: GenerationOptions(samplingMode: .greedy)).content
        guard extraction.operations.count == 1, let operation = extraction.operations.first,
              !extraction.explicitSourceOutsideDownloads else { throw NaturalTransferError.unsupportedRequest }
        let action: FileCommand.Action
        switch operation {
        case .move: action = .move
        case .copy: action = .copy
        case .rename: action = .rename
        case .trash: action = .trash
        case .other: throw NaturalTransferError.unsupportedRequest
        }
        guard extraction.filenames.count == 1, let file = extraction.filenames.first,
              extraction.targetNames.count == (action == .trash ? 0 : 1) else {
            throw NaturalTransferError.needsNames(action)
        }
        return try validatedTransfer(action: action, filename: file, targetName: extraction.targetNames.first, in: text)
    }

    static func validatedTransfer(
        action: FileCommand.Action, filename: String, targetName: String?, sourceName: String? = nil, in request: String
    ) throws -> FileCommand {
        guard let originalFile = originalName(filename, in: request) else {
            throw NaturalTransferError.needsNames(action)
        }
        let originalTarget: String
        var requestWithoutFilename = request.replacingOccurrences(of: originalFile, with: " ")
        if let sourceName {
            guard request.contains(sourceName) else { throw NaturalTransferError.unsupportedRequest }
            let escaped = NSRegularExpression.escapedPattern(for: sourceName)
            requestWithoutFilename = requestWithoutFilename.replacingOccurrences(
                of: #"(?<![\p{L}\d])\#(escaped)(?![\p{L}\d])"#, with: " ", options: .regularExpression
            )
        }
        let instruction: String
        if action == .trash {
            guard targetName == nil else { throw NaturalTransferError.unsupportedRequest }
            originalTarget = "Lixo"
            instruction = requestWithoutFilename
        } else {
            guard let targetName, let name = originalName(targetName, in: request) else {
                throw NaturalTransferError.needsNames(action)
            }
            originalTarget = name
            instruction = requestWithoutFilename.replacingOccurrences(of: name, with: " ")
        }

        // Read action words outside item names. An explicit direction to Trash also overrides "mova".
        let moveWords = #"\b(?:move|transfer|mova|mover|transfira|transferir)\b"#
        let copyWords = #"\b(?:copy|copies|duplicate|copi(?:e|em|ar|a|as|ando)|cópias?|dupli(?:c(?:ar|a|atas?|ando)|qu(?:e|em)))\b"#
        let renameWords = #"\b(?:rename|change\s+(?:the\s+)?name|renome(?:ar|ie|ia|iem|ando)|(?:mud(?:e|ar)|troc(?:ar)|troque|alter(?:e|ar))\s+(?:(?:o|de)\s+)?nome)\b"#
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        let trashLocation = #"\b(?:(?:to|into|in)\s+(?:the\s+)?trash|ao\s+lixo|(?:para\s+(?:o\s+)?|pr[ao]\s+|no\s+)lixo|(?:para\s+(?:a\s+)?|pra\s+|na\s+)lixeira)\b"#
        let deletionWords = #"\b(?:delete|trash|exclu(?:a|am|ir)|apag(?:ue|uem|ar|a)|delet(?:e|em|ar|a)|descart(?:e|em|ar))\b"#
        let targetIsTrash = ["lixo", "lixeira", "trash", "the trash"].contains(originalTarget.lowercased())
        let directedToTrash = (targetIsTrash ? requestWithoutFilename : instruction).range(of: trashLocation, options: options) != nil
        let requestsTrash = directedToTrash || instruction.range(of: deletionWords, options: options) != nil
        if let writtenAction = FileCommand.action(in: request), writtenAction != action,
           !(writtenAction == .move && action == .trash && directedToTrash) {
            throw NaturalTransferError.unsupportedRequest
        }
        if requestsTrash != (action == .trash)
            || (action != .move && !directedToTrash && instruction.range(of: moveWords, options: options) != nil)
            || (action != .copy && instruction.range(of: copyWords, options: options) != nil)
            || (action != .rename && instruction.range(of: renameWords, options: options) != nil) {
            throw NaturalTransferError.unsupportedRequest
        }
        // A single model result cannot override a negation, a batch or an explicit source.
        if instruction.range(of: #"\b(?:ou|or)\b"#, options: options) != nil {
            throw NaturalTransferError.needsNames(action)
        }
        if instruction.range(of: unsupported, options: options) != nil
            || instruction.range(of: group, options: options) != nil
            || (sourceName == nil && instruction.range(of: otherSource, options: options) != nil)
            || instruction.range(of: #"\b(?:and|e|then|depois)\b"#, options: options) != nil {
            throw NaturalTransferError.unsupportedRequest
        }
        if action == .trash {
            let unsupportedTrash = #"\b(?:(?:a|uma|esta|essa)\s+pasta|folder|without|sem\s+(?:usar|passar|enviar|mandar|colocar|mover|jogar))\b"#
            if instruction.range(of: unsupportedTrash, options: options) != nil {
                throw NaturalTransferError.unsupportedRequest
            }
        }
        if action == .rename, originalFile == originalTarget {
            throw NaturalTransferError.needsNames(.rename)
        }
        if action == .rename || action == .trash {
            let otherFolder = #"\b(?:na\s+pasta|in)\s+(?!(?:(?:the|de)\s+)?["“]?(?:downloads|trash)\b)["“]?\p{L}"#
            if instruction.range(of: otherFolder, options: options) != nil {
                throw NaturalTransferError.unsupportedRequest
            }
        }
        guard let command = try? FileCommand(action: action, filename: originalFile, targetName: originalTarget, sourceName: sourceName) else {
            throw NaturalTransferError.needsNames(action)
        }
        return command
    }

    private static func originalName(_ name: String, in request: String) -> String? {
        guard !name.isEmpty else { return nil }
        let escapedName = NSRegularExpression.escapedPattern(for: name)
        let pattern = #"(?<![\p{L}\p{M}\p{N}_.-])"# + escapedName + #"(?![\p{L}\p{M}\p{N}_-]|\.[\p{L}\p{M}\p{N}_-])"#
        guard let matcher = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let names = Set(matcher.matches(in: request, range: NSRange(request.startIndex..., in: request)).compactMap {
            Range($0.range, in: request).map { String(request[$0]) }
        })
        return names.count == 1 ? names.first : nil
    }
}
