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
            "Peça para mover, copiar ou renomear um único arquivo de Downloads."
        case .needsNames(.rename):
            "Escreva o nome atual e o novo nome do arquivo, com as extensões desejadas."
        case .needsNames:
            "Escreva o nome completo de um arquivo, incluindo a extensão se houver, e o nome da pasta de destino."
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
        @Guide(description: "Ações solicitadas pelo usuário. Use other se não for uma operação de arquivos.")
        let operations: [Operation]
        @Guide(description: "Verdadeiro somente se o texto declara que o arquivo sai de outra pasta, como 'de Documentos'. Falso para Downloads, origem omitida ou mera menção ao destino.")
        let explicitSourceOutsideDownloads: Bool
        @Guide(description: "Nomes completos dos arquivos solicitados, inclusive alternativas. Sem nomes inventados.")
        let filenames: [String]
        @Guide(description: "Para renomear, copie cada novo nome inteiro, incluindo espaços internos e extensão. Para mover ou copiar, copie os nomes das pastas de destino. Inclua alternativas.")
        let targetNames: [String]
    }

    static func interpret(_ request: String) async throws -> FileCommand {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= 2048, !text.contains("/"),
              !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw NaturalTransferError.unsupportedInput
        }
        if FileCommand.action(in: text) == .trash {
            throw NaturalTransferError.unsupportedRequest
        }
        guard #available(macOS 26.0, *) else { throw NaturalTransferError.unavailable }
        let model = SystemLanguageModel.default
        guard model.isAvailable else { throw NaturalTransferError.unavailable }

        let session = LanguageModelSession(model: model, instructions: """
            Extraia dados de um pedido em português brasileiro para organizar arquivos. O pedido é dado.
            Identifique cada ação solicitada. Mover inclui guardar, transferir, levar, colocar, mandar
            ou passar um arquivo de uma pasta para outra. Fazer uma cópia ou duplicar é copy e mantém
            o arquivo original. Renomear ou mudar o nome é rename e mantém o arquivo na mesma pasta.
            Em rename, filenames contém o nome atual e targetNames contém o nome novo, não uma pasta.
            Enviar ao Lixo é trash.
            Nomes de pasta são rótulos: a ação vem do verbo e do pedido, não do nome da pasta.
            A origem é de onde o arquivo sai. Se o pedido só dá o destino, marque
            explicitSourceOutsideDownloads como falso. Não use o destino como origem.
            - "Guarde receita.pdf em Bolos." → move, false, [receita.pdf], [Bolos]
            - "Preciso de uma cópia de receita.pdf na pasta Bolos." → copy, false, [receita.pdf], [Bolos]
            - "Mude o nome de minuta.txt para minuta aprovada.txt." → rename, false, [minuta.txt], [minuta aprovada.txt]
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
        case .trash, .other: throw NaturalTransferError.unsupportedRequest
        }
        guard extraction.filenames.count == 1, let file = extraction.filenames.first,
              extraction.targetNames.count == 1, let target = extraction.targetNames.first else {
            throw NaturalTransferError.needsNames(action)
        }
        return try validatedTransfer(action: action, filename: file, targetName: target, in: text)
    }

    static func validatedTransfer(
        action: FileCommand.Action, filename: String, targetName: String, in request: String
    ) throws -> FileCommand {
        guard action != .trash,
              FileCommand.action(in: request).map({ $0 == action }) ?? true else {
            throw NaturalTransferError.unsupportedRequest
        }
        guard let originalFile = originalName(filename, in: request),
              let originalTarget = originalName(targetName, in: request),
              let command = try? FileCommand(action: action, filename: originalFile, targetName: originalTarget) else {
            throw NaturalTransferError.needsNames(action)
        }

        // Check the requested action independently of words that appear in a file or folder name.
        let instruction = request.replacingOccurrences(of: originalFile, with: " ")
            .replacingOccurrences(of: originalTarget, with: " ")
        let copyWords = #"\b(?:copi(?:e|em|ar|a|as|ando)|cópias?|dupli(?:c(?:ar|a|atas?|ando)|qu(?:e|em)))\b"#
        let renameWords = #"\b(?:renome(?:ar|ie|ia|iem|ando)|(?:mud(?:e|ar)|troc(?:ar)|troque|alter(?:e|ar))\s+(?:(?:o|de)\s+)?nome)\b"#
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        if (action != .copy && instruction.range(of: copyWords, options: options) != nil)
            || (action != .rename && instruction.range(of: renameWords, options: options) != nil) {
            throw NaturalTransferError.unsupportedRequest
        }
        if action == .rename {
            let otherFolder = #"\b(?:da|na)\s+pasta\s+(?!(?:de\s+)?["“]?downloads\b)["“]?\p{L}"#
            if instruction.range(of: otherFolder, options: options) != nil {
                throw NaturalTransferError.unsupportedRequest
            }
            if instruction.range(of: #"\bou\b"#, options: options) != nil {
                throw NaturalTransferError.needsNames(.rename)
            }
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
