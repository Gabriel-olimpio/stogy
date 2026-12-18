import Foundation
import Testing
@testable import StogyCore

@Suite struct FolderBookmarkStoreTests {
    @Test func rejectsAnUnregisteredIdentifier() throws {
        try withTransferFixture { root, _, _ in
            let store = FolderBookmarkStore(directory: root)
            do {
                _ = try store.withAccess(to: UUID()) { _ in
                    Issue.record("An unregistered identifier opened access.")
                }
            } catch let error as CocoaError {
                #expect(error.code == .fileReadNoSuchFile)
            }
        }
    }

    @Test func rejectsCorruptedDataWithoutRewritingIt() throws {
        try withTransferFixture { root, _, _ in
            let id = UUID()
            let malformed = Data("invalid plist".utf8)
            let record = root.appendingPathComponent(id.uuidString).appendingPathExtension("plist")
            try malformed.write(to: record)
            let store = FolderBookmarkStore(directory: root)

            #expect(throws: DecodingError.self) {
                try store.withAccess(to: id) { _ in
                    Issue.record("Corrupt bookmark data opened access.")
                }
            }
            let stored = try Data(contentsOf: record)
            #expect(stored == malformed)
        }
    }

    @Test func rejectsAFileAndASymbolicLinkAtRegistration() throws {
        try withTransferFixture { root, source, folder in
            let storage = root.appendingPathComponent("Bookmarks", isDirectory: true)
            let store = FolderBookmarkStore(directory: storage)
            let link = root.appendingPathComponent("Link", isDirectory: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)

            #expect(throws: (any Error).self) { try store.save(source, as: UUID()) }
            #expect(throws: (any Error).self) { try store.save(link, as: UUID()) }
            #expect(!FileManager.default.fileExists(atPath: storage.path))
        }
    }
}
