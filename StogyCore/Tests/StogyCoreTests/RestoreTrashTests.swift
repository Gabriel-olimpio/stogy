import Foundation
import Testing
@testable import StogyCore

@Suite struct RestoreTrashTests {
    @Test func restoresOnlyTheReviewedItemAfterApproval() throws {
        try withTransferFixture { root, original, trash in
            let stored = trash.appending(path: "sample-2.txt")
            let result = try discard(original, within: root, to: stored)
            let data = try JSONEncoder().encode(#require(result.receipt))
            let receipt = try JSONDecoder().decode(TrashReceipt.self, from: data)
            let preview = try prepareRestoreTrash(receipt, withinTrash: trash, withinOriginal: root)
            #expect(preview.source.path == stored.path && preview.destination.path == original.path)

            #expect(throws: MoveError.approvalRequired) {
                try restoreTrashedFile(preview, approved: false, withinTrash: trash, withinOriginal: root)
            }
            #expect(throws: MoveError.outsideAuthorizedDirectory) {
                try restoreTrashedFile(preview, approved: true, withinTrash: root, withinOriginal: root)
            }
            #expect(!FileManager.default.fileExists(atPath: original.path))
            #expect(try Data(contentsOf: stored) == Data("original".utf8))

            let restored = try restoreTrashedFile(preview, approved: true, withinTrash: trash, withinOriginal: root)
            #expect(restored.path == original.path)
            #expect(try Data(contentsOf: original) == Data("original".utf8))
            #expect(!FileManager.default.fileExists(atPath: stored.path))
        }
    }

    @Test func refusesAnOccupiedOriginalPathBeforeAndAfterPreview() throws {
        try withTransferFixture { root, original, trash in
            let stored = trash.appending(path: "sample.txt")
            let receipt = try #require(discard(original, within: root, to: stored).receipt)
            let preview = try prepareRestoreTrash(receipt, withinTrash: trash, withinOriginal: root)
            let incumbent = Data("another file".utf8)
            try incumbent.write(to: original, options: .withoutOverwriting)

            #expect(throws: MoveError.destinationOccupied) {
                try prepareRestoreTrash(receipt, withinTrash: trash, withinOriginal: root)
            }
            #expect(throws: MoveError.destinationOccupied) {
                try restoreTrashedFile(preview, approved: true, withinTrash: trash, withinOriginal: root)
            }
            #expect(try Data(contentsOf: original) == incumbent)
            #expect(try Data(contentsOf: stored) == Data("original".utf8))
        }
    }

    @Test func refusesAReplacedOrMissingTrashItem() throws {
        try withTransferFixture { root, original, trash in
            let files = FileManager.default
            let stored = trash.appending(path: "sample.txt")
            let receipt = try #require(discard(original, within: root, to: stored).receipt)
            let preview = try prepareRestoreTrash(receipt, withinTrash: trash, withinOriginal: root)
            let stranger = Data("replacement".utf8)
            try stranger.write(to: stored, options: .atomic)

            #expect(throws: MoveError.sourceChanged) {
                try prepareRestoreTrash(receipt, withinTrash: trash, withinOriginal: root)
            }
            #expect(throws: MoveError.sourceChanged) {
                try restoreTrashedFile(preview, approved: true, withinTrash: trash, withinOriginal: root)
            }
            #expect(try Data(contentsOf: stored) == stranger)
            try files.removeItem(at: stored)
            #expect(throws: MoveError.invalidSource) {
                try prepareRestoreTrash(receipt, withinTrash: trash, withinOriginal: root)
            }
            #expect(!files.fileExists(atPath: original.path))
        }
    }

    @Test func refusesARecreatedOriginalDirectory() throws {
        try withTransferFixture { root, original, trash in
            let files = FileManager.default
            let stored = trash.appending(path: "sample.txt")
            let receipt = try #require(discard(original, within: root, to: stored).receipt)
            let preview = try prepareRestoreTrash(receipt, withinTrash: trash, withinOriginal: root)
            let parent = original.deletingLastPathComponent()
            try files.moveItem(at: parent, to: root.appending(path: "previous"))
            try files.createDirectory(at: parent, withIntermediateDirectories: false)

            #expect(throws: MoveError.destinationChanged) {
                try prepareRestoreTrash(receipt, withinTrash: trash, withinOriginal: root)
            }
            #expect(throws: MoveError.destinationChanged) {
                try restoreTrashedFile(preview, approved: true, withinTrash: trash, withinOriginal: root)
            }
            #expect(try Data(contentsOf: stored) == Data("original".utf8))
        }
    }

    @Test func omitsReceiptWhenTrashDoesNotReportALocation() throws {
        try withTransferFixture { root, original, trash in
            let stored = trash.appending(path: "sample.txt")
            let plan = try prepareTrash(from: original, within: root)
            let result = try trashFileRecordingReceipt(plan, approved: true) { staged in
                try FileManager.default.moveItem(at: staged, to: stored)
                return nil
            }
            #expect(result.receipt == nil && result.destination == nil)
            #expect(try Data(contentsOf: stored) == Data("original".utf8))
        }
    }

    private func discard(_ original: URL, within root: URL, to stored: URL) throws -> TrashResult {
        let plan = try prepareTrash(from: original, within: root)
        return try trashFileRecordingReceipt(plan, approved: true) { staged in
            try FileManager.default.moveItem(at: staged, to: stored)
            return stored
        }
    }
}
