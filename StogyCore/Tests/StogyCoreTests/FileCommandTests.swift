import Testing
@testable import StogyCore

@Suite struct FileCommandTests {
    @Test(arguments: [
        "mova P2.JPEG para fisico química",
        #"mova "P2.JPEG" para fisico química"#,
        #"mova P2.JPEG para "fisico química""#,
        "mova “P2.JPEG” para fisico química",
        "mova P2.JPEG para “fisico química”",
        #"mova “P2.JPEG” para "fisico química""#
    ])
    func acceptsIndependentQuotes(_ input: String) throws {
        let command = try FileCommand(parsing: input)
        #expect(command.action == .move)
        #expect(command.filename == "P2.JPEG")
        #expect(command.targetName == "fisico química")
    }

    @Test func preservesSpacesAndPunctuationInNames() throws {
        let command = try FileCommand(parsing: "  COPIAR   Relatório  de Março.pdf   PARA   Arte e Cultura  ")
        #expect(command.action == .copy)
        #expect(command.filename == "Relatório  de Março.pdf")
        #expect(command.targetName == "Arte e Cultura")
        let rename = try FileCommand(parsing: #"renomeie Foto d'água.jpeg para “Foto "azul" para Ana.jpeg”"#)
        #expect(rename.action == .rename)
        #expect(rename.filename == "Foto d'água.jpeg")
        #expect(rename.targetName == #"Foto "azul" para Ana.jpeg"#)
    }

    @Test(arguments: ["envie Lista de compras.txt ao Lixo", "ENVIAR Lista de compras.txt PARA O LIXO"])
    func acceptsAnUnquotedNameForTrash(_ input: String) throws {
        let command = try FileCommand(parsing: input)
        #expect(command.action == .trash)
        #expect(command.filename == "Lista de compras.txt")
        #expect(command.targetName == "Lixo")
    }

    @Test(arguments: [
        #"mova "Relatório para Ana.pdf" para Receitas de família"#,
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
        "renomeie Rascunho antigo.txt para Revisão final.txt",
        #"renomeie "Rascunho antigo.txt" para Revisão final.txt"#,
        "renomeie Rascunho antigo.txt para “Revisão final.txt”"
    ])
    func preservesTheRequestedNewName(_ input: String) throws {
        let command = try FileCommand(parsing: input)
        #expect(command.action == .rename)
        #expect(command.filename == "Rascunho antigo.txt")
        #expect(command.targetName == "Revisão final.txt")
    }

    @Test(arguments: [
        "mova Relatório para Ana.pdf para Receitas",
        "mova a.txt para A para B",
        "copie a.txt para A ou B",
        "mova a.txt e b.txt para Receitas",
        "envie a.txt e b.txt ao Lixo",
        "renomeie a.txt para b.txt e apague o original",
        "renomeie a.txt para novo nome e envie ao Lixo",
        "copie a.txt para Trabalho e apague a origem",
        "mova para Receitas",
        "mova a.txt para   ",
        "mova a.txt para “Receitas",
        #"mova "a.txt para Receitas"#,
        #"mova "a.txt" extra para Receitas"#,
        #"copie a.txt para Receitas""#,
        "envie “a.txt ao Lixo",
        "envie a.txt ao Lixo e esvazie",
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
        "mova ../a.txt para Receitas",
        "copie a.txt para Receitas/Doces",
        "renomeie a.txt para ..",
        "envie pasta/a.txt ao Lixo",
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
