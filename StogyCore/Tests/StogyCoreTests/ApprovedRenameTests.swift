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

@Test func batchPreflightChecksTheReviewedRenameAndItsAuthorization() throws {
    try withTransferFixture { root, source, otherDirectory in
        let plan = try prepareRename(from: source, toName: "Aula-01.txt", within: root)
        try plan.revalidate(within: root)
        #expect(throws: MoveError.outsideAuthorizedDirectory) { try plan.revalidate(within: otherDirectory) }
        try Data("ocupado".utf8).write(to: plan.destination)
        #expect(throws: MoveError.destinationOccupied) { try plan.revalidate(within: root) }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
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

@Test func restoresTheOriginalNameOnlyAfterApprovalWithinTheAuthorizedDirectory() throws {
    try withTransferFixture { root, original, otherDirectory in
        let forward = try prepareRename(from: original, toName: "Relatório final.txt", within: root)
        let result = try renameFileRecordingReceipt(forward, approved: true)
        let data = try JSONEncoder().encode(#require(result.receipt))
        let receipt = try JSONDecoder().decode(MoveReceipt.self, from: data)
        let preview = try prepareUndoRename(receipt, within: root)
        #expect(preview.source.path == result.destination.path)
        #expect(preview.destination.path == original.path)

        #expect(throws: MoveError.approvalRequired) {
            try undoRename(preview, approved: false, within: root)
        }
        #expect(throws: MoveError.outsideAuthorizedDirectory) {
            try undoRename(preview, approved: true, within: otherDirectory)
        }
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(try Data(contentsOf: preview.source) == Data("original".utf8))

        let restored = try undoRename(preview, approved: true, within: root)
        #expect(restored.path == original.path)
        #expect(try Data(contentsOf: original) == Data("original".utf8))
        #expect(!FileManager.default.fileExists(atPath: preview.source.path))
    }
}

@Test func undoRenamePreservesAnOccupiedOriginalName() throws {
    try withTransferFixture { root, original, _ in
        let forward = try prepareRename(from: original, toName: "renamed.txt", within: root)
        let result = try renameFileRecordingReceipt(forward, approved: true)
        let receipt = try #require(result.receipt)
        let preview = try prepareUndoRename(receipt, within: root)
        let other = Data("another file".utf8)
        try other.write(to: original, options: .withoutOverwriting)

        #expect(throws: MoveError.destinationOccupied) { try prepareUndoRename(receipt, within: root) }
        #expect(throws: MoveError.destinationOccupied) { try undoRename(preview, approved: true, within: root) }
        #expect(try Data(contentsOf: original) == other)
        #expect(try Data(contentsOf: result.destination) == Data("original".utf8))
    }
}

@Test func undoRenameRejectsAReplacedFileBeforeAndAfterPreview() throws {
    try withTransferFixture { root, original, _ in
        let forward = try prepareRename(from: original, toName: "renamed.txt", within: root)
        let result = try renameFileRecordingReceipt(forward, approved: true)
        let receipt = try #require(result.receipt)
        let preview = try prepareUndoRename(receipt, within: root)
        let other = Data("replacement".utf8)
        try other.write(to: result.destination, options: .atomic)

        #expect(throws: MoveError.sourceChanged) { try prepareUndoRename(receipt, within: root) }
        #expect(throws: MoveError.sourceChanged) { try undoRename(preview, approved: true, within: root) }
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(try Data(contentsOf: result.destination) == other)
    }
}
