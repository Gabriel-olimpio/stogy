import Foundation

public struct MoveCommand: Equatable, Sendable {
    public static let example = #"mova "Relatório.pdf" para "Receitas""#

    public enum ParseError: Error, Equatable {
        case invalidSyntax
        case invalidName
    }

    public let filename: String
    public let folderName: String

    public static func startsWithMoveVerb(_ input: String) -> Bool {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let verb = command.prefix { !$0.isWhitespace && $0 != "\"" && $0 != "“" }.lowercased()
        return verb == "mova" || verb == "mover"
    }

    private static let syntax = try? NSRegularExpression(
        pattern: #"\A(?:mova|mover)[ \t]+(?:"([^"]+)"|“([^”]+)”)[ \t]+para[ \t]+(?:"([^"]+)"|“([^”]+)”)\z"#,
        options: .caseInsensitive
    )

    public init(parsing input: String) throws {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullRange = NSRange(command.startIndex..<command.endIndex, in: command)
        guard let match = Self.syntax?.firstMatch(in: command, range: fullRange) else {
            throw ParseError.invalidSyntax
        }
        func capturedName(_ straight: Int, _ curly: Int) -> Substring? {
            let range = Range(match.range(at: straight), in: command) ?? Range(match.range(at: curly), in: command)
            return range.map { command[$0] }
        }
        guard let file = capturedName(1, 2), let folder = capturedName(3, 4) else {
            throw ParseError.invalidSyntax
        }
        guard Self.isName(file), Self.isName(folder) else { throw ParseError.invalidName }
        filename = String(file)
        folderName = String(folder)
    }

    private static func isName(_ value: Substring) -> Bool {
        !value.allSatisfy(\.isWhitespace) && value != "." && value != ".."
            && !value.utf8.contains(UInt8(ascii: "/"))
            && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }
}
