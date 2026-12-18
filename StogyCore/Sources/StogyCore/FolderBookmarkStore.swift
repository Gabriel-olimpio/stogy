import Darwin
import Foundation

public struct FolderBookmarkStore: Equatable, Sendable {
    public struct SavedFolder: Sendable {
        public let id: UUID
        public let path: String?
    }

    // A background renewal must finish before the launcher removes or replaces the record.
    private static let recordLock = NSLock()
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func savedFolders() throws -> [SavedFolder] {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return []
        }
        return files.compactMap { file in
            guard file.pathExtension == "plist",
                  let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { return nil }
            return SavedFolder(id: id, path: (try? read(id))?.path)
        }
    }

    /// Removes only the app's saved bookmark.
    public func remove(_ id: UUID) throws {
        try Self.recordLock.withLock {
            guard unlink(file(for: id).path) != 0 else { return }
            let code = errno
            guard code == ENOENT else { throw posixError(code) }
        }
    }

    /// Saves the permission granted by the macOS folder picker under a caller-owned identifier.
    public func save(_ selectedFolder: URL, as id: UUID) throws {
        try Self.recordLock.withLock {
            let identity = try FolderIdentity.read(from: selectedFolder)
            try persist(selectedFolder, identity: identity, as: id)
        }
    }

    /// Resolves the saved permission and keeps it active only while running the operation.
    public func withAccess<Result>(to id: UUID, _ operation: (URL) throws -> Result) throws -> Result {
        let folder = try openScope(to: id)
        defer { folder.stopAccessingSecurityScopedResource() }
        return try operation(folder)
    }

    /// The caller balances a successful open with stopAccessingSecurityScopedResource().
    public func openScope(to id: UUID) throws -> URL {
        try Self.recordLock.withLock {
            let record = try read(id)
            var stale = false
            let folder = try URL(
                resolvingBookmarkData: record.data, options: [.withSecurityScope, .withoutUI, .withoutMounting],
                relativeTo: nil, bookmarkDataIsStale: &stale
            )
            guard folder.startAccessingSecurityScopedResource() else {
                throw CocoaError(.fileReadNoPermission)
            }
            do {
                guard try FolderIdentity.read(from: folder) == record.identity else {
                    throw CocoaError(.fileReadNoPermission)
                }
                if stale || record.path != folder.path {
                    try persist(folder, identity: record.identity, as: id)
                }
                return folder
            } catch {
                folder.stopAccessingSecurityScopedResource()
                throw error
            }
        }
    }

    private func read(_ id: UUID) throws -> Bookmark {
        try PropertyListDecoder().decode(Bookmark.self, from: Data(contentsOf: file(for: id)))
    }

    private func file(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("plist")
    }

    private func persist(_ folder: URL, identity: FolderIdentity, as id: UUID) throws {
        let data = try folder.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil,
                                           relativeTo: nil)
        let record = Bookmark(data: data, identity: identity, path: folder.path)
        let encoded = try PropertyListEncoder().encode(record)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try encoded.write(to: file(for: id), options: .atomic)
    }
}

private struct Bookmark: Codable {
    let data: Data
    let identity: FolderIdentity
    let path: String?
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
