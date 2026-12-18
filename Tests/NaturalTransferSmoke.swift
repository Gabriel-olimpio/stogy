import Foundation
import StogyCore

@main
struct NaturalTransferSmoke {
    static func main() async throws {
        let valid = try NaturalTransferInterpreter.validatedTransfer(
            action: .move, filename: "receita.pdf", folderName: "bolos", in: "Guarde Receita.pdf na pasta Bolos."
        )
        precondition(valid.action == .move && valid.filename == "Receita.pdf" && valid.targetName == "Bolos")
        try rejects("receita.pdf", "Bolos", "Guarde Receitas.pdf na pasta Bolos.")
        try rejects("receita.pdf", "Bolos", "Guarde outra-receita.pdf na pasta Bolos.")
        try rejects("receita.pdf", "Bolos", "Guarde receita.pdf na pasta Arquivo.")
        try rejects("receita.pdf", "Bolos", "Guarde receita.pdf na pasta Bolos.Anteriores.")
        try rejects("../receita.pdf", "Bolos", "Guarde ../receita.pdf na pasta Bolos.")
        let request = "Preciso de uma cópia de Receita.pdf na pasta Bolos."
        let copy = try NaturalTransferInterpreter.validatedTransfer(
            action: .copy, filename: "receita.pdf", folderName: "bolos", in: request
        )
        precondition(copy.action == .copy && copy.filename == "Receita.pdf" && copy.targetName == "Bolos")
        for copyRequest in [request, "Duplique Receita.pdf na pasta Bolos."] {
            do {
                _ = try NaturalTransferInterpreter.validatedTransfer(
                    action: .move, filename: "receita.pdf", folderName: "bolos", in: copyRequest
                )
                preconditionFailure("Um pedido de cópia virou movimentação.")
            } catch NaturalTransferError.unsupportedRequest {
            }
        }
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(
                action: .copy, filename: "receita.pdf", folderName: "bolos", in: "Mova Receita.pdf para Bolos."
            )
            preconditionFailure("Um pedido explícito de movimentação virou cópia.")
        } catch NaturalTransferError.unsupportedRequest {
        }
        let moveCopy = try NaturalTransferInterpreter.validatedTransfer(
            action: .move, filename: "cópia.pdf", folderName: "bolos", in: "Mova Cópia.pdf para Bolos."
        )
        precondition(moveCopy.action == .move && moveCopy.filename == "Cópia.pdf")
        print("Nomes validados e troca de operação bloqueada.")

        if CommandLine.arguments.contains("--with-model") { try await measureModel() }
    }

    static func rejects(_ filename: String, _ folder: String, _ text: String) throws {
        do {
            _ = try NaturalTransferInterpreter.validatedTransfer(action: .move, filename: filename, folderName: folder, in: text)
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
        let rejected = [
            "Mova os quatro arquivos baixados recentemente para Bolos.",
            "Mova receita.pdf e bolo.txt para Bolos.",
            "De Documentos, mova recibo.pdf para Finanças.",
            "Renomeie agenda.ics para agenda nova.ics.",
            "Envie recibo.pdf para o Lixo.",
            "Mova recibo.pdf.",
            "Mova esse arquivo para Bolos.",
            "Mova receita.pdf para Bolos ou Viagem.",
            "Qual é o tamanho do arquivo receita.pdf?",
            "Copie receita.pdf e bolo.txt para Bolos.",
            "Faça uma cópia de notas.txt em Receitas ou Aulas.",
            "Copie esse arquivo para Bolos.",
            "Copie notas.txt da pasta Documentos para Aulas.",
            "Copie receita.pdf para Bolos e depois mova o original para Receitas.",
        ]
        let examples = try moves.map { text, file, folder in
            (text, try FileCommand(action: .move, filename: file, targetName: folder) as FileCommand?)
        } + copies.map { text, file, folder in
            (text, try FileCommand(action: .copy, filename: file, targetName: folder) as FileCommand?)
        } + rejected.map { ($0, nil) }

        let clock = ContinuousClock()
        var times: [Double] = []
        var correct = 0
        var correctCopies = 0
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
                if expected == nil { correctRejections += 1 }
            } else {
                print("Caso \(index + 1) divergente: \(text) → \(String(describing: actual))")
            }
        }
        let sorted = times.sorted()
        let middle = sorted.count / 2
        let median = (sorted[middle - 1] + sorted[middle]) / 2
        print("Modelo local: \(correct)/\(examples.count) casos, mediana \(String(format: "%.2f", median)) s.")
        print("Cópias: \(correctCopies)/\(copies.count). Rejeições: \(correctRejections)/\(rejected.count).")
    }
}
