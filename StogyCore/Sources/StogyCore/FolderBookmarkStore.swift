import Darwin
import Foundation

struct FolderBookmarkStore {
    let directory: URL

    /// Saves the permission granted by the macOS folder picker under a caller-owned identifier.
    func save(_ selectedFolder: URL, as id: UUID) throws {
        let identity = try FolderIdentity.read(from: selectedFolder)
        try persist(selectedFolder, identity: identity, as: id)
    }

    /// Resolves the saved permission and keeps it active only while running the operation.
    func withAccess<Result>(to id: UUID, _ operation: (URL) throws -> Result) throws -> Result {
        let record = try PropertyListDecoder().decode(
            Bookmark.self, from: Data(contentsOf: file(for: id))
        )
        var stale = false
        let folder = try URL(
            resolvingBookmarkData: record.data, options: [.withSecurityScope, .withoutUI, .withoutMounting],
            relativeTo: nil, bookmarkDataIsStale: &stale
        )
        guard folder.startAccessingSecurityScopedResource() else {
            throw CocoaError(.fileReadNoPermission)
        }
        defer { folder.stopAccessingSecurityScopedResource() }

        guard try FolderIdentity.read(from: folder) == record.identity else {
            throw CocoaError(.fileReadNoPermission)
        }
        if stale {
            try persist(folder, identity: record.identity, as: id)
        }
        return try operation(folder)
    }

    private func file(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("plist")
    }

    private func persist(_ folder: URL, identity: FolderIdentity, as id: UUID) throws {
        let data = try folder.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil,
                                           relativeTo: nil)
        let encoded = try PropertyListEncoder().encode(Bookmark(data: data, identity: identity))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try encoded.write(to: file(for: id), options: .atomic)
    }
}

private struct Bookmark: Codable {
    let data: Data
    let identity: FolderIdentity
}

private struct FolderIdentity: Codable, Equatable {
    // The mount's device number can change between launches.
    let inode: ino_t
    let birthSeconds: Int
    let birthNanoseconds: Int

    static func read(from folder: URL) throws -> FolderIdentity {
        guard folder.isFileURL, !folder.path.utf8.contains(0) else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let descriptor = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard descriptor >= 0 else { throw posixError(errno) }
        defer { close(descriptor) }

        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw posixError(errno) }
        return FolderIdentity(inode: info.st_ino, birthSeconds: info.st_birthtimespec.tv_sec,
                              birthNanoseconds: info.st_birthtimespec.tv_nsec)
    }
}
