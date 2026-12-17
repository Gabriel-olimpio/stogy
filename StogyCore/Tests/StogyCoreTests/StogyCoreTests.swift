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
