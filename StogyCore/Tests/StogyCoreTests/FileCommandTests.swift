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
        #expect(command.targetName == "Receitas de família")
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
        #expect(command.targetName == "Receitas de família")
    }

    @Test(arguments: [
        #"renomeie "Relatório para Ana.pdf" para "Relatório final.pdf""#,
        #"  RENOMEAR   “Relatório para Ana.pdf”  PARA “Relatório final.pdf”  "#
    ])
    func parsesTheFullNewFilename(_ input: String) throws {
        let command = try FileCommand(parsing: input)
        #expect(FileCommand.action(in: input) == .rename)
        #expect(command.action == .rename)
        #expect(command.filename == "Relatório para Ana.pdf")
        #expect(command.targetName == "Relatório final.pdf")
    }

    @Test(arguments: [
        #"envie "Relatório.pdf" ao Lixo"#,
        #"  ENVIAR   “Relatório.pdf” PARA O LIXO  "#
    ])
    func parsesOneFileForTheTrash(_ input: String) throws {
        let command = try FileCommand(parsing: input)
        #expect(FileCommand.action(in: input) == .trash)
        #expect(command.action == .trash)
        #expect(command.filename == "Relatório.pdf")
    }

    @Test(arguments: [
        "mova Relatório.pdf para Receitas",
        #"apague "Relatório.pdf" para "Receitas""#,
        #"envie "a.txt" e "b.txt" ao Lixo"#,
        #"envie "a.txt" para "Receitas""#,
        #"envie "a.txt" ao Lixo e esvazie"#,
        #"renomeie "a.txt" e "b.txt" para "novo.txt""#,
        #"renomeie "a.txt" para "novo.txt" e substitua o existente"#,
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
        #"envie "../a.txt" ao Lixo"#,
        #"copie "a.txt" para "Pessoal/Receitas""#,
        #"renomeie "a.txt" para "Pessoal/novo.txt""#,
        #"renomeie "a.txt" para "..""#,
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
        #expect(FileCommand.action(in: "Renomeados.pdf") == nil)
        #expect(FileCommand.action(in: "Receitas da Ana") == nil)
    }
}
