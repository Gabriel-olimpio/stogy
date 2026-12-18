import Foundation
import Testing
@testable import StogyCore

@Test func renamesInPlaceOnlyAfterApproval() throws {
    try withTransferFixture { root, source, otherDirectory in
        let files = FileManager.default
        let parent = source.deletingLastPathComponent()
        let newName = "Relatório 100%.txt"
        let plan = try prepareRename(from: source, toName: newName, within: root)
        #expect(plan.source == source)
        #expect(plan.destination == parent.appendingPathComponent(newName))
        #expect(try files.contentsOfDirectory(atPath: parent.path) == ["sample.txt"])

        #expect(throws: MoveError.approvalRequired) {
            try renameFile(plan, approved: false)
        }
        #expect(try files.contentsOfDirectory(atPath: parent.path) == ["sample.txt"])
        #expect(try Data(contentsOf: source) == Data("original".utf8))

        let renamed = try renameFile(plan, approved: true)
        #expect(renamed == plan.destination)
        #expect(!files.fileExists(atPath: source.path))
        #expect(try Data(contentsOf: renamed) == Data("original".utf8))
        #expect(try files.contentsOfDirectory(atPath: parent.path) == [newName])
        #expect(try files.contentsOfDirectory(atPath: otherDirectory.path).isEmpty)
    }
}

@Test func renameRequiresASingleFilename() throws {
    try withTransferFixture { root, source, _ in
        for name in ["", ".", "..", "../sample.txt", "/absolute.txt", "dir/new.txt", "dir/\u{0301}new.txt", "a\0b"] {
            #expect(throws: MoveError.invalidDestinationName) {
                try prepareRename(from: source, toName: name, within: root)
            }
        }
        let directory = source.deletingLastPathComponent()
        let entries = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(entries == ["sample.txt"])
    }
}

@Test func renameRejectsAnOccupiedNameAtPreview() throws {
    try withTransferFixture { root, source, _ in
        let occupied = source.deletingLastPathComponent().appendingPathComponent("occupied.txt")
        let existingBytes = Data("keep me".utf8)
        try existingBytes.write(to: occupied)

        for name in [occupied.lastPathComponent, source.lastPathComponent] {
            #expect(throws: MoveError.destinationOccupied) {
                try prepareRename(from: source, toName: name, within: root)
            }
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try Data(contentsOf: occupied) == existingBytes)
    }
}

@Test func renamePreservesANameOccupiedAfterPreview() throws {
    try withTransferFixture { root, source, _ in
        let plan = try prepareRename(from: source, toName: "occupied.txt", within: root)
        let existingBytes = Data("arrived after preview".utf8)
        try existingBytes.write(to: plan.destination)

        #expect(throws: MoveError.destinationOccupied) {
            try renameFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try Data(contentsOf: plan.destination) == existingBytes)
    }
}

@Test func renamePreservesADanglingLinkAtTheApprovedName() throws {
    try withTransferFixture { root, source, _ in
        let files = FileManager.default
        let plan = try prepareRename(from: source, toName: "link.txt", within: root)
        let missing = source.deletingLastPathComponent().appendingPathComponent("missing.txt")
        try files.createSymbolicLink(at: plan.destination, withDestinationURL: missing)

        #expect(throws: MoveError.destinationOccupied) {
            try renameFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try files.destinationOfSymbolicLink(atPath: plan.destination.path) == missing.path)
    }
}

@Test func renameRejectsAReplacementSourceAfterPreview() throws {
    try withTransferFixture { root, source, _ in
        let plan = try prepareRename(from: source, toName: "renamed.txt", within: root)
        let replacement = Data("replacement".utf8)
        try replacement.write(to: source, options: .atomic)

        #expect(throws: MoveError.sourceChanged) {
            try renameFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == replacement)
        #expect(!FileManager.default.fileExists(atPath: plan.destination.path))
    }
}
