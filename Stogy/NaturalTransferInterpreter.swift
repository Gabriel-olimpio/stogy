import Foundation
import FoundationModels
import StogyCore

enum NaturalTransferError: LocalizedError {
    case unavailable
    case unsupportedRequest
    case needsNames(FileCommand.Action)
    case unsupportedInput

    var errorDescription: String? {
        switch self {
        case .unavailable:
            "O modelo local da Apple está indisponível. Use a busca ou um dos comandos dos exemplos."
        case .unsupportedRequest:
            "Peça para mover, copiar, renomear ou enviar ao Lixo um único arquivo de Downloads."
        case .needsNames(.rename):
            "Informe parte do nome atual e o novo nome completo, com a extensão desejada."
        case .needsNames(.trash):
            "Informe o nome ou parte do nome de um único arquivo de Downloads para enviar ao Lixo."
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
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= 2048, !text.contains("/"),
              !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw NaturalTransferError.unsupportedInput
        }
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
        action: FileCommand.Action, filename: String, targetName: String?, in request: String
    ) throws -> FileCommand {
        guard let originalFile = originalName(filename, in: request) else {
            throw NaturalTransferError.needsNames(action)
        }
        let originalTarget: String
        let requestWithoutFilename = request.replacingOccurrences(of: originalFile, with: " ")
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
        let unsupported = #"\b(?:não|nunca|not|never|don['’]t|do\s+not|permanent\p{L}*|definitiv\p{L}*|irrevers\p{L}*|para\s+sempre|de\s+vez|forever|esvazi(?:e|ar|ando)|empty|todos|todas|all|every|files|folders|arquivos|pastas|(?:last|latest|últimos|últimas)\s+\w+)\b"#
        let otherSource = #"\b(?:from|da\s+pasta)\s+(?!(?:(?:the|de)\s+)?["“]?downloads\b)\S"#
        if instruction.range(of: unsupported, options: options) != nil
            || instruction.range(of: otherSource, options: options) != nil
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
        guard let command = try? FileCommand(action: action, filename: originalFile, targetName: originalTarget) else {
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
