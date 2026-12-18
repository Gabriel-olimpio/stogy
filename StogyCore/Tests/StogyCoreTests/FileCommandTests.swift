import Testing
@testable import StogyCore

@Suite struct FileCommandTests {
    @Test(arguments: [
        #"mova "Relatório para Ana.pdf" para "Receitas de família""#,
        #"  MOVER   “Relatório para Ana.pdf”  PARA “Receitas de família”  "#,
        #"mova "Relatório para Ana.pdf" para “Receitas de família”"#
    ])
    func parsesOneFileAndOneFolder(_ input: String) throws {
        let command = try FileCommand(parsing: input)
        #expect(FileCommand.action(in: input) == .move)
        #expect(command.action == .move)
        #expect(command.filename == "Relatório para Ana.pdf")
        #expect(command.folderName == "Receitas de família")
    }

    @Test(arguments: [
        #"copie "Relatório para Ana.pdf" para "Receitas de família""#,
        #"  COPIAR   “Relatório para Ana.pdf”  PARA “Receitas de família”  "#
    ])
    func parsesACopyWithoutChangingTheNames(_ input: String) throws {
        let command = try FileCommand(parsing: input)
        #expect(FileCommand.action(in: input) == .copy)
        #expect(command.action == .copy)
        #expect(command.filename == "Relatório para Ana.pdf")
        #expect(command.folderName == "Receitas de família")
    }

    @Test(arguments: [
        "mova Relatório.pdf para Receitas",
        #"apague "Relatório.pdf" para "Receitas""#,
        #"copie "a.txt" e "b.txt" para "Receitas""#,
        #"mova "a.txt" e "b.txt" para "Receitas""#,
        #"mova "a.txt" para "Receitas" e apague a origem"#,
        #"mova “a.txt" para "Receitas""#,
        #"mova "a.txt" para """#
    ])
    func rejectsCommandsOutsideTheGrammar(_ input: String) {
        #expect(throws: FileCommand.ParseError.invalidSyntax) { try FileCommand(parsing: input) }
    }

    @Test(arguments: [
        #"mova "../a.txt" para "Receitas""#,
        #"copie "a.txt" para "Pessoal/Receitas""#,
        #"mova "a.txt" para "..""#,
        #"mova "   " para "Receitas""#,
        "mova \"a\0.txt\" para \"Receitas\""
    ])
    func rejectsPathsAndInvalidNames(_ input: String) {
        #expect(throws: FileCommand.ParseError.invalidName) { try FileCommand(parsing: input) }
    }

    @Test func ordinarySearchTermsDoNotEnterCommandMode() {
        #expect(FileCommand.action(in: "Mováveis.pdf") == nil)
        #expect(FileCommand.action(in: "Copiadora.pdf") == nil)
        #expect(FileCommand.action(in: "Receitas da Ana") == nil)
    }
}
