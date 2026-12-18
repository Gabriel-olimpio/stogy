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

    public static func action(in input: String) -> Action? {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let verb = command.prefix { !$0.isWhitespace && $0 != "\"" && $0 != "“" }.lowercased()
        switch verb {
        case "mova", "mover": return .move
        case "copie", "copiar": return .copy
        case "renomeie", "renomear": return .rename
        case "envie", "enviar": return .trash
        default: return nil
        }
    }

    private static let syntax = try? NSRegularExpression(
        pattern: #"\A[a-z]+[ \t]+(?:"([^"]+)"|“([^”]+)”)[ \t]+para[ \t]+(?:"([^"]+)"|“([^”]+)”)\z"#,
        options: .caseInsensitive
    )

    private static let trashSyntax = try? NSRegularExpression(
        pattern: #"\A[a-z]+[ \t]+(?:"([^"]+)"|“([^”]+)”)[ \t]+(?:ao|para[ \t]+o)[ \t]+lixo\z"#,
        options: .caseInsensitive
    )

    public init(parsing input: String) throws {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullRange = NSRange(command.startIndex..<command.endIndex, in: command)
        guard let action = Self.action(in: command) else { throw ParseError.invalidSyntax }
        let syntax = action == .trash ? Self.trashSyntax : Self.syntax
        guard let match = syntax?.firstMatch(in: command, range: fullRange) else {
            throw ParseError.invalidSyntax
        }
        func capturedName(_ straight: Int, _ curly: Int) -> Substring? {
            let range = Range(match.range(at: straight), in: command) ?? Range(match.range(at: curly), in: command)
            return range.map { command[$0] }
        }
        let target = action == .trash ? Substring("Lixo") : capturedName(3, 4)
        guard let file = capturedName(1, 2), let target else {
            throw ParseError.invalidSyntax
        }
        try self.init(action: action, filename: String(file), targetName: String(target))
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
