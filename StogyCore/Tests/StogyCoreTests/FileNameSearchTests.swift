import Foundation
import Testing
@testable import StogyCore

@Test func searchesOnlyVisibleRegularFilesUnderTheAuthorizedRoot() throws {
    try withTransferFixture { _, source, outside in
        let files = FileManager.default
        let root = source.deletingLastPathComponent()
        let nested = root.appendingPathComponent("Subpasta", isDirectory: true)
        let package = root.appendingPathComponent("Example.app/Contents", isDirectory: true)
        try files.createDirectory(at: nested, withIntermediateDirectories: false)
        try files.createDirectory(at: package, withIntermediateDirectories: true)
        let expected = [root.appendingPathComponent("Relatório final.pdf"), nested.appendingPathComponent("relatorio.txt")]
        let external = outside.appendingPathComponent("Relatório privado.pdf")
        for url in expected + [external, package.appendingPathComponent("relatorio.txt"), root.appendingPathComponent(".relatorio")] {
            try Data().write(to: url)
        }
        try files.createSymbolicLink(at: root.appendingPathComponent("Atalho"), withDestinationURL: outside)
        try files.createSymbolicLink(at: root.appendingPathComponent("relatorio-link.txt"), withDestinationURL: external)
        let namedDirectory = root.appendingPathComponent("Relatórios", isDirectory: true)
        try files.createDirectory(at: namedDirectory, withIntermediateDirectories: false)
        try Data().write(to: namedDirectory.appendingPathComponent("Notas.txt"))

        let found = try searchFiles(named: "  RELATORIO  ", in: root)
        #expect(Set(found.matches.map { $0.url.path }) == Set(expected.map(\.path)))
        #expect(!found.skippedEntries)
        #expect(try searchFiles(named: "\n ", in: root).matches.isEmpty)
    }
}

@Test func rechecksTheBookmarkRootAndTheSelectedFileBeforeRevealing() throws {
    try withTransferFixture { _, source, outside in
        let root = source.deletingLastPathComponent()
        let match = try #require(searchFiles(named: "sample", in: root).matches.first)
        #expect(try match.verifiedURL(within: root).path == source.path)
        #expect(throws: MoveError.outsideAuthorizedDirectory) {
            try match.verifiedURL(within: outside)
        }

        try Data("replacement".utf8).write(to: source, options: .atomic)
        #expect(throws: MoveError.sourceChanged) {
            try match.verifiedURL(within: root)
        }
        try FileManager.default.removeItem(at: source)
        try FileManager.default.createSymbolicLink(at: source, withDestinationURL: outside)
        #expect(throws: MoveError.invalidSource) {
            try match.verifiedURL(within: root)
        }
    }
}
