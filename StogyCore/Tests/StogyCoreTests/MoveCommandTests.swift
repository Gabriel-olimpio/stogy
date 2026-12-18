import Testing
@testable import StogyCore

@Suite struct MoveCommandTests {
    @Test(arguments: [
        #"mova "Relatório para Ana.pdf" para "Receitas de família""#,
        #"  MOVER   “Relatório para Ana.pdf”  PARA “Receitas de família”  "#,
        #"mova "Relatório para Ana.pdf" para “Receitas de família”"#
    ])
    func parsesOneFileAndOneFolder(_ input: String) throws {
        let command = try MoveCommand(parsing: input)
        #expect(MoveCommand.startsWithMoveVerb(input))
        #expect(command.filename == "Relatório para Ana.pdf")
        #expect(command.folderName == "Receitas de família")
    }

    @Test(arguments: [
        "mova Relatório.pdf para Receitas",
        #"copie "Relatório.pdf" para "Receitas""#,
        #"mova "a.txt" e "b.txt" para "Receitas""#,
        #"mova "a.txt" para "Receitas" e apague a origem"#,
        #"mova “a.txt" para "Receitas""#,
        #"mova "a.txt" para """#
    ])
    func rejectsCommandsOutsideTheGrammar(_ input: String) {
        #expect(throws: MoveCommand.ParseError.invalidSyntax) { try MoveCommand(parsing: input) }
    }

    @Test(arguments: [
        #"mova "../a.txt" para "Receitas""#,
        #"mova "a.txt" para "Pessoal/Receitas""#,
        #"mova "a.txt" para "..""#,
        #"mova "   " para "Receitas""#,
        "mova \"a\0.txt\" para \"Receitas\""
    ])
    func rejectsPathsAndInvalidNames(_ input: String) {
        #expect(throws: MoveCommand.ParseError.invalidName) { try MoveCommand(parsing: input) }
    }

    @Test func ordinarySearchTermsDoNotEnterCommandMode() {
        #expect(!MoveCommand.startsWithMoveVerb("Mováveis.pdf"))
        #expect(!MoveCommand.startsWithMoveVerb("Receitas da Ana"))
    }
}
