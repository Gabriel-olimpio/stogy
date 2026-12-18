import Darwin
import Foundation
import Testing
@testable import StogyCore

@Test func copiesOnlyAfterApprovalAndPreservesTheSource() throws {
    try withTransferFixture { root, source, directory in
        let attribute = "dev.stogy.fixture"
        let attributeBytes = Data("metadata fixture".utf8)
        let status = attributeBytes.withUnsafeBytes {
            setxattr(source.path, attribute, $0.baseAddress, $0.count, 0, 0)
        }
        try #require(status == 0)
        let plan = try prepareCopy(from: source, into: directory, within: root)
        let bytes = Data("original".utf8)
        #expect(plan.source == source)
        #expect(plan.destination == directory.appendingPathComponent("sample.txt"))

        #expect(throws: MoveError.approvalRequired) {
            try copyFile(plan, approved: false) { _, _ in
                Issue.record("Copy started without approval")
            }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)

        let copied = try copyFile(plan, approved: true)
        #expect(copied == plan.destination)
        #expect(try Data(contentsOf: source) == bytes)
        #expect(try Data(contentsOf: copied) == bytes)
        var copiedAttribute = Data(count: attributeBytes.count)
        let attributeSize = copiedAttribute.withUnsafeMutableBytes {
            getxattr(copied.path, attribute, $0.baseAddress, $0.count, 0, 0)
        }
        #expect(attributeSize == attributeBytes.count)
        #expect(copiedAttribute == attributeBytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["sample.txt"])
    }
}

@Test func copyRejectsAReplacementSourceAfterPreview() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareCopy(from: source, into: directory, within: root)
        try Data("replacement".utf8).write(to: source, options: .atomic)

        #expect(throws: MoveError.sourceChanged) {
            try copyFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("replacement".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}

@Test func copyRejectsAnOccupiedDestinationBeforeAndAfterPreview() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareCopy(from: source, into: directory, within: root)
        let bytes = Data("existing".utf8)
        try bytes.write(to: plan.destination)

        #expect(throws: MoveError.destinationOccupied) {
            try prepareCopy(from: source, into: directory, within: root)
        }
        #expect(throws: MoveError.destinationOccupied) {
            try copyFile(plan, approved: true)
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try Data(contentsOf: plan.destination) == bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["sample.txt"])
    }
}

@Test func copyDiscardsStagedBytesWhenTheSourceChangesDuringCopy() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareCopy(from: source, into: directory, within: root)
        let changed = Data("changed!".utf8)

        #expect(throws: MoveError.sourceChanged) {
            try copyFile(plan, approved: true) { input, output in
                try stageFixtureBytes(from: input, to: output)
                let editor = try FileHandle(forWritingTo: source)
                defer { try? editor.close() }
                try editor.write(contentsOf: changed)
            }
        }
        #expect(try Data(contentsOf: source) == changed)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}

@Test func copyPreservesAFileThatAppearsDuringCopy() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareCopy(from: source, into: directory, within: root)
        let existing = Data("arrived during the copy".utf8)

        #expect(throws: MoveError.destinationOccupied) {
            try copyFile(plan, approved: true) { input, output in
                try stageFixtureBytes(from: input, to: output)
                try existing.write(to: plan.destination)
            }
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try Data(contentsOf: plan.destination) == existing)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["sample.txt"])
    }
}

@Test func copyCleansUpIfTheDestinationDirectoryChangesDuringCopy() throws {
    try withTransferFixture { root, source, directory in
        let files = FileManager.default
        let plan = try prepareCopy(from: source, into: directory, within: root)
        let previousDirectory = root.appendingPathComponent("PreviousDestination")

        #expect(throws: MoveError.destinationChanged) {
            try copyFile(plan, approved: true) { input, output in
                try stageFixtureBytes(from: input, to: output)
                try files.moveItem(at: directory, to: previousDirectory)
                try files.createDirectory(at: directory, withIntermediateDirectories: false)
            }
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try files.contentsOfDirectory(atPath: directory.path).isEmpty)
        #expect(try files.contentsOfDirectory(atPath: previousDirectory.path).isEmpty)
    }
}

@Test func copyCleansUpAfterAnErrorWritingTheStagingFile() throws {
    try withTransferFixture { root, source, directory in
        let plan = try prepareCopy(from: source, into: directory, within: root)
        let failure = POSIXError(.EIO)

        #expect(throws: failure) {
            try copyFile(plan, approved: true) { input, output in
                try stageFixtureBytes(from: input, to: output)
                throw failure
            }
        }
        #expect(try Data(contentsOf: source) == Data("original".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}

@Test func copiesBetweenIndependentScopesAfterExplicitApproval() throws {
    try withTransferFixture { root, source, destination in
        let plan = try prepareCopy(from: source, into: destination,
                                   withinSource: source.deletingLastPathComponent(), withinDestination: destination)
        #expect(plan.source == source)
        #expect(throws: MoveError.approvalRequired) {
            try copyFile(plan, approved: false, withinDestination: destination)
        }
        #expect(throws: MoveError.destinationChanged) {
            try copyFile(plan, approved: true, withinDestination: root)
        }
        #expect(!FileManager.default.fileExists(atPath: plan.destination.path))

        let result = try copyFile(plan, approved: true, withinDestination: destination)
        let original = try Data(contentsOf: source)
        let copied = try Data(contentsOf: result)
        #expect(result == plan.destination)
        #expect(original == Data("original".utf8))
        #expect(copied == original)
    }
}

private func stageFixtureBytes(from source: Int32, to destination: Int32) throws {
    guard fcopyfile(source, destination, nil, copyfile_flags_t(COPYFILE_DATA)) == 0 else {
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
