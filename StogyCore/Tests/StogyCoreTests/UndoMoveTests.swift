import Foundation
import Testing
@testable import StogyCore

@Test func undoReversesOnlyTheApprovedMove() throws {
    try withTransferFixture { _, source, directory in
        let origin = source.deletingLastPathComponent()
        let forward = try prepareMove(from: source, into: directory, withinSource: origin, withinDestination: directory)
        let completed = try moveFileRecordingReceipt(forward, approved: true, withinDestination: directory)
        let data = try JSONEncoder().encode(try #require(completed.receipt))
        let receipt = try JSONDecoder().decode(MoveReceipt.self, from: data)
        let preview = try prepareUndoMove(receipt, withinSource: directory, withinDestination: origin)
        #expect(preview.source == completed.destination)
        #expect(preview.destination == source)
        #expect(throws: MoveError.approvalRequired) {
            try undoMove(preview, approved: false, withinSource: directory, withinDestination: origin)
        }
        #expect(throws: MoveError.outsideAuthorizedDirectory) {
            try undoMove(preview, approved: true, withinSource: origin, withinDestination: origin)
        }
        #expect(!FileManager.default.fileExists(atPath: source.path))
        let result = try undoMove(preview, approved: true, withinSource: directory, withinDestination: origin)
        #expect(result == source)
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(!FileManager.default.fileExists(atPath: completed.destination.path))
    }
}

@Test func undoRejectsAnOccupiedOriginalNameEvenAfterPreview() throws {
    try withTransferFixture { _, source, directory in
        let origin = source.deletingLastPathComponent()
        let forward = try prepareMove(from: source, into: directory, withinSource: origin, withinDestination: directory)
        let completed = try moveFileRecordingReceipt(forward, approved: true, withinDestination: directory)
        let receipt = try #require(completed.receipt)
        let preview = try prepareUndoMove(receipt, withinSource: directory, withinDestination: origin)
        let collision = Data("existing".utf8)
        try collision.write(to: source, options: .withoutOverwriting)

        #expect(throws: MoveError.destinationOccupied) {
            try undoMove(preview, approved: true, withinSource: directory, withinDestination: origin)
        }
        #expect(throws: MoveError.destinationOccupied) {
            try prepareUndoMove(receipt, withinSource: directory, withinDestination: origin)
        }
        #expect(try Data(contentsOf: source) == collision)
        #expect(try Data(contentsOf: completed.destination) == Data("original".utf8))
    }
}

@Test func undoRejectsFileChangedBeforeOrAfterPreview() throws {
    try withTransferFixture { _, source, directory in
        let origin = source.deletingLastPathComponent()
        let forward = try prepareMove(from: source, into: directory, withinSource: origin, withinDestination: directory)
        let completed = try moveFileRecordingReceipt(forward, approved: true, withinDestination: directory)
        let receipt = try #require(completed.receipt)
        let preview = try prepareUndoMove(receipt, withinSource: directory, withinDestination: origin)
        let replacement = Data("replacement".utf8)
        try replacement.write(to: completed.destination, options: .atomic)

        #expect(throws: MoveError.sourceChanged) {
            try undoMove(preview, approved: true, withinSource: directory, withinDestination: origin)
        }
        #expect(throws: MoveError.sourceChanged) {
            try prepareUndoMove(receipt, withinSource: directory, withinDestination: origin)
        }
        #expect(!FileManager.default.fileExists(atPath: source.path))
        #expect(try Data(contentsOf: completed.destination) == replacement)
    }
}

@Test func undoRejectsOriginalDirectoryRecreatedAtSamePath() throws {
    try withTransferFixture { root, source, directory in
        let origin = source.deletingLastPathComponent()
        let forward = try prepareMove(from: source, into: directory, withinSource: origin, withinDestination: directory)
        let completed = try moveFileRecordingReceipt(forward, approved: true, withinDestination: directory)
        let receipt = try #require(completed.receipt)
        try FileManager.default.moveItem(at: origin, to: root.appendingPathComponent("old-origin"))
        try FileManager.default.createDirectory(at: origin, withIntermediateDirectories: false)

        #expect(throws: MoveError.destinationChanged) {
            try prepareUndoMove(receipt, withinSource: directory, withinDestination: origin)
        }
        #expect(!FileManager.default.fileExists(atPath: source.path))
        #expect(FileManager.default.fileExists(atPath: completed.destination.path))
    }
}
