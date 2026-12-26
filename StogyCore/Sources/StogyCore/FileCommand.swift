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
        case invalidCount
    }

    public enum FileType: Equatable, Sendable {
        case fileExtension(String)
        case images, videos, audio

        fileprivate static func parse(_ operand: String, english: Bool) throws -> Self? {
            let prefixes = english ? ["all the ", "all "] : ["todos os ", "todas as ", "todos ", "todas "]
            guard let prefix = prefixes.first(where: { operand.hasPrefix($0) }) else { return nil }
            var token = String(operand.dropFirst(prefix.count))
            switch (english, token) {
            case (false, "imagens"), (true, "images"): return .images
            case (false, "vídeos"), (false, "videos"), (true, "videos"): return .videos
            case (false, "áudios"), (false, "audios"), (true, "audio files"): return .audio
            default: break
            }
            if english && token.hasSuffix(" files") { token.removeLast(" files".count) }
            if !english && token.hasPrefix("arquivos ") { token.removeFirst("arquivos ".count) }
            // A leading dot makes any explicit extension unambiguous. Never infer one from an adjective.
            if token.hasPrefix(".") { return .fileExtension(String(token.dropFirst())) }
            let formats = ["pdf", "png", "jpg", "jpeg", "heic", "gif", "webp", "svg", "txt", "md",
                           "csv", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "zip", "mp3", "mp4", "mov"]
            guard let ext = formats.first(where: { token == $0 || token == $0 + "s" }) else {
                throw ParseError.invalidSyntax
            }
            return .fileExtension(ext)
        }
    }

    public enum Selection: Equatable, Sendable {
        case named([String])
        case recent(Int)
        case allDirectFiles
        case fileType(FileType)

        public var typeFilter: FileType? {
            if case .fileType(let filter) = self { return filter }
            return nil
        }
    }

    public let action: Action
    public let selection: Selection
    public var filenames: [String] {
        if case .named(let names) = selection { return names }
        return []
    }
    public var recentCount: Int? {
        if case .recent(let count) = selection { return count }
        return nil
    }

    public var filename: String? { filenames.count == 1 ? filenames.first : nil }
    public let sourceName: String?
    public let targetName: String
    public let renameRule: NumberedRenameRule?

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

    private static func syntax(_ suffix: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: #"\A[a-z]+[ \t]+(\#(listOperand))"# + suffix + #"\z"#,
                                 options: .caseInsensitive)
    }

    private static let portuguese = syntax(sourcePT + #"[ \t]+para[ \t]+(\#(operand))"#)
    private static let english = syntax(sourceEN + #"[ \t]+to[ \t]+(\#(operand))"#)
    private static let transferPT = syntax(sourcePT + #"[ \t]+para(?:[ \t]+a[ \t]+pasta)?[ \t]+(\#(operand))"#)
    private static let transferEN = syntax(sourceEN + #"[ \t]+to(?:[ \t]+the[ \t]+folder)?[ \t]+(\#(operand))"#)
    private static let lixo = syntax(sourcePT + #"[ \t]+(?:ao|para[ \t]+o)[ \t]+lixo"#)
    private static let trash = syntax(sourceEN + #"[ \t]+to[ \t]+(?:the[ \t]+)?trash"#)
    private static let delete = syntax(sourceEN)
    private static let excluir = syntax(sourcePT)

    // Match the complete, unquoted file operand before interpreting individual names.
    private static func groupSelection(_ operand: Substring, english: Bool) throws -> Selection? {
        let literal = operand.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let text = literal.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        let all = english ? ["all files", "all the files"] : ["todos os arquivos", "todos arquivos"]
        if all.contains(text) { return .allDirectFiles }
        // Keep the exact extension, even when command words tolerate missing accents.
        if let type = try FileType.parse(literal, english: english) { return .fileType(type) }
        let number = #"(-?[a-z0-9]+)"#
        let pattern: String
        if english {
            let rank = "(?:last|latest|newest|most recent)"
            let items = "(?:downloads?|(?:downloaded )?files?)"
            let suffix = "(?:(?:\(rank)|recent) \(items)|recently downloaded files?|files? downloaded recently)"
            pattern = "^(?:the |these )?(?:\(rank) \(number) \(items)|\(number) \(suffix))$"
        } else {
            let items = "(?:downloads?|arquivos?(?: baixados?)?)(?: recentemente)?"
            let suffix = "(?:ultimos? \(items)|(?:arquivos?|downloads?) (?:mais )?recentes?|arquivos? baixados? recentemente)"
            pattern = "^(?:o |os |esses |estes )?(?:ultimos? \(number) \(items)|\(number) \(suffix))$"
        }
        let regex = try NSRegularExpression(pattern: pattern)
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) ?? Range(match.range(at: 2), in: text) else {
            return nil
        }
        let numbers = english
            ? ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
            : ["um", "dois", "tres", "quatro", "cinco", "seis", "sete", "oito", "nove", "dez"]
        let token = String(text[range])
        guard let count = Int(token) ?? numbers.firstIndex(of: token).map({ $0 + 1 }), count > 0 else {
            throw ParseError.invalidCount
        }
        return .recent(count)
    }

    private static func fileSeparator(english: Bool) throws -> NSRegularExpression {
        let conjunction = english ? "and" : "e"
        return try NSRegularExpression(
            pattern: #""[^"]+"|“[^”]+”|( *, *(?:\#(conjunction) +)?| +\#(conjunction) +)"#,
            options: .caseInsensitive
        )
    }

    private static func isEnglish(_ verb: String) -> Bool {
        ["move", "copy", "rename", "send", "trash", "delete"].contains(verb)
    }

    public init(parsing input: String) throws {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullRange = NSRange(command.startIndex..<command.endIndex, in: command)
        guard var action = Self.action(in: command) else { throw ParseError.invalidSyntax }
        let verb = Self.verb(in: command)
        let english = Self.isEnglish(verb)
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

        // Check intent before splitting “de vez” into a supposed source folder named “vez”.
        if action == .trash || action == .move {
            let text = command.replacingOccurrences(of: #""[^"]+"|“[^”]+”"#, with: "ITEM", options: .regularExpression)
            let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
            let permanent = #"\b(?:permanent\p{L}*|definitiv\p{L}*|irrevers\p{L}*|de\s+vez|para\s+sempre|forever|esvazi\p{L}*|empty)\b"#
            if action == .trash || text.range(of: #"\b(?:lixo|lixeira|trash)\b"#, options: options) != nil {
                let unsupported = #"\b(?:não|nao|not|never|nunca|except|exceto|menos|including|incluindo|subpastas?|subfolders?|recursiv\p{L}*|then|depois|without|sem\s+usar)\b|;"#
                guard text.range(of: permanent, options: options) == nil,
                      text.range(of: unsupported, options: options) == nil else { throw ParseError.invalidSyntax }
            }
        }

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
            if index == 1, Self.action(in: String(name)) != nil || words.contains(english ? "files" : "arquivos") {
                throw ParseError.invalidSyntax
            }
            if index == 1, !english, words.last == "de" { throw ParseError.invalidSyntax }
            if index == 3, words.contains("de") && !english && result.range(at: 2).length == 2 {
                throw ParseError.invalidSyntax
            }
            if index == 1 || index == 3 {
                let unsupportedSource = #"\b(?:(?:da|na)\s+pasta|permanent\p{L}*|forever|without|para\s+sempre|sem\s+usar)\b"#
                let group = #"^(?:(?:the|os|as|o|a|esses|estes|these)\s+)?(?:last|latest|newest|most recent|[uú]ltim[oa]s?|all|every|tod[oa]s|folder|pasta|\d+\s+(?:downloads|files|arquivos|pdfs|images|imagens))(?=\s|$)"#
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
        func targetName(batch: Bool) throws -> String {
            if action == .trash { return "Lixo" }
            let target = try nameAt(4)
            if batch && action == .rename {
                // Accept the explicit sequence “Aula-01, Aula-02...” as shorthand for “Aula-##”.
                let pattern = target.replacingOccurrences(
                    of: #"\A([^,"“”#]+)01, *\1(?:02),? *(?:\.\.\.|…)\z"#, with: "$1##", options: .regularExpression
                )
                return try parseName(pattern[...], index: 4)
            }
            return try parseName(target, index: 4)
        }

        // Split only the file operand. Quoted separators and folder names remain literal.
        let list = try nameAt(1)
        if let group = try Self.groupSelection(list, english: english) {
            let source = result.range(at: 3).location == NSNotFound ? nil : try parseName(nameAt(3), index: 3)
            if case .recent = group, let source,
               list.range(of: #"\b(?:downloads?|baixados?|downloaded)\b"#,
                          options: [.caseInsensitive, .regularExpression]) != nil,
               source.caseInsensitiveCompare("Downloads") != .orderedSame {
                throw ParseError.invalidSyntax
            }
            let target = try targetName(batch: true)
            if group == .allDirectFiles || group.typeFilter != nil {
                // Reject scope modifiers instead of treating them as part of an unquoted folder name.
                let modifiers = #"\b(?:subpastas?|subfolders?|subdirectories|recursiv\p{L}*|incluindo|including|exceto|except|menos|without|sem|lixo|lixeira|trash)\b"#
                for index in 3..<result.numberOfRanges where result.range(at: index).location != NSNotFound {
                    let folder = try nameAt(index)
                    if folder.first != "\"", folder.first != "“",
                       folder.range(of: modifiers, options: [.regularExpression, .caseInsensitive]) != nil {
                        throw ParseError.invalidSyntax
                    }
                }
            }
            try self.init(action: action, selection: group, targetName: target, sourceName: source)
            return
        }
        let separator = try Self.fileSeparator(english: english)
        var names: [String] = []
        var start = list.startIndex
        for match in separator.matches(in: command, range: NSRange(list.startIndex..<list.endIndex, in: command)) {
            guard let range = Range(match.range(at: 1), in: command) else { continue }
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
        let target = try targetName(batch: !names.isEmpty)
        names.append(file)
        try self.init(action: action, filenames: names, targetName: target, sourceName: source)
    }

    public init(action: Action, filename: String, targetName: String, sourceName: String? = nil) throws {
        try self.init(action: action, filenames: [filename], targetName: targetName, sourceName: sourceName)
    }

    public init(action: Action, filenames: [String], targetName: String, sourceName: String? = nil) throws {
        try self.init(action: action, selection: .named(filenames), targetName: targetName, sourceName: sourceName)
    }

    public init(action: Action, selection: Selection, targetName: String, sourceName: String? = nil) throws {
        let batch: Bool
        switch selection {
        case .named(let names):
            guard !names.isEmpty, Set(names).count == names.count else { throw ParseError.invalidSyntax }
            batch = names.count > 1
            guard names.allSatisfy({ Self.isName($0[...]) }) else { throw ParseError.invalidName }
        case .recent(let count):
            guard count > 0 else { throw ParseError.invalidCount }
            fallthrough
        case .allDirectFiles, .fileType:
            if case .fileType(.fileExtension(let ext)) = selection {
                guard ext.range(of: #"\A[a-z0-9]+\z"#, options: .regularExpression) != nil else {
                    throw ParseError.invalidSyntax
                }
            }
            batch = true
        }
        if let sourceName, !Self.isName(sourceName[...]) { throw ParseError.invalidName }
        guard Self.isName(targetName[...]),
              action != .trash || targetName == "Lixo" else { throw ParseError.invalidName }
        renameRule = batch && action == .rename ? try NumberedRenameRule(targetName) : nil
        self.action = action
        self.selection = selection
        self.sourceName = sourceName
        self.targetName = targetName
    }

    private static func isName(_ value: Substring) -> Bool {
        !value.allSatisfy(\.isWhitespace) && value != "." && value != ".."
            && !value.utf8.contains(UInt8(ascii: "/"))
            && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }
}

extension FileCommand {
    public struct Completion: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            case file(source: String?)
            case origin, destination
        }

        public let kind: Kind
        public let prefix: String
        public let range: NSRange
        private let quote: Character?

        // AppKit ranges refer to the UTF-16 contents of the original editor, including leading spaces.
        public init?(_ text: String, cursor: Int) {
            let input = text.drop(while: \.isWhitespace)
            let offset = text.utf16.count - input.utf16.count
            let verb = FileCommand.verb(in: text)
            guard let action = FileCommand.action(in: text), cursor > offset + verb.utf16.count,
                  cursor <= text.utf16.count, text.utf16.count <= 4096 else { return nil }
            let english = FileCommand.isEnglish(verb)
            let transfer = action == .copy || action == .move
            let syntax = transfer ? (english ? transferEN : transferPT) : (english ? FileCommand.english : portuguese)
            let sourceOnly = english ? delete : excluir
            var command = String(input)
            func match(_ pattern: NSRegularExpression?) -> NSTextCheckingResult? {
                pattern?.firstMatch(in: command, range: NSRange(command.startIndex..., in: command))
            }
            func operands() -> NSTextCheckingResult? {
                if action == .move || action == .trash, let result = match(english ? trash : lixo) { return result }
                return match(syntax) ?? match(sourceOnly)
            }
            // A user can be midway through typing the last quoted name.
            var result = operands()
            if result == nil {
                command += "\""
                result = operands()
                if result == nil {
                    command = String(input) + "”"
                    result = operands()
                }
            }
            guard let result else { return nil }
            let caret = cursor - offset
            func operand(_ index: Int) -> NSRange? {
                guard index < result.numberOfRanges else { return nil }
                let range = result.range(at: index)
                return range.location == NSNotFound ? nil : range
            }
            func includesCaret(_ range: NSRange) -> Bool {
                range.location < caret && caret <= NSMaxRange(range)
            }
            var active: NSRange
            if let target = operand(4), includesCaret(target) {
                guard transfer else { return nil }
                kind = .destination
                active = target
            } else if let origin = operand(3), includesCaret(origin) {
                kind = .origin
                active = origin
            } else if let files = operand(1), includesCaret(files),
                      let separator = try? fileSeparator(english: english) {
                var start = files.location
                var end = NSMaxRange(files)
                for item in separator.matches(in: command, range: files) {
                    let divider = item.range(at: 1)
                    guard divider.location != NSNotFound else { continue }
                    if divider.location >= caret { end = divider.location; break }
                    start = NSMaxRange(divider)
                }
                guard start < caret else { return nil }
                active = NSRange(location: start, length: end - start)
                var source: String?
                if let origin = operand(3), let range = Range(origin, in: command) {
                    let name = command[range]
                    source = (name.first == "\"" || name.first == "“") ? String(name.dropFirst().dropLast()) : String(name)
                }
                kind = .file(source: source)
            } else { return nil }

            guard let span = Range(NSRange(location: active.location, length: caret - active.location), in: command)
            else { return nil }
            var partial = command[span]
            if let first = partial.first, "\"“".contains(first) {
                quote = first
                partial = partial.dropFirst()
                if partial.last == (first == "“" ? "”" : "\"") { partial = partial.dropLast() }
            } else {
                quote = nil
                guard partial.last?.isWhitespace != true else { return nil }
            }
            guard isName(partial) else { return nil }
            prefix = String(partial)
            range = NSRange(location: offset + active.location, length: min(active.length, input.utf16.count - active.location))
        }

        public func replacement(for name: String) -> String? {
            guard isName(name[...]) else { return nil }
            if name.contains("\"") || (quote == "“" && !name.contains("”")) {
                guard !name.contains("”") else { return nil }
                return "“\(name)”"
            }
            if quote != nil || name.contains(where: { $0.isWhitespace || ",“”".contains($0) })
                || FileCommand.action(in: name) != nil
                || ["lixo", "trash", "to", "from", "para", "de", "e", "and", "or", "ou", "arquivos", "files"].contains(name.lowercased()) {
                return "\"\(name)\""
            }
            return name
        }
    }
}
