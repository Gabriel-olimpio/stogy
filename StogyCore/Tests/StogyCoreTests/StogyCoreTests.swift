import Foundation
import Testing
@testable import StogyCore

// Helper para criar e gerenciar a pasta temporária única
private func makeTemporaryDirectory() throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("StogyCoreTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

@Test func listsOnlyDirectRegularFiles() throws {
    let tempDir = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: tempDir) }
    
    let receita = tempDir.appendingPathComponent("receita.pdf")
    let notas = tempDir.appendingPathComponent("notas.txt")
    let subpasta = tempDir.appendingPathComponent("Subpasta", isDirectory: true)
    let interno = subpasta.appendingPathComponent("interno.txt")
    
    try FileManager.default.createDirectory(at: subpasta, withIntermediateDirectories: true)
    try Data().write(to: receita)
    try Data().write(to: notas)
    try Data().write(to: interno)
    
    let files = try listFiles(in: tempDir)
    let names = Set(files.map(\.lastPathComponent))
    
    #expect(names == ["receita.pdf", "notas.txt"])
}

@Test func returnsEmptyArrayForEmptyDirectory() throws {
    let tempDir = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: tempDir) }
    
    let files = try listFiles(in: tempDir)
    
    #expect(files.isEmpty)
}

@Test func throwsErrorForNonExistentDirectory() {
    let missingDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("StogyCoreTests-Missing-\(UUID().uuidString)", isDirectory: true)
    
    #expect(throws: Error.self) {
        try listFiles(in: missingDir)
    }
}

@Test func excludesSymbolicLinksToFiles() throws {
    let tempDir = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: tempDir) }
    
    let regularFile = tempDir.appendingPathComponent("real.txt")
    let symlink = tempDir.appendingPathComponent("atalho.txt")
    
    try Data().write(to: regularFile)
    try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: regularFile)
    
    let files = try listFiles(in: tempDir)
    let names = Set(files.map(\.lastPathComponent))
    
    #expect(names == ["real.txt"])
}

@Test func simulatesMoveWithoutChangingFiles() throws {
    let tempDir = try makeTemporaryDirectory()
    let manager = FileManager.default
    defer { try? manager.removeItem(at: tempDir) }

    let origin = tempDir.appendingPathComponent("Origin", isDirectory: true)
    let destination = tempDir.appendingPathComponent("Destination", isDirectory: true)
    for directory in [origin, destination] {
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
    }
    let source = origin.appendingPathComponent("sample.txt")
    let bytes = Data("original".utf8)
    try bytes.write(to: source)

    let proposed = try simulateMove(from: source, into: destination)

    #expect(proposed == destination.appendingPathComponent("sample.txt"))
    #expect(try Data(contentsOf: source) == bytes)
    let contents = try manager.contentsOfDirectory(atPath: destination.path)
    #expect(contents.isEmpty)
}

@Test func rejectsMissingSourcesDirectoriesAndSourceLinks() throws {
    let tempDir = try makeTemporaryDirectory()
    let manager = FileManager.default
    defer { try? manager.removeItem(at: tempDir) }

    let source = tempDir.appendingPathComponent("sample.txt")
    let link = tempDir.appendingPathComponent("source-link.txt")
    try Data().write(to: source)
    try manager.createSymbolicLink(at: link, withDestinationURL: source)

    for invalidSource in [tempDir.appendingPathComponent("missing.txt"), tempDir, link] {
        #expect(throws: MoveError.invalidSource) {
            try simulateMove(from: invalidSource, into: tempDir)
        }
    }
}

@Test func rejectsMissingDestinationDirectoriesFilesAndDestinationLinks() throws {
    let tempDir = try makeTemporaryDirectory()
    let manager = FileManager.default
    defer { try? manager.removeItem(at: tempDir) }

    let source = tempDir.appendingPathComponent("sample.txt")
    let missing = tempDir.appendingPathComponent("Missing", isDirectory: true)
    let link = tempDir.appendingPathComponent("DestinationLink")
    try Data().write(to: source)
    try manager.createSymbolicLink(at: link, withDestinationURL: tempDir)

    for invalidDestination in [missing, source, link] {
        #expect(throws: MoveError.invalidDestinationDirectory) {
            try simulateMove(from: source, into: invalidDestination)
        }
    }

    #expect(!manager.fileExists(atPath: missing.path))
}

@Test func rejectsOccupiedDestinationAndPreservesBothContents() throws {
    let tempDir = try makeTemporaryDirectory()
    let manager = FileManager.default
    defer { try? manager.removeItem(at: tempDir) }

    let destination = tempDir.appendingPathComponent("Destination", isDirectory: true)
    try manager.createDirectory(at: destination, withIntermediateDirectories: false)
    let source = tempDir.appendingPathComponent("sample.txt")
    let existing = destination.appendingPathComponent(source.lastPathComponent)
    let sourceBytes = Data("source".utf8)
    let existingBytes = Data("existing".utf8)
    try sourceBytes.write(to: source)
    try existingBytes.write(to: existing)

    #expect(throws: MoveError.destinationOccupied) {
        try simulateMove(from: source, into: destination)
    }
    #expect(try Data(contentsOf: source) == sourceBytes)
    #expect(try Data(contentsOf: existing) == existingBytes)
}

@Test func treatsDanglingLinkAsOccupiedDestination() throws {
    let tempDir = try makeTemporaryDirectory()
    let manager = FileManager.default
    defer { try? manager.removeItem(at: tempDir) }

    let destination = tempDir.appendingPathComponent("Destination", isDirectory: true)
    try manager.createDirectory(at: destination, withIntermediateDirectories: false)
    let source = tempDir.appendingPathComponent("sample.txt")
    let link = destination.appendingPathComponent(source.lastPathComponent)
    let missing = destination.appendingPathComponent("missing.txt")
    try Data().write(to: source)
    try manager.createSymbolicLink(at: link, withDestinationURL: missing)

    #expect(throws: MoveError.destinationOccupied) {
        try simulateMove(from: source, into: destination)
    }
    let linkTarget = try manager.destinationOfSymbolicLink(atPath: link.path)
    #expect(linkTarget == missing.path)
}
