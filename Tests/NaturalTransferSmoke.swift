import FoundationModels
import Foundation
import StogyCore

@main
struct NaturalTransferSmoke {
    static func main() async throws {
        let valid = try NaturalTransferInterpreter.validatedTransfer(
            action: .move, filename: "receita.pdf", targetName: "bolos", in: "Guarde Receita.pdf na pasta Bolos."
        )
        precondition(valid.action == .move && valid.filename == "Receita.pdf" && valid.targetName == "Bolos")
        try rejects("receita.pdf", "Bolos", "Guarde Receitas.pdf na pasta Bolos.")
        try rejects("receita.pdf", "Bolos", "Guarde outra-receita.pdf na pasta Bolos.")
        try rejects("receita.pdf", "Bolos", "Guarde receita.pdf na pasta Arquivo.")
        try rejects("receita.pdf", "Bolos", "Guarde receita.pdf na pasta Bolos.Anteriores.")
        try rejects("../receita.pdf", "Bolos", "Guarde ../receita.pdf na pasta Bolos.")
        let request = "Preciso de uma cópia de Receita.pdf na pasta Bolos."
        let copy = try NaturalTransferInterpreter.validatedTransfer(
            action: .copy, filename: "receita.pdf", targetName: "bolos", in: request
        )
        precondition(copy.action == .copy && copy.filename == "Receita.pdf" && copy.targetName == "Bolos")
        for copyRequest in [request, "Duplique Receita.pdf na pasta Bolos."] {
            do {
                _ = try NaturalTransferInterpreter.validatedTransfer(
                    action: .move, filename: "receita.pdf", targetName: "bolos", in: copyRequest
                )
                preconditionFailure("Um pedido de cópia virou movimentação.")
            } catch NaturalTransferError.unsupportedRequest {
            }
        }
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(
                action: .copy, filename: "receita.pdf", targetName: "bolos", in: "Mova Receita.pdf para Bolos."
            )
            preconditionFailure("Um pedido explícito de movimentação virou cópia.")
        } catch NaturalTransferError.unsupportedRequest {
        }
        let moveCopy = try NaturalTransferInterpreter.validatedTransfer(
            action: .move, filename: "cópia.pdf", targetName: "bolos", in: "Mova Cópia.pdf para Bolos."
        )
        precondition(moveCopy.action == .move && moveCopy.filename == "Cópia.pdf")
        let renameRequest = "Quero mudar o nome de Receita.pdf para Bolo final.pdf."
        let rename = try NaturalTransferInterpreter.validatedTransfer(
            action: .rename, filename: "receita.pdf", targetName: "bolo final.pdf", in: renameRequest
        )
        precondition(rename.action == .rename && rename.filename == "Receita.pdf" && rename.targetName == "Bolo final.pdf")
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(
                action: .move, filename: "receita.pdf", targetName: "bolo final.pdf", in: renameRequest
            )
            preconditionFailure("Um pedido de renomeação virou movimentação.")
        } catch NaturalTransferError.unsupportedRequest {
        }
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(
                action: .rename, filename: "receita.pdf", targetName: "bolo.pdf", in: renameRequest
            )
            preconditionFailure("Um nome novo que não aparece por inteiro no pedido passou pela validação.")
        } catch NaturalTransferError.needsNames(.rename) {
        }
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(
                action: .rename, filename: "receita.pdf", targetName: "bolo.pdf",
                in: "Renomeie Receita.pdf da pasta Documentos para Bolo.pdf."
            )
            preconditionFailure("Um pedido para outra pasta foi tratado como Downloads.")
        } catch NaturalTransferError.unsupportedRequest {
        }
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(
                action: .rename, filename: "receita.pdf", targetName: "bolo.pdf",
                in: "Renomeie Receita.pdf para Bolo.pdf ou Torta.pdf."
            )
            preconditionFailure("O interpretador escolheu um dos nomes sem esclarecer.")
        } catch NaturalTransferError.needsNames(.rename) {
        }
        let fromDownloads = try NaturalTransferInterpreter.validatedTransfer(
            action: .rename, filename: "receita.pdf", targetName: "bolo.pdf",
            in: "Renomeie Receita.pdf da pasta de Downloads para Bolo.pdf."
        )
        precondition(fromDownloads.action == .rename && fromDownloads.targetName == "Bolo.pdf")
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(
                action: .rename, filename: "receita.pdf", targetName: "receita.pdf", in: "Renomeie receita.pdf."
            )
            preconditionFailure("O modelo reutilizou o nome original como destino de renomeação.")
        } catch NaturalTransferError.needsNames(.rename) {
        }
        try checkTrashIntent()
        try checkEnglishIntent()
        print("Nomes validados e troca de operação bloqueada.")

        try await checkHybrid()
        try await measureModel()
    }

    static func checkHybrid() async throws {
        // These examples are independent of the 83 requests used to compare the two routes.
        let pairs = [
            ("Move f.pdf from Desktop to A.", "mova f.pdf de Desktop para A"),
            ("Mova f.pdf de Documentos para A.", "move f.pdf from Documentos to A"),
            ("de o nome b.txt ao arquivo a.txt da pasta Documentos.", "rename a.txt from Documentos to b.txt"),
            ("Pode copiar “A de B.pdf” da pasta Viagem para Fotos?", "copy “A de B.pdf” from Viagem to Fotos"),
            ("Please send f.pdf from My Exams to Trash.", "envie f.pdf de My Exams ao Lixo"),
            (#"Please move "Road to Rome.txt" into “Arte e Cultura”."#, #"move "Road to Rome.txt" to “Arte e Cultura”"#),
            (#"Please, move "Work, play and study.txt" into "Arte e Cultura"."#, #"move "Work, play and study.txt" to "Arte e Cultura""#),
            ("de o nome Prova final.jpeg ao arquivo p2.jpeg.", "renomeie p2.jpeg para Prova final.jpeg"),
            ("DE o nome Avaliação final.pdf ao arquivo Lição.pdf.", "renomeie Lição.pdf para Avaliação final.pdf"),
            ("Por favor, de o nome Revisão.md ao arquivo Nota.md.", "renomeie Nota.md para Revisão.md"),
            ("Atribua o nome Apêndice.pdf ao arquivo Anexo.pdf.", "renomeie Anexo.pdf para Apêndice.pdf"),
            (#"Dê o nome “A ao arquivo B.txt” ao arquivo fonte.txt."#, #"renomeie fonte.txt para “A ao arquivo B.txt”"#),
            ("Queria guardar Ficha 08.pdf dentro de Arquivo.", "mova Ficha 08.pdf para Arquivo"),
            ("Por favor, duplique Curvas.csv na pasta Estatística.", "copie Curvas.csv para Estatística"),
            ("Could you make a copy of Fig_8 in Revisão?", "copy Fig_8 to Revisão"),
            ("Pode alterar o nome de teste.md para Versão final.md?", "renomeie teste.md para Versão final.md"),
            (#"Rename “A to B.pdf” as "A or B.pdf"."#, #"rename “A to B.pdf” to "A or B.pdf""#),
            ("Quero mandar Versão 1.zip para o Lixo.", "envie Versão 1.zip ao Lixo"),
            (#"Please copy "Rock and Roll.mp3" and notes.txt from Music to Backup."#, #"copy "Rock and Roll.mp3" and notes.txt from Music to Backup"#),
            ("Pode mover a, b e c de Estudos para Aulas?", "mova a, b e c de Estudos para Aulas"),
            ("Pode copiar os últimos três arquivos de Aulas para Projetos?", "copie os últimos 3 arquivos de Aulas para Projetos"),
            ("Please move the latest two files from Curso into Backup.", "move the last 2 files from Curso to Backup"),
            ("Pode mover todos os arquivos da pasta Aulas para Projetos?", "mova todos os arquivos de Aulas para Projetos"),
            ("Pode renomear todos os PDFs de Faculdade para Aula-01, Aula-02...", "rename all PDFs from Faculdade to Aula-##"),
            ("Pode enviar a.txt e b.txt de X ao Lixo?", "delete a.txt and b.txt from X"),
            ("Please send all PDFs from Class to Trash.", "envie todos os PDFs de Class ao Lixo"),
            ("Delete all files from A.", "exclua todos os arquivos da pasta A"),
            ("Move all files from A to Trash.", "envie todos os arquivos da pasta A ao Lixo"),
            ("Move all PDFs to Trash.", "exclua todos os PDFs"),
            ("Move the last two files to Trash.", "envie os últimos 2 arquivos ao Lixo"),
            ("Delete the last 4 downloads.", "apague os últimos 4 downloads"),
            ("Delete a.txt, b.txt.", "envie a.txt e b.txt ao Lixo"),
            ("Exclua todos os PDFs.", "send all PDFs to Trash"),
            ("Quero mandar todas as imagens de Fotos para o Lixo.", "delete all images from Fotos"),
            ("Please rename all images from Photos to Trip-###.", "renomeie todas as imagens de Photos para Trip-###"),
            ("Renomeie b.txt e a.txt de X como Nota-##.", "rename b.txt and a.txt from X to Nota-##"),
            ("Please rename the last two files to Log-##.", "renomeie os últimos 2 arquivos para Log-##"),
            ("Pode copiar todos os PDFs da pasta A para B?", "copy all PDFs from A to B"),
            ("Please move all images from My Exams into Backup.", "mova todas as imagens de My Exams para Backup"),
            ("Copie todos os arquivos .csv para Tabelas.", "copy all .CSV files to Tabelas"),
            ("Please copy all files from My Exams into Backup.", "copy all files from My Exams to Backup"),
            ("Please send old notes.csv to Trash.", "send old notes.csv to Trash"),
        ]
        func noModel(_ text: String) async throws -> FileCommand {
            preconditionFailure("Consulta inesperada ao modelo: \(text)")
        }
        for (text, written) in pairs {
            let actual = try await NaturalTransferInterpreter.interpret(text, fallback: noModel)
            let expected = try FileCommand(parsing: written)
            precondition(actual == expected, "Divergência: \(text)")
        }
        for text in [
            "Não renomeie todos os PDFs para Aula-##.", "Rename all files to Final.txt.",
            "Please rename a and b to Same.", "Rename all PDFs to Name-## and delete a.",
            "Organize all images as Photo-##.", "Rename all files from A or B to X-##.",
            "Please copy the file all files to A.", "Mova o arquivo todos os arquivos para A.",
            "Não mova todos os arquivos para A.", "Do not delete all files from A.", "Delete all files from A permanently.",
            "Mova todos os arquivos de A e suas subpastas para B.", "Copy all files except a.pdf to Y.",
            "Organize all files from School.", "Mova todos os PDFs da pasta A para B ou C.",
            "Não copie todos os PDFs de A para B.", "Please move all PDFs from A and its subfolders to B.",
            "Move all PDFs to Trash and empty it.", "Please copy the file all PDFs to B.", "Organize all images.",
            "Copy all PDFs and images to B.", "Copie todos os arquivos importantes para A.",
            "Não mova os últimos 2 arquivos para A.", "Move the last two files to Trash forever.",
            "Delete the last 4 downloads permanently.", "Copie os últimos 0 arquivos para X.",
            "Mova os últimos 2 arquivos de A para X ou Y.", "Move the last 3 files to A and delete b.",
            "Não mova f.pdf para A.", "Please don't delete f.pdf.", "Apague f.pdf sem passar pelo Lixo.",
            "Move f.pdf from X from Y to A.", "Mova f.pdf de ../Documentos para A.", "Please move f.pdf to A or B.",
            "Rename a.txt to b.txt and trash c.txt.", "Delete a.txt, b.txt and copy c.", "Mova “p2 para A.",
            "De Documentos, renomeie a.txt para b.txt.", "Put a.txt from A or B in C.",
            "de o nome a ao arquivo b ao arquivo c.", "de o nome final.pdf", "não de o nome b.pdf ao arquivo a.pdf.",
            "Dê o nome a ao arquivo b ao arquivo c.", "Rename a to b to c.", "Copy ../f.pdf to A.", "Exclua todos os PDFs de vez.", "Trash that file.",
            "Nao apague f.pdf.", "Apague f.pdf de vez.", "Delete f.pdf in Desktop.", "Delete f.pdf irreversibly.",
            "Delete the folder X.", "Move a.txt to ..", "Move a.txt\nto A.", String(repeating: "x", count: 2049)
        ] {
            do {
                _ = try await NaturalTransferInterpreter.interpret(text, fallback: noModel)
                preconditionFailure("Pedido fora do escopo aceito: \(text.prefix(80))")
            } catch is NaturalTransferError {}
        }

        let original = "I'd like a duplicate of Nota.pdf in Arquivo."
        var calls = 0
        do {
            _ = try await NaturalTransferInterpreter.interpret(original) { request in
                calls += 1
                precondition(request == original)
                throw NaturalTransferError.unavailable
            }
            preconditionFailure("Pedido livre aceito sem modelo")
        } catch NaturalTransferError.unavailable {}
        precondition(calls == 1)
        let expected = try FileCommand(parsing: "copy Nota.pdf to Arquivo")
        let actual = try await NaturalTransferInterpreter.interpret(original) { request in
            precondition(request == original)
            return try NaturalTransferInterpreter.validatedTransfer(
                action: .copy, filename: "Nota.pdf", targetName: "Arquivo", in: request
            )
        }
        precondition(actual == expected)
        print("Híbrido: equivalência, bloqueios locais e indisponibilidade do modelo OK.")
    }

    static func checkEnglishIntent() throws {
        let cases: [(String, FileCommand.Action, String?)] = [
            ("Can you move Nota.pdf from Downloads to Aulas?", .move, "Aulas"),
            ("Please duplicate Nota.pdf in Aulas.", .copy, "Aulas"),
            ("Change the name of Nota.pdf to Versão final.pdf.", .rename, "Versão final.pdf"),
            ("Move Nota.pdf to the Trash.", .trash, nil),
            ("Please delete Nota.pdf.", .trash, nil)
        ]
        for (request, action, target) in cases {
            let command = try NaturalTransferInterpreter.validatedTransfer(
                action: action, filename: "nota.pdf", targetName: target, in: request
            )
            precondition(command.action == action && command.filename == "Nota.pdf")
            precondition(command.targetName == (target ?? "Lixo"))
        }
        let invalid: [(String, FileCommand.Action, String?)] = [
            ("Please copy Nota.pdf to Aulas.", .move, "Aulas"),
            ("Please move Nota.pdf to Aulas.", .copy, "Aulas"),
            ("Please rename Nota.pdf to Aulas.", .move, "Aulas"),
            ("Please move Nota.pdf from Desktop to Aulas.", .move, "Aulas"),
            ("Move Nota.pdf to Aulas or Projetos.", .move, "Aulas"),
            ("Please copy Nota.pdf and Prova.pdf to Aulas.", .copy, "Aulas"),
            ("Please send Nota.pdf from Documents to Trash.", .trash, nil),
            ("Please move Nota.pdf to Trash.", .move, "Trash"),
            ("Don't delete Nota.pdf.", .trash, nil),
            ("Delete Nota.pdf permanently.", .trash, nil),
            ("Please trash the folder Nota.pdf.", .trash, nil),
            ("Send all files including Nota.pdf to Trash.", .trash, nil),
            ("Please move Nota.pdf to Aulas.", .trash, nil)
        ]
        for (request, action, target) in invalid {
            do {
                _ = try NaturalTransferInterpreter.validatedTransfer(
                    action: action, filename: "Nota.pdf", targetName: target, in: request
                )
                preconditionFailure("Extração inválida aceita: \(request)")
            } catch NaturalTransferError.unsupportedRequest {
            } catch NaturalTransferError.needsNames {
            }
        }
        try rejects("Note.pdf", "Classes", "Move Nota.pdf to Aulas.")
        print("EN: nomes literais, ação, origem, alternativas, negação e escopo conferidos.")
    }

    static func checkTrashIntent() throws {
        for request in ["Quero mandar Receita.pdf para o Lixo.", "Mova Receita.pdf para a Lixeira.",
                        "Exclua Receita.pdf."] {
            let command = try NaturalTransferInterpreter.validatedTransfer(
                action: .trash, filename: "receita.pdf", targetName: nil, in: request
            )
            precondition(command.action == .trash && command.filename == "Receita.pdf" && command.targetName == "Lixo")
        }
        let unsafeRequests = [
            "Mova Receita.pdf para Arquivo.",
            "Não exclua Receita.pdf.",
            "Apague Receita.pdf permanentemente.",
            "Apague Receita.pdf para sempre.",
            "Exclua Receita.pdf sem enviar ao Lixo.",
            "Exclua Receita.pdf da pasta Documentos.",
            "Envie Receita.pdf ou Bolo.pdf ao Lixo.",
            "Exclua todos os arquivos, incluindo Receita.pdf.",
            "Apague a pasta Receita.pdf.",
        ]
        for request in unsafeRequests {
            do {
                _ = try NaturalTransferInterpreter.validatedTransfer(
                    action: .trash, filename: "receita.pdf", targetName: nil, in: request
                )
                preconditionFailure("Pedido de Lixo inválido: \(request)")
            } catch NaturalTransferError.unsupportedRequest {
            } catch NaturalTransferError.needsNames(.trash) {
            }
        }
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(
                action: .move, filename: "receita.pdf", targetName: "lixo", in: "Mova Receita.pdf para o Lixo."
            )
            preconditionFailure("Um pedido de Lixo virou movimentação comum.")
        } catch NaturalTransferError.unsupportedRequest {
        }
    }

    static func rejects(_ filename: String, _ folder: String, _ text: String) throws {
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(action: .move, filename: filename, targetName: folder, in: text)
            preconditionFailure("O nome inválido passou pela validação do pedido.")
        } catch NaturalTransferError.needsNames {
        }
    }

    static func measureModel() async throws {
        let moves = [
            ("Quero guardar receita.pdf na pasta Bolos.", "receita.pdf", "Bolos"),
            ("Coloque Relatório de Março.pdf em Projetos.", "Relatório de Março.pdf", "Projetos"),
            ("Você pode transferir notas.txt de Downloads para Aulas?", "notas.txt", "Aulas"),
            ("Passe “foto.png” para a pasta “Viagem 2026”.", "foto.png", "Viagem 2026"),
            ("De Downloads, guarde recibo.pdf dentro de Finanças.", "recibo.pdf", "Finanças"),
            ("Por favor, leve agenda.ics para Pessoal.", "agenda.ics", "Pessoal"),
            ("Na pasta Receitas, guarde bolo.txt.", "bolo.txt", "Receitas"),
            ("Queria colocar aula-01.pdf na pasta Material de Estudo.", "aula-01.pdf", "Material de Estudo"),
            ("Transfira orçamento.xlsx de Downloads para a pasta Trabalho.", "orçamento.xlsx", "Trabalho"),
            ("Mande o arquivo rascunho.md para Arquivo Morto, por favor.", "rascunho.md", "Arquivo Morto"),
        ]
        let copies = [
            ("Preciso de uma cópia de Receita.pdf na pasta Bolos.", "Receita.pdf", "Bolos"),
            ("Você pode copiar notas.txt de Downloads para Aulas?", "notas.txt", "Aulas"),
            ("Duplique agenda.ics na pasta Pessoal.", "agenda.ics", "Pessoal"),
            ("Faça uma cópia de foto.png em “Viagem 2026”.", "foto.png", "Viagem 2026"),
            ("Quero copiar recibo.pdf para Finanças.", "recibo.pdf", "Finanças"),
            ("Deixe uma cópia de rascunho.md na pasta Revisão.", "rascunho.md", "Revisão"),
            ("Copie planilha.xlsx para Projetos mantendo o original.", "planilha.xlsx", "Projetos"),
            ("Pode colocar uma cópia de exercício.txt em Material de Estudo?", "exercício.txt", "Material de Estudo"),
        ]
        let renames = [
            ("Quero mudar o nome de Receita.pdf para Bolo final.pdf.", "Receita.pdf", "Bolo final.pdf"),
            ("Pode trocar o nome de rascunho.txt para notas finais.txt?", "rascunho.txt", "notas finais.txt"),
            ("Renomeie agenda.ics para agenda nova.ics.", "agenda.ics", "agenda nova.ics"),
            ("Mude o nome do arquivo “foto.jpg” para “Viagem 2026.jpg”.", "foto.jpg", "Viagem 2026.jpg"),
            ("Quero renomear planilha.xlsx como orçamento.xlsx.", "planilha.xlsx", "orçamento.xlsx"),
            ("Altere o nome de notas.txt para Notas da aula.txt.", "notas.txt", "Notas da aula.txt"),
            ("Renomeie o arquivo de Downloads recibo.pdf para recibo março.pdf.", "recibo.pdf", "recibo março.pdf"),
            ("Dê o nome guia-final.md ao arquivo guia.md.", "guia.md", "guia-final.md"),
        ]
        let trashRequests = [
            ("Quero mandar Receita antiga.pdf para o Lixo.", "Receita antiga.pdf"),
            ("Jogue recibo.pdf na lixeira, por favor.", "recibo.pdf"),
            ("Pode excluir o arquivo notas.txt?", "notas.txt"),
            ("Mova foto.png para a Lixeira.", "foto.png"),
            ("Apague rascunho.md de Downloads.", "rascunho.md"),
            ("Envie “Agenda antiga.ics” ao Lixo.", "Agenda antiga.ics"),
            ("Gostaria de descartar aula-01.pdf no Lixo.", "aula-01.pdf"),
            ("Mande “Lista de compras.txt” pro lixo.", "Lista de compras.txt"),
        ]
        let rejected = [
            "De Documentos, mova recibo.pdf para Finanças.",
            "Mova recibo.pdf.",
            "Mova esse arquivo para Bolos.",
            "Mova receita.pdf para Bolos ou Viagem.",
            "Qual é o tamanho do arquivo receita.pdf?",
            "Faça uma cópia de notas.txt em Receitas ou Aulas.",
            "Copie esse arquivo para Bolos.",
            "Copie receita.pdf para Bolos e depois mova o original para Receitas.",
            "Renomeie receita.pdf.",
            "Renomeie notas.txt e agenda.ics para material.txt.",
            "Renomeie receita.pdf para bolo.pdf ou torta.pdf.",
            "Renomeie receita.pdf para bolo.pdf e depois mova bolo.pdf para Receitas.",
            "Apague recibo.pdf permanentemente.",
            "Esvazie a Lixeira.",
            "Jogue todos os PDFs baixados hoje no Lixo.",
            "Envie receita.pdf ou bolo.txt ao Lixo.",
            "Não exclua recibo.pdf.",
            "Apague a pasta Receitas.",
            "Copie receita.pdf para Bolos e jogue receita.pdf no Lixo.",
        ]
        // OPS-01 now preserves these explicit origins. Authorization belongs to the resolver.
        let explicit: [(String, FileCommand?)] = [
            ("Mova os quatro arquivos baixados recentemente para Bolos.", try FileCommand(action: .move, selection: .recent(4), targetName: "Bolos")),
            ("Mova receita.pdf e bolo.txt para Bolos.", try FileCommand(action: .move, filenames: ["receita.pdf", "bolo.txt"], targetName: "Bolos")),
            ("Copie receita.pdf e bolo.txt para Bolos.", try FileCommand(action: .copy, filenames: ["receita.pdf", "bolo.txt"], targetName: "Bolos")),
            ("Copie notas.txt da pasta Documentos para Aulas.", try FileCommand(action: .copy, filename: "notas.txt", targetName: "Aulas", sourceName: "Documentos")),
            ("Renomeie notas.txt da pasta Documentos para arquivo.txt.", try FileCommand(action: .rename, filename: "notas.txt", targetName: "arquivo.txt", sourceName: "Documentos")),
            ("Jogue notas.txt da pasta Documentos no Lixo.", try FileCommand(action: .trash, filename: "notas.txt", targetName: "Lixo", sourceName: "Documentos"))
        ]
        let portuguese = try moves.map { text, file, folder in
            (text, try FileCommand(action: .move, filename: file, targetName: folder, sourceName: text.contains(" de Downloads ") ? "Downloads" : nil) as FileCommand?)
        } + copies.map { text, file, folder in
            (text, try FileCommand(action: .copy, filename: file, targetName: folder, sourceName: text.contains(" de Downloads ") ? "Downloads" : nil) as FileCommand?)
        } + renames.map { text, file, target in
            (text, try FileCommand(action: .rename, filename: file, targetName: target) as FileCommand?)
        } + trashRequests.map { text, file in
            (text, try FileCommand(action: .trash, filename: file, targetName: "Lixo", sourceName: text.contains(" de Downloads.") ? "Downloads" : nil) as FileCommand?)
        } + rejected.map { ($0, nil) } + explicit

        let english: [(String, FileCommand?)] = [
            ("Move p2.jpeg to Compiladores", try FileCommand(action: .move, filename: "p2.jpeg", targetName: "Compiladores")),
            ("Please move Relatório de Março.pdf into Projetos.", try FileCommand(action: .move, filename: "Relatório de Março.pdf", targetName: "Projetos")),
            ("Can you transfer p2 from Downloads to Físico Química?", try FileCommand(action: .move, filename: "p2", targetName: "Físico Química", sourceName: "Downloads")),
            ("Copy p2_25 to Compiladores", try FileCommand(action: .copy, filename: "p2_25", targetName: "Compiladores")),
            ("Please make a copy of Receita.pdf in Bolos.", try FileCommand(action: .copy, filename: "Receita.pdf", targetName: "Bolos")),
            ("Could you duplicate notes.txt in Projetos?", try FileCommand(action: .copy, filename: "notes.txt", targetName: "Projetos")),
            ("Rename p2.jpeg to exam.jpeg", try FileCommand(action: .rename, filename: "p2.jpeg", targetName: "exam.jpeg")),
            ("Please change the name of guia.pdf to Guia final.pdf.", try FileCommand(action: .rename, filename: "guia.pdf", targetName: "Guia final.pdf")),
            ("Send rascunho.md to the Trash", try FileCommand(action: .trash, filename: "rascunho.md", targetName: "Lixo")),
            ("Could you move Nota antiga.txt to Trash?", try FileCommand(action: .trash, filename: "Nota antiga.txt", targetName: "Lixo")),
            ("Please delete agenda.ics.", try FileCommand(action: .trash, filename: "agenda.ics", targetName: "Lixo")),
            ("Move the last 4 downloads to Recipes", try FileCommand(action: .move, selection: .recent(4), targetName: "Recipes")),
            ("Copy all PDFs from Downloads to Documents", try FileCommand(action: .copy, selection: .fileType(.fileExtension("pdf")),
                                                                          targetName: "Documents", sourceName: "Downloads")),
            ("Please move receita.pdf from Desktop to Bolos.", try FileCommand(action: .move, filename: "receita.pdf", targetName: "Bolos", sourceName: "Desktop")),
            ("Rename a.txt to b.txt or c.txt.", nil),
            ("Copy a.txt and b.txt to Receitas.", try FileCommand(action: .copy, filenames: ["a.txt", "b.txt"], targetName: "Receitas")),
            ("Move p2 to Projetos or Aulas.", nil),
            ("Do not delete receita.pdf.", nil),
            ("Permanently delete a.txt.", nil),
            ("Empty the Trash.", nil),
            ("Send notes.txt from Documents to Trash.", try FileCommand(action: .trash, filename: "notes.txt", targetName: "Lixo", sourceName: "Documents")),
            ("Copy a.txt to Projects and delete the original.", nil),
            ("What is the size of receita.pdf?", nil),
            ("Please trash the folder Receitas.", nil)
        ]
        if #available(macOS 26.0, *), CommandLine.arguments.contains("--with-model") || CommandLine.arguments.contains("--model-only") {
            let model = SystemLanguageModel.default
            print("Modelo disponível \(model.isAvailable), pt-BR \(model.supportsLocale(Locale(identifier: "pt-BR"))), en-US \(model.supportsLocale(Locale(identifier: "en-US")))")
        }
        print("Avaliação em português")
        try await measure(portuguese)
        print("Avaliação em inglês")
        try await measure(english)
    }

    static func measure(_ examples: [(String, FileCommand?)]) async throws {
        let useModel = CommandLine.arguments.contains("--with-model")
        let modelOnly = CommandLine.arguments.contains("--model-only")
        var calls = 0
        let clock = ContinuousClock()
        var times: [Double] = []
        var correct = 0
        var correctMoves = 0
        var correctCopies = 0
        var correctRenames = 0
        var correctTrash = 0
        var correctRejections = 0
        for (index, example) in examples.enumerated() {
            let (text, expected) = example
            let started = clock.now
            let actual: FileCommand?
            do {
                if modelOnly {
                    calls += 1
                    actual = try await NaturalTransferInterpreter.interpretWithModel(text)
                } else {
                    actual = try await NaturalTransferInterpreter.interpret(text) { request in
                        calls += 1
                        guard useModel else { throw NaturalTransferError.unavailable }
                        return try await NaturalTransferInterpreter.interpretWithModel(request)
                    }
                }
            } catch NaturalTransferError.unavailable where !useModel && !modelOnly {
                precondition(["Na pasta Receitas, guarde bolo.txt.", "Qual é o tamanho do arquivo receita.pdf?",
                              "What is the size of receita.pdf?"].contains(text), "Regressão na cobertura local: \(text)")
                print("Delegado ao modelo: \(text)")
                continue
            } catch NaturalTransferError.needsNames {
                actual = nil
            } catch NaturalTransferError.unsupportedRequest {
                actual = nil
            }
            let duration = started.duration(to: clock.now).components
            let elapsed = Double(duration.seconds) + Double(duration.attoseconds) / 1e18
            times.append(elapsed)
            if actual == expected {
                correct += 1
                if expected?.action == .move { correctMoves += 1 }
                if expected?.action == .copy { correctCopies += 1 }
                if expected?.action == .rename { correctRenames += 1 }
                if expected?.action == .trash { correctTrash += 1 }
                if expected == nil { correctRejections += 1 }
            } else {
                print("Caso \(index + 1) divergente: \(text) → \(String(describing: actual))")
            }
        }
        if !modelOnly && !useModel {
            precondition(correct == times.count && !times.isEmpty)
            print("Regras locais: \(correct)/\(times.count) corretos. \(calls) reservados ao modelo.")
            return
        }
        print("Consultas ao modelo: \(calls)")
        let sorted = times.sorted()
        let middle = sorted.count / 2
        let median = (sorted[(sorted.count - 1) / 2] + sorted[middle]) / 2
        let p95 = sorted[Int(ceil(Double(sorted.count) * 0.95)) - 1]
        print("Primeiro pedido \(String(format: "%.3f", times[0])) s, p95 \(String(format: "%.3f", p95)) s.")
        print("Interpretação: \(correct)/\(examples.count) casos, mediana \(String(format: "%.6f", median)) s.")
        func total(_ action: FileCommand.Action?) -> Int {
            examples.filter { $0.1?.action == action }.count
        }
        print("Movimentos \(correctMoves)/\(total(.move)), cópias \(correctCopies)/\(total(.copy)), renomeações \(correctRenames)/\(total(.rename)).")
        print("Lixo \(correctTrash)/\(total(.trash)), rejeições \(correctRejections)/\(total(nil)).")
    }
}
