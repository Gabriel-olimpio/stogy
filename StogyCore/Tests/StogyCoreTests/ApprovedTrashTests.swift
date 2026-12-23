import Foundation
import Testing
@testable import StogyCore

@Suite struct ApprovedTrashTests {
    @Test func batchPreflightChecksRootAndSnapshotWithoutStaging() throws {
        try withTransferFixture { root, source, simulatedTrash in
            let plan = try prepareTrash(from: source, within: root)
            try plan.revalidate(within: root)
            #expect(throws: MoveError.outsideAuthorizedDirectory) {
                try plan.revalidate(within: simulatedTrash)
            }
            let bytes = Data("alterado".utf8)
            try bytes.write(to: source, options: .atomic)
            #expect(throws: MoveError.sourceChanged) { try plan.revalidate(within: root) }
            #expect(try Data(contentsOf: source) == bytes)
            #expect(try FileManager.default.contentsOfDirectory(atPath: simulatedTrash.path).isEmpty)
            #expect(try FileManager.default.contentsOfDirectory(atPath: source.deletingLastPathComponent().path) == [source.lastPathComponent])
        }
    }

    @Test func sendsOnlyAnApprovedFile() throws {
        try withTransferFixture { root, source, simulatedTrash in
            let files = FileManager.default
            let parent = source.deletingLastPathComponent()
            let plan = try prepareTrash(from: source, within: root)
            let target = simulatedTrash.appendingPathComponent(source.lastPathComponent)
            #expect(plan.source == source)
            #expect(try files.contentsOfDirectory(atPath: parent.path) == ["sample.txt"])

            #expect(throws: MoveError.approvalRequired) {
                try trashFile(plan, approved: false) { _ in
                    Issue.record("The trash adapter ran without approval.")
                    return nil
                }
            }
            #expect(try Data(contentsOf: source) == Data("original".utf8))
            #expect(try files.contentsOfDirectory(atPath: simulatedTrash.path).isEmpty)

            let result = try trashFile(plan, approved: true) { staged in
                #expect(staged.lastPathComponent == source.lastPathComponent)
                #expect(!files.fileExists(atPath: source.path))
                try files.moveItem(at: staged, to: target)
                return target
            }
            #expect(result == target)
            #expect(try Data(contentsOf: target) == Data("original".utf8))
            #expect(try files.contentsOfDirectory(atPath: parent.path).isEmpty)
        }
    }

    @Test func rejectsAReplacementAfterPreview() throws {
        try withTransferFixture { root, source, _ in
            let plan = try prepareTrash(from: source, within: root)
            let replacement = Data("replacement".utf8)
            try replacement.write(to: source, options: .atomic)

            #expect(throws: MoveError.sourceChanged) {
                try trashFile(plan, approved: true) { _ in
                    Issue.record("The trash adapter received a substituted file.")
                    return nil
                }
            }
            #expect(try Data(contentsOf: source) == replacement)
        }
    }

    @Test func rejectsAFolderOrAFileOutsideTheAuthorizedDirectory() throws {
        try withTransferFixture { root, source, otherDirectory in
            #expect(throws: MoveError.outsideAuthorizedDirectory) {
                try prepareTrash(from: source, within: otherDirectory)
            }
            #expect(throws: MoveError.invalidSource) {
                try prepareTrash(from: source.deletingLastPathComponent(), within: root)
            }
            let original = try Data(contentsOf: source)
            #expect(original == Data("original".utf8))
        }
    }

    @Test func rejectsAnIntermediateSymlinkAfterPreview() throws {
        try withTransferFixture { root, source, _ in
            let files = FileManager.default
            let plan = try prepareTrash(from: source, within: root)
            let parent = source.deletingLastPathComponent()
            let relocated = root.appendingPathComponent("Relocated", isDirectory: true)
            try files.moveItem(at: parent, to: relocated)
            try files.createSymbolicLink(at: parent, withDestinationURL: relocated)

            #expect(throws: MoveError.invalidSource) {
                try trashFile(plan, approved: true) { _ in
                    Issue.record("The trash adapter ran after a symlink was introduced.")
                    return nil
                }
            }
            let original = relocated.appendingPathComponent(source.lastPathComponent)
            #expect(try Data(contentsOf: original) == Data("original".utf8))
        }
    }

    @Test func restoresTheFileIfTheTrashOperationFails() throws {
        try withTransferFixture { root, source, _ in
            let plan = try prepareTrash(from: source, within: root)

            #expect(throws: POSIXError(.EIO)) {
                try trashFile(plan, approved: true) { staged in
                    #expect(try Data(contentsOf: staged) == Data("original".utf8))
                    throw POSIXError(.EIO)
                }
            }
            #expect(try Data(contentsOf: source) == Data("original".utf8))
            let parent = source.deletingLastPathComponent()
            let remaining = try FileManager.default.contentsOfDirectory(atPath: parent.path)
            #expect(remaining == ["sample.txt"])
        }
    }

    @Test func preservesBothFilesWhenTheOriginalNameIsTaken() throws {
        try withTransferFixture { root, source, _ in
            let plan = try prepareTrash(from: source, within: root)
            let replacement = Data("new arrival".utf8)
            var stagedPath: String?

            do {
                _ = try trashFile(plan, approved: true) { staged in
                    stagedPath = staged.path
                    try replacement.write(to: source)
                    throw POSIXError(.EIO)
                }
                Issue.record("Expected recovery to report the preserved file.")
            } catch TrashError.recoveryRequired(let stored) {
                #expect(stored.path == stagedPath)
                #expect(try Data(contentsOf: stored) == Data("original".utf8))
            }
            #expect(try Data(contentsOf: source) == replacement)
        }
    }

    @Test func reportsUnverifiedLocationWhenTheAdapterFailsAfterMoving() throws {
        try withTransferFixture { root, source, simulatedTrash in
            let plan = try prepareTrash(from: source, within: root)
            let target = simulatedTrash.appendingPathComponent(source.lastPathComponent)
            var stagedPath: String?

            do {
                _ = try trashFile(plan, approved: true) { staged in
                    stagedPath = staged.path
                    try FileManager.default.moveItem(at: staged, to: target)
                    throw POSIXError(.EIO)
                }
                Issue.record("Expected recovery to report an unverified location.")
            } catch TrashError.locationUnverified(let lastKnown) {
                #expect(lastKnown.path == stagedPath)
            }
            #expect(try Data(contentsOf: target) == Data("original".utf8))
            #expect(!FileManager.default.fileExists(atPath: source.path))
        }
    }
}
