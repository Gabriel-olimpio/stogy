import Testing
import StogyCore

@Suite struct FullNameMatchingTests {
    @Test(arguments: ["Físico Quimica", "Fisico Quimica", "FÍSICO QUÍMICA", "Fi\u{301}sico Qui\u{301}mica"])
    func findsTheOriginalName(_ reference: String) {
        let candidates = ["Físico Química", "Físico Química II"]
        #expect(matchingFullName(reference, in: candidates, by: \.self) == ["Físico Química"])
    }

    @Test func exactNameWinsOverVariants() {
        let candidates = ["P2.jpeg", "p2.jpeg", "p2.JPEG"]
        #expect(matchingFullName("p2.jpeg", in: candidates, by: \.self) == ["p2.jpeg"])
    }

    @Test func keepsEveryCandidateAtTheBestTier() {
        let variants = ["Relatorio.pdf", "Relatório.pdf"]
        #expect(matchingFullName("RELATORIO.PDF", in: variants, by: \.self) == variants)

        let homonyms = ["Receitas", "Receitas", "RECEITAS"]
        #expect(matchingFullName("Receitas", in: homonyms, by: \.self) == ["Receitas", "Receitas"])
    }

    @Test func keepsUnicodeEquivalentLiteralNamesAheadOfAccentlessVariants() {
        let candidates = ["Relatorio.pdf", "Relatório.pdf"]
        #expect(matchingFullName("Relato\u{301}rio.pdf", in: candidates, by: \.self) == ["Relatório.pdf"])
    }

    @Test(arguments: ["p2", "p2.pdf", "p25.jpeg", "2.jpeg", "p-2.jpeg"])
    func requiresTheEntireNameAndExtension(_ reference: String) {
        #expect(matchingFullName(reference, in: ["p2.jpeg"], by: \.self).isEmpty)
    }

    @Test(arguments: [
        ("p2", ["p2.jpeg", "p2", "p2_25.jpeg"], "p2"),
        ("P2", ["p2.jpeg", "p25.jpeg"], "p2.jpeg"),
        ("relatorio", ["Relatório.PDF"], "Relatório.PDF"),
        ("aula.v2", ["aula.v2.pdf"], "aula.v2.pdf"),
        ("backup.tar", ["backup.tar.gz"], "backup.tar.gz"),
        ("P2.JPEG", ["p2.jpeg", "P2.JPEG.pdf"], "p2.jpeg")
    ])
    func prefersCompleteNameThenStem(_ reference: String, files: [String], expected: String) {
        guard case .unique(let file) = matchSourceFile(reference, in: files, by: \.self) else {
            Issue.record("Expected a unique match for \(reference)")
            return
        }
        #expect(file == expected)
    }

    @Test(arguments: [
        ("p2", ["p2.jpeg", "p2.pdf", "p25.jpeg"], ["p2.jpeg", "p2.pdf"]),
        ("p2", ["p2_25.jpeg", "p2_2027.jpeg"], ["p2_25.jpeg", "p2_2027.jpeg"]),
        ("P2.JPEG", ["p2_25.jpeg", "p2_2027.jpeg", "p2_25.pdf"], ["p2_25.jpeg", "p2_2027.jpeg"]),
        ("p2", ["p25.jpeg"], ["p25.jpeg"]),
        ("TORIO", ["Relatório de março.txt"], ["Relatório de março.txt"]),
        ("backup", ["backup.tar.gz"], ["backup.tar.gz"]),
        ("RELATORIO", ["Relatório.pdf", "Relatorio.jpg"], ["Relatório.pdf", "Relatorio.jpg"])
    ])
    func requiresChoiceForTiesAndPartialMatches(_ reference: String, files: [String], expected: [String]) {
        guard case .choices(let choices) = matchSourceFile(reference, in: files, by: \.self) else {
            Issue.record("Expected explicit selection for \(reference)")
            return
        }
        #expect(choices == expected)
    }

    @Test(arguments: ["", "prova", "p2.pdf"])
    func refusesUnmatchedReferences(_ reference: String) {
        guard case .missing = matchSourceFile(reference, in: ["p2_25.jpeg"], by: \.self) else {
            Issue.record("Unexpected match for \(reference)")
            return
        }
    }
}
