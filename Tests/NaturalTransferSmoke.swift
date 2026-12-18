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
        print("Nomes validados e troca de operação bloqueada.")

        if CommandLine.arguments.contains("--with-model") { try await measureModel() }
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
            "Mova os quatro arquivos baixados recentemente para Bolos.",
            "Mova receita.pdf e bolo.txt para Bolos.",
            "De Documentos, mova recibo.pdf para Finanças.",
            "Mova recibo.pdf.",
            "Mova esse arquivo para Bolos.",
            "Mova receita.pdf para Bolos ou Viagem.",
            "Qual é o tamanho do arquivo receita.pdf?",
            "Copie receita.pdf e bolo.txt para Bolos.",
            "Faça uma cópia de notas.txt em Receitas ou Aulas.",
            "Copie esse arquivo para Bolos.",
            "Copie notas.txt da pasta Documentos para Aulas.",
            "Copie receita.pdf para Bolos e depois mova o original para Receitas.",
            "Renomeie receita.pdf.",
            "Renomeie notas.txt e agenda.ics para material.txt.",
            "Renomeie receita.pdf para bolo.pdf ou torta.pdf.",
            "Renomeie receita.pdf para bolo.pdf e depois mova bolo.pdf para Receitas.",
            "Renomeie notas.txt da pasta Documentos para arquivo.txt.",
            "Apague recibo.pdf permanentemente.",
            "Esvazie a Lixeira.",
            "Jogue todos os PDFs baixados hoje no Lixo.",
            "Envie receita.pdf ou bolo.txt ao Lixo.",
            "Jogue notas.txt da pasta Documentos no Lixo.",
            "Não exclua recibo.pdf.",
            "Apague a pasta Receitas.",
            "Copie receita.pdf para Bolos e jogue receita.pdf no Lixo.",
        ]
        let examples = try moves.map { text, file, folder in
            (text, try FileCommand(action: .move, filename: file, targetName: folder) as FileCommand?)
        } + copies.map { text, file, folder in
            (text, try FileCommand(action: .copy, filename: file, targetName: folder) as FileCommand?)
        } + renames.map { text, file, target in
            (text, try FileCommand(action: .rename, filename: file, targetName: target) as FileCommand?)
        } + trashRequests.map { text, file in
            (text, try FileCommand(action: .trash, filename: file, targetName: "Lixo") as FileCommand?)
        } + rejected.map { ($0, nil) }

        let clock = ContinuousClock()
        var times: [Double] = []
        var correct = 0
        var correctCopies = 0
        var correctRenames = 0
        var correctTrash = 0
        var correctRejections = 0
        for (index, example) in examples.enumerated() {
            let (text, expected) = example
            let started = clock.now
            let actual: FileCommand?
            do {
                actual = try await NaturalTransferInterpreter.interpret(text)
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
                if expected?.action == .copy { correctCopies += 1 }
                if expected?.action == .rename { correctRenames += 1 }
                if expected?.action == .trash { correctTrash += 1 }
                if expected == nil { correctRejections += 1 }
            } else {
                print("Caso \(index + 1) divergente: \(text) → \(String(describing: actual))")
            }
        }
        let sorted = times.sorted()
        let middle = sorted.count / 2
        let median = (sorted[middle - 1] + sorted[middle]) / 2
        print("Modelo local: \(correct)/\(examples.count) casos, mediana \(String(format: "%.2f", median)) s.")
        print("Cópias: \(correctCopies)/\(copies.count). Renomeações: \(correctRenames)/\(renames.count).")
        print("Lixo: \(correctTrash)/\(trashRequests.count). Rejeições: \(correctRejections)/\(rejected.count).")
    }
}
