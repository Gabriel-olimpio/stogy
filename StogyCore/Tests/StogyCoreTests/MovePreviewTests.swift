import Foundation
import Testing
@testable import StogyCore

@Suite struct MovePreviewTests {
    @Test func previewsBetweenIndependentAuthorizedDirectoriesWithoutMovingTheFile() throws {
        try withTransferFixture { _, source, destination in
            let sourceRoot = source.deletingLastPathComponent()
            let plan = try prepareMove(from: source, into: destination, withinSource: sourceRoot,
                                       withinDestination: destination)
            let expected = destination.appendingPathComponent(source.lastPathComponent)
            let original = try Data(contentsOf: source)
            #expect(plan.source == source)
            #expect(plan.destination.path == expected.path)
            #expect(original == Data("original".utf8))
            #expect(!FileManager.default.fileExists(atPath: expected.path))
        }
    }

    @Test func refusesAnUnapprovedDestinationAndPreservesAnOccupiedOne() throws {
        try withTransferFixture { _, source, destination in
            let sourceRoot = source.deletingLastPathComponent()
            #expect(throws: MoveError.outsideAuthorizedDirectory) {
                try prepareMove(from: source, into: destination, withinSource: sourceRoot,
                                withinDestination: sourceRoot)
            }
            let existing = destination.appendingPathComponent(source.lastPathComponent)
            try Data("existing".utf8).write(to: existing)
            #expect(throws: MoveError.destinationOccupied) {
                try prepareMove(from: source, into: destination, withinSource: sourceRoot,
                                withinDestination: destination)
            }
            let preserved = try Data(contentsOf: existing)
            #expect(preserved == Data("existing".utf8))
        }
    }

    @Test func executesTheReviewedPlanOnlyWithApprovalAndTheSameDestinationScope() throws {
        try withTransferFixture { root, source, destination in
            let plan = try prepareMove(from: source, into: destination, withinSource: source.deletingLastPathComponent(),
                                       withinDestination: destination)

            #expect(throws: MoveError.approvalRequired) {
                try moveFile(plan, approved: false, withinDestination: destination)
            }
            #expect(throws: MoveError.destinationChanged) {
                try moveFile(plan, approved: true, withinDestination: root)
            }
            let original = try Data(contentsOf: source)
            #expect(original == Data("original".utf8))
            #expect(!FileManager.default.fileExists(atPath: plan.destination.path))

            let result = try moveFile(plan, approved: true, withinDestination: destination)
            let moved = try Data(contentsOf: result)
            #expect(result == plan.destination)
            #expect(moved == original)
            #expect(!FileManager.default.fileExists(atPath: source.path))
        }
    }

    @Test func rejectsADestinationOccupiedAfterPreviewAcrossSeparateScopes() throws {
        try withTransferFixture { _, source, destination in
            let plan = try prepareMove(from: source, into: destination, withinSource: source.deletingLastPathComponent(),
                                       withinDestination: destination)
            try Data("existing".utf8).write(to: plan.destination)

            #expect(throws: MoveError.destinationOccupied) {
                try moveFile(plan, approved: true, withinDestination: destination)
            }
            let incoming = try Data(contentsOf: source)
            let existing = try Data(contentsOf: plan.destination)
            #expect(incoming == Data("original".utf8))
            #expect(existing == Data("existing".utf8))
        }
    }

    @Test func detectsADestinationRootReplacedAfterThePreview() throws {
        try withTransferFixture { root, source, destinationRoot in
            let files = FileManager.default
            let child = destinationRoot.appendingPathComponent("Receitas", isDirectory: true)
            try files.createDirectory(at: child, withIntermediateDirectories: false)
            let plan = try prepareMove(from: source, into: child, withinSource: source.deletingLastPathComponent(),
                                       withinDestination: destinationRoot)

            let renamed = root.appendingPathComponent("Antiga", isDirectory: true)
            try files.moveItem(at: destinationRoot, to: renamed)
            try files.createDirectory(at: destinationRoot, withIntermediateDirectories: false)
            // Keep the destination folder's identity and replace only the root above it.
            try files.moveItem(at: renamed.appendingPathComponent(child.lastPathComponent), to: child)

            #expect(throws: MoveError.destinationChanged) { try moveFile(plan, approved: true) }
            let original = try Data(contentsOf: source)
            #expect(original == Data("original".utf8))
            #expect(!files.fileExists(atPath: plan.destination.path))
        }
    }
}
