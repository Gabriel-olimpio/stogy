import Darwin
import Foundation

public struct FileNameMatch: Sendable {
    public let url: URL
    fileprivate let root: FileIdentity
    fileprivate let file: FileIdentity

    /// Rechecks the match while the caller holds the current permission for the folder.
    public func verifiedURL(within authorizedDirectory: URL) throws -> URL {
        let paths = try TransferPaths(source: url, destinationDirectory: url.deletingLastPathComponent(),
                                      root: authorizedDirectory)
        try paths.withDirectories { handles in
            let current = try handles.snapshot(of: paths.filename)
            guard current.root == root, current.source.identity == file else { throw MoveError.sourceChanged }
        }
        return url
    }
}

public struct FileNameSearchResult: Sendable {
    public fileprivate(set) var matches: [FileNameMatch] = []
    public fileprivate(set) var skippedEntries = false
}

/// Searches regular, visible files without following links or entering packages.
public func searchFiles(named query: String, in authorizedDirectory: URL) throws -> FileNameSearchResult {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return FileNameSearchResult() }
    guard authorizedDirectory.isFileURL, !authorizedDirectory.path.utf8.contains(0) else {
        throw MoveError.outsideAuthorizedDirectory
    }

    let flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC
    let root = open(authorizedDirectory.path, flags)
    guard root >= 0 else { throw posixError(errno) }
    defer { close(root) }
    let identity = try FileIdentity.read(from: root)
    var pending = ["."]
    var result = FileNameSearchResult()

    // Each directory is opened relative to the authorized descriptor, including nested paths.
    while let relative = pending.popLast() {
        try Task.checkCancellation()
        let descriptor = openat(root, relative, flags | O_RESOLVE_BENEATH)
        guard descriptor >= 0 else {
            if relative == "." { throw posixError(errno) }
            result.skippedEntries = true
            continue
        }
        do {
            try scanNames(descriptor, relative: relative, root: authorizedDirectory, identity: identity,
                          query: query, pending: &pending, result: &result)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if relative == "." { throw error }
            result.skippedEntries = true
        }
    }
    return result
}

private func scanNames(
    _ descriptor: Int32, relative: String, root: URL, identity: FileIdentity, query: String,
    pending: inout [String], result: inout FileNameSearchResult
) throws {
    guard let directory = fdopendir(descriptor) else {
        let error = posixError(errno)
        close(descriptor)
        throw error
    }
    defer { closedir(directory) }

    while true {
        try Task.checkCancellation()
        errno = 0
        guard let entry = readdir(directory) else {
            if errno != 0 { throw posixError(errno) }
            return
        }
        let capacity = Int(entry.pointee.d_namlen) + 1
        let name = withUnsafePointer(to: &entry.pointee.d_name) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: capacity) { String(validatingCString: $0) }
        }
        guard let name, !name.hasPrefix(".") else { continue }

        var info = stat()
        guard fstatat(descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
            result.skippedEntries = true
            continue
        }
        guard info.st_flags & UInt32(UF_HIDDEN) == 0 else { continue }

        let path = relative == "." ? name : relative + "/" + name
        switch info.st_mode & mode_t(S_IFMT) {
        case mode_t(S_IFDIR):
            let folder = root.appendingPathComponent(path, isDirectory: true)
            if (try? folder.resourceValues(forKeys: [.isPackageKey]).isPackage) != true {
                pending.append(path)
            }
        case mode_t(S_IFREG) where name.localizedStandardContains(query):
            let file = root.appendingPathComponent(path, isDirectory: false)
            result.matches.append(FileNameMatch(url: file, root: identity, file: FileIdentity(info)))
        default:
            break
        }
    }
}
