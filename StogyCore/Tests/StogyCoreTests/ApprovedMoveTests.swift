import Darwin
import Foundation
import Testing
@testable import StogyCore

@Test func movesOnlyAfterApproval() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareMove(from: source, into: directory, within: root)
        let target = directory.appendingPathComponent("sample.txt")
        #expect(plan.source == source)
        #expect(plan.destination == target)
        #expect(!FileManager.default.fileExists(atPath: target.path))

        #expect(throws: MoveError.approvalRequired) {
            try moveFile(plan, approved: false)
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(!FileManager.default.fileExists(atPath: target.path))

        let moved = try moveFile(plan, approved: true)
        #expect(moved == target)
        #expect(!FileManager.default.fileExists(atPath: source.path))
        #expect(try Data(contentsOf: target) == Data("original".utf8))
        #expect(throws: MoveError.invalidSource) {
            try moveFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: target) == Data("original".utf8))
    }
}

@Test func rejectsSourceReplacedAfterPreview() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareMove(from: source, into: directory, within: root)
        let original = root.appendingPathComponent("saved.txt")
        try FileManager.default.moveItem(at: source, to: original)
        try Data("replacement".utf8).write(to: source)

        #expect(throws: MoveError.sourceChanged) {
            try moveFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("replacement".utf8))
        #expect(try Data(contentsOf: original) == Data("original".utf8))
        #expect(!FileManager.default.fileExists(atPath: plan.destination.path))
    }
}

@Test func rejectsSourceEditedAfterPreview() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareMove(from: source, into: directory, within: root)
        let editor = try FileHandle(forWritingTo: source)
        defer { try? editor.close() }
        try editor.write(contentsOf: Data("changed!".utf8))

        #expect(throws: MoveError.sourceChanged) {
            try moveFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("changed!".utf8))
        #expect(!FileManager.default.fileExists(atPath: plan.destination.path))
    }
}

@Test func rejectsDestinationRecreatedAtSamePath() throws {
    try withTransferFixture { root, source, directory in
        let manager = FileManager.default
        let plan = try prepareMove(from: source, into: directory, within: root)
        let originalDirectory = root.appendingPathComponent("OldDestination")
        try manager.moveItem(at: directory, to: originalDirectory)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)

        #expect(throws: MoveError.destinationChanged) {
            try moveFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try manager.contentsOfDirectory(atPath: directory.path).isEmpty)
        #expect(try manager.contentsOfDirectory(atPath: originalDirectory.path).isEmpty)
    }
}

@Test func rejectsCollisionCreatedAfterPreview() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareMove(from: source, into: directory, within: root)
        let existing = Data("existing destination".utf8)
        try existing.write(to: plan.destination)

        #expect(throws: MoveError.destinationOccupied) {
            try moveFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try Data(contentsOf: plan.destination) == existing)
    }
}

@Test func rejectsPathsOutsideTheAuthorizedRoot() throws {
    try withTransferFixture { root, source, directory in
        let sourceParent = source.deletingLastPathComponent()
        #expect(throws: MoveError.outsideAuthorizedDirectory) {
            try prepareMove(from: source, into: directory, within: sourceParent)
        }
        #expect(throws: MoveError.outsideAuthorizedDirectory) {
            try prepareMove(from: source, into: directory, within: directory)
        }
    }
}

@Test func rejectsIntermediateSymbolicLinkWhenRevalidating() throws {
    try withTransferFixture { root, source, directory in
        let manager = FileManager.default
        let nested = directory.appendingPathComponent("Nested", isDirectory: true)
        try manager.createDirectory(at: nested, withIntermediateDirectories: false)
        let plan = try prepareMove(from: source, into: nested, within: root)

        let renamed = root.appendingPathComponent("Renamed")
        try manager.moveItem(at: directory, to: renamed)
        try manager.createSymbolicLink(at: directory, withDestinationURL: renamed)

        #expect(throws: MoveError.invalidDestinationDirectory) {
            try moveFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        let actualDestination = renamed.appendingPathComponent("Nested")
        #expect(try manager.contentsOfDirectory(atPath: actualDestination.path).isEmpty)
    }
}

func withTransferFixture(_ body: (URL, URL, URL) throws -> Void) throws {
    let temporaryDirectory = try makeTemporaryDirectory()
    let manager = FileManager.default
    defer { try? manager.removeItem(at: temporaryDirectory) }
    // realpath retains /private in the canonical name of the macOS temporary directory.
    let canonicalPath = try #require(realpath(temporaryDirectory.path, nil))
    defer { free(canonicalPath) }
    let root = URL(fileURLWithPath: String(cString: canonicalPath), isDirectory: true)

    let origin = root.appendingPathComponent("Origin", isDirectory: true)
    let destination = root.appendingPathComponent("Destination", isDirectory: true)
    for directory in [origin, destination] {
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
    }
    let source = origin.appendingPathComponent("sample.txt")
    try Data("original".utf8).write(to: source)
    try body(root, source, destination)
}
