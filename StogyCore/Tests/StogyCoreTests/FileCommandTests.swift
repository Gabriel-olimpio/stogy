import Foundation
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
        "envie a.txt e b.txt ao Lixo para sempre",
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
        #"envie "a.txt" ou "b.txt" ao Lixo"#,
        #"envie "a.txt" para "Receitas""#,
        #"envie "a.txt" ao Lixo e esvazie"#,
        #"renomeie "a.txt" e "b.txt" para "novo.txt""#,
        #"renomeie "a.txt" para "novo.txt" e substitua o existente"#,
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

    @Test(arguments: [
        ("mova Notes from Ana.pdf para Aulas", #"move "Notes from Ana.pdf" to Aulas"#),
        ("mova p2.jpeg para Compiladores", "move p2.jpeg to Compiladores"),
        ("mova p2 de Downloads para Físico Química", "MOVE p2 FROM Downloads TO Físico Química"),
        ("mova p2 de Faculdade para Aulas", "move p2 from Faculdade to Aulas"),
        ("renomeie a.pdf da pasta Aulas para b.pdf", "rename a.pdf from Aulas to b.pdf"),
        ("envie a.pdf de Aulas ao Lixo", "send a.pdf from Aulas to Trash"),
        ("apague a.pdf de Aulas", "delete a.pdf from Aulas"),
        ("copie Relatório final.pdf para Work", "copy “Relatório final.pdf” to Work"),
        ("copie “Road to Rio.pdf” de Downloads para Viagens", #"copy "Road to Rio.pdf" from Downloads to “Viagens”"#),
        ("renomeie “Fotos para Ana” para Versão 2.jpg", "rename Fotos para Ana to Versão 2.jpg"),
        ("renomeie p2.jpeg para exam.jpeg", "rename p2.jpeg to exam.jpeg"),
        ("envie Relatório.pdf ao Lixo", "send Relatório.pdf to Trash"),
        ("envie a.txt para o Lixo", "move a.txt to the Trash"),
        ("mova a.txt para o Lixo", "trash a.txt"),
        ("exclua “Lista de compras.txt” de Downloads", "delete Lista de compras.txt from Downloads")
    ])
    func producesTheSameIntentInBothLanguages(_ portuguese: String, _ english: String) throws {
        let expected = try FileCommand(parsing: portuguese)
        let actual = try FileCommand(parsing: english)
        #expect(actual == expected)
        #expect(FileCommand.action(in: english) != nil)
    }

    @Test(arguments: [
        "copy all PDFs except A from Downloads to Documents", "move the last 0 downloads to Recipes",
        "mova os últimos downloads para Receitas", "copie todos os PDFs de Downloads para Documentos ou Notas",
        "move p2 to Recipes from Desktop", "move p2 from A from B to Recipes", "mova p2 de A de B para Receitas",
        "copy a from ../Documents to B", "mova a.txt de .. para B", "delete a from A or B",
        "mova a.txt de para Aulas", "apague a.txt de",
        "mova p2 de A ou B para C", "move a from to B", "copy a from A to B to C",
        "move a to Projects or Receitas", "rename a to b and delete it",
        "copy a to Work and then move it", "send a or b to Trash", "delete a.txt permanently",
        "trash the folder Receitas", "delete all files permanently", "apague todos os arquivos de vez",
        "send a to Projects", "move a para Work", "rename a to b to c",
        "move ../a to Projects", "copy a to Projects/Folder", "rename a to ..", "trash ../a",
        "empty the trash", "do not delete a.txt", "move a to", "copy “a.pdf to Work"
    ])
    func rejectsAmbiguousOrUnsupportedRequests(_ input: String) {
        #expect(throws: FileCommand.ParseError.self) { try FileCommand(parsing: input) }
    }

    @Test func keepsSourceSeparateFromNames() throws {
        let command = try FileCommand(parsing: "copie “Plano de aula.pdf” da pasta “Sala de estudo” para Revisão")
        #expect(command.filename == "Plano de aula.pdf")
        #expect(command.sourceName == "Sala de estudo")
        #expect(command.targetName == "Revisão")
        let folders = try FileCommand(parsing: "mova p2 de Pasta A para a pasta Pasta B")
        #expect(folders.sourceName == "Pasta A")
        #expect(folders.targetName == "Pasta B")
        #expect(try FileCommand(parsing: "move p2 from the folder Pasta A to the folder Pasta B") == folders)
        #expect(try FileCommand(parsing: "copie p2 de Arte e Cultura para Estudos").sourceName == "Arte e Cultura")
        #expect(try FileCommand(parsing: "renomeie p2 de Estudos para A pasta final.pdf").targetName == "A pasta final.pdf")
        let move = try FileCommand(parsing: "move exam.txt from My Files to Travel")
        #expect(move.sourceName == "My Files")
        #expect(move.filename == "exam.txt")
        #expect(try FileCommand(parsing: "envie Lista de compras.txt ao Lixo").sourceName == nil)
    }

    @Test func preservesQuotedFolderNamesAndFilenames() throws {
        let move = try FileCommand(parsing: #"move "Notes from Desktop" to "Trash""#)
        #expect(move.action == .move)
        #expect(move.filename == "Notes from Desktop")
        #expect(move.targetName == "Trash")
        let rename = try FileCommand(parsing: #"rename A.pdf to "A to B.pdf""#)
        #expect(rename.targetName == "A to B.pdf")
        #expect(FileCommand.action(in: "copy.pdf") == nil)
        #expect(FileCommand.action(in: "Trashcan") == nil)
    }

    @Test func ordinarySearchTermsDoNotEnterCommandMode() {
        #expect(FileCommand.action(in: "Mováveis.pdf") == nil)
        #expect(FileCommand.action(in: "Copiadora.pdf") == nil)
        #expect(FileCommand.action(in: "Renomeados.pdf") == nil)
        #expect(FileCommand.action(in: "Receitas da Ana") == nil)
    }

    @Test func parsesExplicitFileListsInOrder() throws {
        let pt = try FileCommand(parsing: #"mova “A e B.pdf”, p2 e "Plano de aula.txt" de Física para Arte e Cultura"#)
        let en = try FileCommand(parsing: #"move "A e B.pdf", p2, and "Plano de aula.txt" from Física to Arte e Cultura"#)
        #expect(pt == en)
        #expect(pt.filenames == ["A e B.pdf", "p2", "Plano de aula.txt"])
        #expect(pt.filename == nil)
        #expect(pt.sourceName == "Física")
        #expect(pt.targetName == "Arte e Cultura")
        let copy = try FileCommand(parsing: #"copy "A, B and C", notes.txt to Work"#)
        #expect(copy.action == .copy)
        #expect(copy.sourceName == nil)
        #expect(copy.filenames == ["A, B and C", "notes.txt"])
        #expect(try FileCommand(parsing: "mova a.txt e b.txt para Receitas").filenames == ["a.txt", "b.txt"])
        #expect(try FileCommand(parsing: #"copie "a.txt" e "b.txt" para "Receitas""#).filenames == ["a.txt", "b.txt"])
        #expect(try FileCommand(parsing: #"move "a and b.txt" to Work"#).filename == "a and b.txt")
    }

    @Test(arguments: [
        "copy a and a to Work", "copie a, , b para Y", "move ,a to B", "move a, to Work",
        "mova a e ../b para Y", "copy a and all files to Work", "mova a e apague b para X",
        "copy a and b from X or Z to Y", "rename a and b to C", "delete a, a",
        #"move "a" and "a" to Trash"#, "mova a e apague b para o Lixo", "envie a, ../b ao Lixo"
    ])
    func rejectsUnsafeLists(_ input: String) {
        #expect(throws: FileCommand.ParseError.self) { try FileCommand(parsing: input) }
    }

    @Test(arguments: [
        "mova os últimos 4 arquivos baixados para Receitas",
        "mova os últimos 4 downloads para Receitas",
        "mover os ultimos quatro arquivos baixados para a pasta Receitas",
        "mova os quatro arquivos baixados recentemente para Receitas",
        "mova os 4 últimos arquivos baixados recentemente para Receitas",
        "mova esses 4 arquivos baixados recentemente para Receitas",
        "move the last 4 downloads to Receitas",
        "Move the four most recent files to Receitas",
        "move the latest 4 files to Receitas"
    ])
    func recentSelectionIsSeparateFromLiteralNames(_ text: String) throws {
        let command = try FileCommand(parsing: text)
        #expect(command == (try FileCommand(action: .move, selection: .recent(4), targetName: "Receitas")))
        #expect(command.filenames.isEmpty)
        #expect(command.filename == nil)
    }

    @Test(arguments: [
        "copie todos os PDFs de X para Y", "copie todos os arquivos PDF da pasta X para a pasta Y",
        "copy all PDFs from X to Y", "Copy all the .PDF files from the folder X to Y"
    ])
    func recognizesFileTypesInBothLanguages(_ text: String) throws {
        let expected = try FileCommand(action: .copy, selection: .fileType(.fileExtension("pdf")),
                                       targetName: "Y", sourceName: "X")
        #expect(try FileCommand(parsing: text) == expected)
    }

    @Test func distinguishesFormatsFromLiteralNamesAndCategories() throws {
        let images = try FileCommand(parsing: #"mova todas as imagens de "Curso de Swift" para “Arte e Cultura”"#)
        #expect(images.selection == .fileType(.images))
        #expect(images.sourceName == "Curso de Swift" && images.targetName == "Arte e Cultura")
        #expect(try FileCommand(parsing: "move all images to A").selection == .fileType(.images))
        #expect(try FileCommand(parsing: "mova todos os vídeos para A").selection == .fileType(.videos))
        #expect(try FileCommand(parsing: "copy all audio files to A").selection == .fileType(.audio))
        #expect(try FileCommand(parsing: "copie todos os arquivos .swift para A").selection == .fileType(.fileExtension("swift")))
        #expect(try FileCommand(parsing: "copy all PNGs to A").selection == .fileType(.fileExtension("png")))
        #expect(try FileCommand(parsing: #"mova "todos os PDFs" para A"#).filename == "todos os PDFs")
        #expect(try FileCommand(parsing: "copy “all images” to B").filename == "all images")
    }

    @Test(arguments: [
        "mova todos os PDFs e JPGs de A para B", "copy all PDFs except a.pdf from X to Y",
        "move all PDFs from X including subfolders to Y", "copie todas as imagens de A para B recursivamente",
        "copy all .pḋf files to A", "copy all .tar.gz files to A", "copy all .* files to A", "mova todos os arquivos . para B",
        "mova todos os arquivos recentes para B", "copy all documents to B", "mova todos os PDFs de ../X para Y",
        "delete all images except a.jpg", "rename all PDFs to X", "envie todos os PDFs ou TXT ao Lixo"
    ])
    func rejectsUnsafeTypeFilters(_ text: String) {
        #expect(throws: FileCommand.ParseError.self) { try FileCommand(parsing: text) }
    }

    @Test(arguments: [
        "renomeie todos os PDFs de Faculdade para Aula-##",
        "renomeie todos os PDFs de Faculdade para Aula-01, Aula-02...",
        "renomeie todos os PDFs da pasta Faculdade para Aula-01, Aula-02, …",
        "rename all PDFs from Faculdade to Aula-##"
    ])
    func numberedRenamePreservesTheSelection(_ input: String) throws {
        let command = try FileCommand(parsing: input)
        #expect(command.action == .rename && command.sourceName == "Faculdade")
        #expect(command.selection == .fileType(.fileExtension("pdf")))
        #expect(command.targetName == "Aula-##")
        let rule = try #require(command.renameRule)
        #expect(rule.name(for: URL(filePath: "prova.final.PDF"), at: 0) == "Aula-01.PDF")
        #expect(rule.name(for: URL(filePath: "sem extensão"), at: 9) == "Aula-10")
        #expect(rule.name(for: URL(filePath: "foto.png"), at: 99) == "Aula-100.png")
    }

    @Test func numberedRenameSupportsExistingSelectors() throws {
        let list = try FileCommand(parsing: "renomeie “b e c.png” e a.txt de X para “Meu trabalho ###”")
        #expect(list.filenames == ["b e c.png", "a.txt"] && list.sourceName == "X")
        #expect(list.renameRule != nil)
        let recent = try FileCommand(parsing: "rename the last 3 files from Photos to Trip-#")
        #expect(recent.recentCount == 3 && recent.renameRule != nil)
        let all = try FileCommand(parsing: "renomeie todos os arquivos para Item-##")
        #expect(all.selection == .allDirectFiles && all.renameRule != nil)
        let single = try FileCommand(parsing: "rename “all files” to Report.txt")
        #expect(single.renameRule == nil && single.filename == "all files")
    }

    @Test(arguments: [
        "renomeie todos os PDFs de A para Aula", "rename a and b to ###",
        "renomeie a e b para Aula-01, Aula-03...", "rename all files to A-01, B-02...",
        "renomeie todos os arquivos para Aula-##.pdf", "rename all files to a-#-#",
        "rename all PDFs to ../A-##", "rename all images to .hidden-##",
        "rename all files from X including subfolders to Trip-##",
        "renomeie a e a para A-##", "renomeie a e b para Aula-## e apague os originais",
        "rename all PDFs to Trash"
    ])
    func rejectsAmbiguousOrUnsafeRenameRules(_ input: String) {
        #expect(throws: FileCommand.ParseError.self) { try FileCommand(parsing: input) }
    }

    @Test func allDirectFilesPreserveFoldersAndAction() throws {
        let pt = try FileCommand(parsing: #"copie TODOS os arquivos da pasta "Curso de Swift" para a pasta “Arte e Cultura”"#)
        let en = try FileCommand(parsing: #"copy all the files from the folder "Curso de Swift" to “Arte e Cultura”"#)
        #expect(pt == en)
        #expect(pt.action == .copy && pt.selection == .allDirectFiles)
        #expect(pt.sourceName == "Curso de Swift" && pt.targetName == "Arte e Cultura")
        let implicit = try FileCommand(parsing: "mova todos os arquivos para Projetos")
        #expect(implicit == (try FileCommand(action: .move, selection: .allDirectFiles, targetName: "Projetos")))
        #expect(try FileCommand(parsing: "move all files from A to B").selection == .allDirectFiles)
        #expect(try FileCommand(parsing: #"mova "todos os arquivos" para A"#).filename == "todos os arquivos")
        #expect(try FileCommand(parsing: "copy “all files” to B").filename == "all files")
        #expect(try FileCommand(parsing: #"copy all files from "Sem título" to B"#).sourceName == "Sem título")
    }

    @Test(arguments: [
        "rename all files from A to B", "envie todos os arquivos da pasta A e subpastas ao Lixo",
        "move all files from A except x to Trash", "mova todos os arquivos de A para a Lixeira",
        "copy all files from A including subfolders to B", "mova todos os arquivos de A para B recursivamente",
        "copie todos os arquivos da pasta A exceto b.txt para C", "copy all files except a.txt to B",
        "mova todos os arquivos e teste.txt para X", "copy all files from ../A to B",
        "copie todos os arquivos de A para B ou C", "move all files from A and its subfolders to B"
    ])
    func rejectsUnsafeAllFilesRequests(_ text: String) {
        #expect(throws: FileCommand.ParseError.self) { try FileCommand(parsing: text) }
    }

    @Test func directFileGroupsRequireAValidTarget() {
        for group in [FileCommand.Selection.allDirectFiles, .fileType(.images)] {
            #expect(throws: FileCommand.ParseError.self) {
                try FileCommand(action: .rename, selection: group, targetName: "Lixo")
            }
            #expect(throws: FileCommand.ParseError.self) {
                try FileCommand(action: .trash, selection: group, targetName: "Outra pasta")
            }
        }
    }

    @Test(arguments: [
        "envie a.txt e b.txt de X ao Lixo", "exclua a.txt, b.txt da pasta X",
        #"envie "a.txt" e "b.txt" de X ao Lixo"#, "mova a.txt e b.txt de X para o Lixo",
        "send a.txt and b.txt from X to Trash", #"move "a.txt" and "b.txt" from X to the Trash"#,
        "delete a.txt, b.txt from X", "trash a.txt and b.txt from X"
    ])
    func trashListsHaveOneOriginAndNoTransferDestination(_ input: String) throws {
        let expected = try FileCommand(action: .trash, filenames: ["a.txt", "b.txt"], targetName: "Lixo", sourceName: "X")
        #expect(try FileCommand(parsing: input) == expected)
    }

    @Test(arguments: [
        ("apague todos os arquivos", "delete all files", FileCommand.Selection.allDirectFiles),
        ("envie todos os arquivos da pasta X ao Lixo", "move all files from X to Trash", .allDirectFiles),
        ("exclua todos os PDFs de X", "send all PDFs from X to Trash", .fileType(.fileExtension("pdf"))),
        ("envie todas as imagens ao Lixo", "delete all images", .fileType(.images)),
        ("envie os últimos 2 arquivos ao Lixo", "delete the last two files", .recent(2)),
        ("apague os últimos 3 arquivos de X", "move the last 3 files from X to Trash", .recent(3))
    ])
    func trashGroupsPreserveScope(_ portuguese: String, _ english: String, _ selection: FileCommand.Selection) throws {
        let command = try FileCommand(parsing: portuguese)
        #expect(command.action == .trash && command.selection == selection)
        #expect(command.sourceName == (english.contains("from X") ? "X" : nil))
        #expect(try FileCommand(parsing: english) == command)
    }

    @Test(arguments: [
        "delete a and b permanently", "delete all files from X including subfolders",
        "exclua todos os PDFs da pasta X definitivamente", "exclua a e b e esvazie o Lixo",
        "apague todos os arquivos de X ou Y", "send a and b from ../X to Trash",
        "envie todos os arquivos e b.txt ao Lixo", "delete a and move b", "delete all folders",
        "delete the last 2 files from X recursively", "trash a and b except c"
    ])
    func rejectsUnsafeTrashBatches(_ text: String) {
        #expect(throws: FileCommand.ParseError.self) { try FileCommand(parsing: text) }
    }

    @Test func recentSelectionPreservesTheFolders() throws {
        let pt = try FileCommand(parsing: #"copie os 2 arquivos mais recentes da pasta "Curso de Swift" para “Arte e Cultura”"#)
        let en = try FileCommand(parsing: #"copy the last two files from "Curso de Swift" to "Arte e Cultura""#)
        #expect(pt == en)
        #expect(pt.selection == .recent(2))
        #expect(pt.sourceName == "Curso de Swift")
        #expect(pt.targetName == "Arte e Cultura")
        #expect(try FileCommand(parsing: "copie 1 arquivo mais recente de Estudos para A").selection == .recent(1))
        #expect(try FileCommand(parsing: #"copy "the last 2 files" to A"#).selection == .named(["the last 2 files"]))
    }

    @Test(arguments: [
        "move the last -2 files to A", "mova os últimos 0 arquivos para A",
        "mova os últimos 999999999999999999999999 downloads para A",
        "copy the latest 2 PDFs to A", "copie os 4 arquivos para A",
        "mova os últimos 3 arquivos baixados de X para Y",
        "mova os últimos 2 arquivos e a.txt para Y", "move the last 3 files to Trash forever",
        "envie os últimos 0 arquivos ao Lixo", "delete the last two files permanently",
        "renomeie os últimos 4 arquivos para X", "copy the last 2 files from ../A to Y",
        "copy the last 3 files to A or B", "mova os últimos 3 arquivos para A e apague B"
    ])
    func rejectsInvalidOrUnsafeRecentCommands(_ text: String) {
        #expect(throws: FileCommand.ParseError.self) { try FileCommand(parsing: text) }
    }
}

@Suite struct CommandCompletionTests {
    @Test(arguments: [
        "mova p2", "COPIE A.pdf, p2", "renomear A.pdf e p2", "envie “p2",
        "  move p2", "copy A.pdf and p2", "delete p2", "send \"p2", "trash p2"
    ])
    func completesOnlyActiveFile(_ text: String) throws {
        let request = try #require(FileCommand.Completion(text, cursor: text.utf16.count))
        #expect(request.kind == .file(source: nil))
        #expect(request.prefix == "p2")
        let value = try #require(request.replacement(for: "P2 de Março.jpeg"))
        let completed = (text as NSString).replacingCharacters(in: request.range, with: value)
        #expect(completed.hasSuffix("P2 de Março.jpeg\"") || completed.hasSuffix("P2 de Março.jpeg”"))
        let prefix = text.dropLast(text.hasSuffix("“p2") || text.hasSuffix("\"p2") ? 3 : 2)
        #expect(completed == prefix + value)
    }

    @Test(arguments: ["mova p2 de au", "envie p2 da pasta au", "delete p2 from au", "copy a from the folder au"])
    func origin(_ text: String) throws {
        let request = try #require(FileCommand.Completion(text, cursor: text.utf16.count))
        #expect(request.kind == .origin)
        #expect(request.prefix == "au")
    }

    @Test(arguments: ["move p2 from Notes to the folder fi", "copie todos os PDFs de Aulas para a pasta fi"])
    func destination(_ text: String) throws {
        let request = try #require(FileCommand.Completion(text, cursor: text.utf16.count))
        #expect(request.kind == .destination)
        #expect(request.prefix == "fi")
    }

    @Test func preservesSuffixAndQuotes() throws {
        let prefix = #"  copie "🧪 e teste.pdf" e "rel"#
        let text = prefix + #"atório" de "Aulas de Física" para Entregas"#
        let request = try #require(FileCommand.Completion(text, cursor: prefix.utf16.count))
        #expect(request.kind == .file(source: "Aulas de Física"))
        #expect(request.prefix == "rel")
        let file = #"Relatório "A", parte 2.pdf"#
        let replacement = try #require(request.replacement(for: file))
        let command = try FileCommand(parsing: (text as NSString).replacingCharacters(in: request.range, with: replacement))
        #expect(command.filenames == ["🧪 e teste.pdf", file])
        #expect(command.targetName == "Entregas")
        #expect(command.sourceName == "Aulas de Física")
        #expect(request.replacement(for: "bad\nname") == nil)
        #expect(request.replacement(for: "a\"b”") == nil)
    }

    @Test(arguments: ["p2", "mova ", "mova ../p", "rename p2 to New", "renomeie A para fi",
                      "envie p2 ao Lixo", "send p2 to Tr", "delete p2 to Trash", "copie \"\""])
    func ignoresNonReferences(_ text: String) {
        #expect(FileCommand.Completion(text, cursor: text.utf16.count) == nil)
    }
}
