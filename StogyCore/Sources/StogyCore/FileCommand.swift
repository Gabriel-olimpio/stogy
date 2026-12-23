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
    public let filenames: [String]
    public var filename: String? { filenames.count == 1 ? filenames.first : nil }
    public let sourceName: String?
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
        case "mova", "mover": #"mova "Relatório.pdf" de "Aulas" para "Receitas""#
        case "copie", "copiar": #"copie "Relatório.pdf" de "Aulas" para "Receitas""#
        case "renomeie", "renomear": #"renomeie "Relatório.pdf" de "Aulas" para "Final.pdf""#
        case "envie", "enviar", "exclua", "apague": #"envie "Relatório.pdf" de "Aulas" ao Lixo"#
        case "move": #"move "Relatório.pdf" from "Aulas" to "Receitas""#
        case "copy": #"copy "Relatório.pdf" from "Aulas" to "Receitas""#
        case "rename": #"rename "Relatório.pdf" from "Aulas" to "Final.pdf""#
        case "send", "trash", "delete": #"send "Relatório.pdf" from "Aulas" to Trash"#
        default: nil
        }
    }

    // Quoted names keep connectors literal. Capture file, optional source, then target.
    private static let operand = #""[^"]+"|“[^”]+”|[^"“” \t]+(?: +[^"“” \t]+)*?"#
    private static let sourcePT = #"(?:[ \t]+((?:da|na)[ \t]+pasta|de)[ \t]+(\#(operand)))?"#
    private static let sourceEN = #"(?:[ \t]+(from(?:[ \t]+the[ \t]+folder)?)[ \t]+(\#(operand)))?"#

    private static let listOperand = #"(?:“[^”]+”|"[^"]+"|[^"“”\t])*?"#

    private static func syntax(_ suffix: String, list: Bool = false) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: #"\A[a-z]+[ \t]+(\#(list ? listOperand : operand))"# + suffix + #"\z"#,
                                 options: .caseInsensitive)
    }

    private static let portuguese = syntax(sourcePT + #"[ \t]+para[ \t]+(\#(operand))"#)
    private static let english = syntax(sourceEN + #"[ \t]+to[ \t]+(\#(operand))"#)
    private static let transferPT = syntax(sourcePT + #"[ \t]+para(?:[ \t]+a[ \t]+pasta)?[ \t]+(\#(operand))"#, list: true)
    private static let transferEN = syntax(sourceEN + #"[ \t]+to(?:[ \t]+the[ \t]+folder)?[ \t]+(\#(operand))"#, list: true)
    private static let lixo = syntax(sourcePT + #"[ \t]+(?:ao|para[ \t]+o)[ \t]+lixo"#, list: true)
    private static let trash = syntax(sourceEN + #"[ \t]+to[ \t]+(?:the[ \t]+)?trash"#, list: true)
    private static let delete = syntax(sourceEN)
    private static let excluir = syntax(sourcePT)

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
            result = action == .rename
                ? match(english ? Self.english : Self.portuguese)
                : match(english ? Self.transferEN : Self.transferPT)
        }
        guard let result else { throw ParseError.invalidSyntax }

        func nameAt(_ index: Int) throws -> Substring {
            guard let range = Range(result.range(at: index), in: command) else { throw ParseError.invalidSyntax }
            return command[range]
        }

        func parseName(_ name: Substring, index: Int) throws -> String {
            guard !name.isEmpty else { throw ParseError.invalidSyntax }
            if name.first == "\"" || name.first == "“" {
                let closing: Character = name.first == "\"" ? "\"" : "”"
                guard name.last == closing, !name.dropFirst().dropLast().contains(closing) else {
                    throw ParseError.invalidSyntax
                }
                return String(name.dropFirst().dropLast())
            }
            guard !name.contains(where: { "\"“”,".contains($0) }) else { throw ParseError.invalidSyntax }

            guard Self.isName(name) else { throw ParseError.invalidName }
            let words = name.lowercased().split(separator: " ")
            guard !words.contains(english ? "to" : "para"), !words.contains(english ? "or" : "ou"),
                  !(english && words.contains("from")) else {
                throw ParseError.invalidSyntax
            }
            if index == 1, Self.action(in: String(name)) != nil { throw ParseError.invalidSyntax }
            if index == 1, !english, words.last == "de" { throw ParseError.invalidSyntax }
            if index == 3, words.contains("de") && !english && result.range(at: 2).length == 2 {
                throw ParseError.invalidSyntax
            }
            if index == 1 || index == 3 {
                let unsupportedSource = #"\b(?:(?:da|na)\s+pasta|permanent\p{L}*|forever|without|para\s+sempre|sem\s+usar)\b"#
                let group = #"^(?:(?:the|os|as|a)\s+)?(?:last|latest|últim[oa]s?|all|every|tod[oa]s|folder|pasta|\d+\s+(?:downloads|files|arquivos|pdfs|images|imagens))(?=\s|$)"#
                let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
                if name.range(of: unsupportedSource, options: options) != nil
                    || (index == 1 && name.range(of: group, options: options) != nil)
                    || (index == 1 && words.contains(english ? "and" : "e")) {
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
        // Split only the file operand. Quoted separators and folder names remain literal.
        let list = try nameAt(1)
        let conjunction = english ? "and" : "e"
        let separator = try NSRegularExpression(
            pattern: #""[^"]+"|“[^”]+”|( *, *(?:\#(conjunction) +)?| +\#(conjunction) +)"#,
            options: .caseInsensitive
        )
        var names: [String] = []
        var start = list.startIndex
        for match in separator.matches(in: command, range: NSRange(list.startIndex..<list.endIndex, in: command)) {
            guard let range = Range(match.range(at: 1), in: command) else { continue }
            guard action == .move || action == .copy else { throw ParseError.invalidSyntax }
            names.append(try parseName(command[start..<range.lowerBound], index: 1))
            start = range.upperBound
        }
        var file = try parseName(command[start..<list.endIndex], index: 1)
        var source: String?
        if let connector = Range(result.range(at: 2), in: command),
           let first = Range(result.range(at: 1), in: command),
           let last = Range(result.range(at: 3), in: command) {
            // Preserve existing unquoted filenames such as “Relatório de Março.pdf”.
            let bare = !["\"", "“"].contains(command[first].prefix(1)) && !["\"", "“"].contains(command[last].prefix(1))
            if names.isEmpty, command[connector].lowercased() == "de", bare, !file.contains("."),
               command[last].range(of: #"\.[\p{L}\d]+$"#, options: .regularExpression) != nil {
                _ = try parseName(nameAt(3), index: 3)
                file = String(command[first.lowerBound..<last.upperBound])
            } else {
                source = try parseName(nameAt(3), index: 3)
            }
        }
        let target = action == .trash ? "Lixo" : try parseName(nameAt(4), index: 4)
        names.append(file)
        try self.init(action: action, filenames: names, targetName: target, sourceName: source)
    }

    public init(action: Action, filename: String, targetName: String, sourceName: String? = nil) throws {
        try self.init(action: action, filenames: [filename], targetName: targetName, sourceName: sourceName)
    }

    public init(action: Action, filenames: [String], targetName: String, sourceName: String? = nil) throws {
        guard !filenames.isEmpty, filenames.count == 1 || action == .move || action == .copy,
              Set(filenames).count == filenames.count else { throw ParseError.invalidSyntax }
        if let sourceName, !Self.isName(sourceName[...]) { throw ParseError.invalidName }
        guard filenames.allSatisfy({ Self.isName($0[...]) }), Self.isName(targetName[...]),
              action != .trash || targetName == "Lixo" else { throw ParseError.invalidName }
        self.action = action
        self.filenames = filenames
        self.sourceName = sourceName
        self.targetName = targetName
    }

    private static func isName(_ value: Substring) -> Bool {
        !value.allSatisfy(\.isWhitespace) && value != "." && value != ".."
            && !value.utf8.contains(UInt8(ascii: "/"))
            && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }
}
