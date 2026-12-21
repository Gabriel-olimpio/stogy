import Foundation

public struct FileCommand: Equatable, Sendable {
    public enum Action: String, Equatable, Sendable {
        case move
        case copy
        case rename
        case trash

        public var example: String {
            switch self {
            case .move: #"mova "Relatório.pdf" para "Receitas""#
            case .copy: #"copie "Relatório.pdf" para "Receitas""#
            case .rename: #"renomeie "Relatório.pdf" para "Relatório final.pdf""#
            case .trash: #"envie "Relatório.pdf" ao Lixo"#
            }
        }
    }

    public enum ParseError: Error, Equatable {
        case invalidSyntax
        case invalidName
    }

    public let action: Action
    public let filename: String
    public let targetName: String

    @available(*, deprecated, renamed: "targetName")
    public var folderName: String { targetName }

    private static func verb(in input: String) -> String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix { !$0.isWhitespace && $0 != "\"" && $0 != "“" }.lowercased()
    }

    public static func action(in input: String) -> Action? {
        switch verb(in: input) {
        case "mova", "mover", "move": .move
        case "copie", "copiar", "copy": .copy
        case "renomeie", "renomear", "rename": .rename
        case "envie", "enviar", "send", "trash", "delete", "exclua", "apague": .trash
        default: nil
        }
    }

    public static func example(for input: String) -> String? {
        switch verb(in: input) {
        case "move": #"move "Relatório.pdf" to "Receitas""#
        case "copy": #"copy "Relatório.pdf" to "Receitas""#
        case "rename": #"rename "Relatório.pdf" to "Final report.pdf""#
        case "send", "trash", "delete": #"send "Relatório.pdf" to Trash"#
        default: action(in: input)?.example
        }
    }

    // Match grammar words only outside quoted names. The only explicit source is Downloads.
    private static let operand = #""[^"]+"|“[^”]+”|[^"“” \t]+(?: +[^"“” \t]+)*?"#

    private static func syntax(_ suffix: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: #"\A[a-z]+[ \t]+(\#(operand))"# + suffix + #"\z"#,
                                 options: .caseInsensitive)
    }

    private static let portuguese = syntax(#"(?:[ \t]+de[ \t]+downloads)?[ \t]+para[ \t]+(\#(operand))"#)
    private static let english = syntax(#"(?:[ \t]+from[ \t]+downloads)?[ \t]+to[ \t]+(\#(operand))"#)
    private static let lixo = syntax(#"(?:[ \t]+de[ \t]+downloads)?[ \t]+(?:ao|para[ \t]+o)[ \t]+lixo"#)
    private static let trash = syntax(#"(?:[ \t]+from[ \t]+downloads)?[ \t]+to[ \t]+(?:the[ \t]+)?trash"#)
    private static let delete = syntax(#"(?:[ \t]+from[ \t]+downloads)?"#)
    private static let excluir = syntax(#"(?:[ \t]+de[ \t]+downloads)?"#)

    public init(parsing input: String) throws {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullRange = NSRange(command.startIndex..<command.endIndex, in: command)
        guard var action = Self.action(in: command) else { throw ParseError.invalidSyntax }
        let verb = Self.verb(in: command)
        let english = ["move", "copy", "rename", "send", "trash", "delete"].contains(verb)
        func match(_ expression: NSRegularExpression?) -> NSTextCheckingResult? {
            expression?.firstMatch(in: command, range: fullRange)
        }

        let result: NSTextCheckingResult?
        if ["trash", "delete", "exclua", "apague"].contains(verb) {
            result = match(english ? Self.delete : Self.excluir)
        } else if (action == .move || action == .trash), let trash = match(english ? Self.trash : Self.lixo) {
            action = .trash
            result = trash
        } else {
            guard action != .trash else { throw ParseError.invalidSyntax }
            result = match(english ? Self.english : Self.portuguese)
        }
        guard let result else { throw ParseError.invalidSyntax }

        func capturedName(_ index: Int) throws -> String {
            guard let range = Range(result.range(at: index), in: command) else { throw ParseError.invalidSyntax }
            let name = command[range]
            if name.first == "\"" || name.first == "“" {
                return String(name.dropFirst().dropLast())
            }

            guard Self.isName(name) else { throw ParseError.invalidName }
            let words = name.lowercased().split(separator: " ")
            guard !words.contains(english ? "to" : "para"), !words.contains(english ? "or" : "ou"),
                  !(english && words.contains("from")) else {
                throw ParseError.invalidSyntax
            }
            if index == 1 {
                let unsupportedSource = #"\b(?:(?:da|na)\s+pasta|permanent\p{L}*|forever|without|para\s+sempre|sem\s+usar)\b"#
                let group = #"^(?:(?:the|os|as|a)\s+)?(?:last|latest|últim[oa]s?|all|every|tod[oa]s|folder|pasta|\d+\s+(?:downloads|files|arquivos|pdfs|images|imagens))(?=\s|$)"#
                let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
                if name.range(of: unsupportedSource, options: options) != nil
                    || name.range(of: group, options: options) != nil
                    || words.contains(english ? "and" : "e") {
                    throw ParseError.invalidSyntax
                }
            }
            // Folder names such as "Arte e Cultura" may contain a conjunction.
            for index in words.indices.dropFirst().dropLast() where words[index] == (english ? "and" : "e") {
                let next = String(words[index + 1])
                if words[index - 1].contains(".") || Self.action(in: next) != nil
                    || ["substitua", "depois", "replace", "then", "remove"].contains(next) {
                    throw ParseError.invalidSyntax
                }
            }
            return String(name)
        }
        let file = try capturedName(1)
        let target = action == .trash ? "Lixo" : try capturedName(2)
        try self.init(action: action, filename: file, targetName: target)
    }

    public init(action: Action, filename: String, targetName: String) throws {
        guard Self.isName(filename[...]), Self.isName(targetName[...]),
              action != .trash || targetName == "Lixo" else { throw ParseError.invalidName }
        self.action = action
        self.filename = filename
        self.targetName = targetName
    }

    private static func isName(_ value: Substring) -> Bool {
        !value.allSatisfy(\.isWhitespace) && value != "." && value != ".."
            && !value.utf8.contains(UInt8(ascii: "/"))
            && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }
}
