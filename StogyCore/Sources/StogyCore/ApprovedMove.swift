import Darwin
import Foundation

struct MovePlan {
    let source: URL
    let destination: URL

    fileprivate let paths: MovePaths
    fileprivate let snapshot: MoveSnapshot
}

/// Prepares a preview within a canonical directory that the caller is authorized to use.
func prepareMove(from source: URL, into directory: URL, within authorizedDirectory: URL) throws -> MovePlan {
    let paths = try MovePaths(source: source, destinationDirectory: directory, root: authorizedDirectory)
    return try paths.withDirectories { handles in
        let snapshot = try handles.snapshot(of: paths.filename)
        try handles.checkVacancy(of: paths.filename)
        return MovePlan(
            source: source,
            destination: directory.appendingPathComponent(paths.filename, isDirectory: false),
            paths: paths,
            snapshot: snapshot
        )
    }
}

/// Executes the exact plan shown to the user after an explicit confirmation.
func moveFile(_ plan: MovePlan, approved: Bool) throws -> URL {
    guard approved else { throw MoveError.approvalRequired }

    return try plan.paths.withDirectories { handles in
        let filename = plan.paths.filename
        let current = try handles.snapshot(of: filename)
        guard current.root == plan.snapshot.root else { throw MoveError.outsideAuthorizedDirectory }
        guard current.sourceParent == plan.snapshot.sourceParent,
              current.source == plan.snapshot.source,
              current.sourceChangeSeconds == plan.snapshot.sourceChangeSeconds,
              current.sourceChangeNanoseconds == plan.snapshot.sourceChangeNanoseconds else {
            throw MoveError.sourceChanged
        }
        guard current.destinationParent == plan.snapshot.destinationParent else {
            throw MoveError.destinationChanged
        }
        try handles.checkVacancy(of: filename)

        // The filesystem enforces vacancy at rename time, including after the check above.
        let flags = UInt32(RENAME_EXCL | RENAME_NOFOLLOW_ANY)
        guard renameatx_np(handles.source, filename, handles.destination, filename, flags) == 0 else {
            let code = errno
            if code == EEXIST { throw MoveError.destinationOccupied }
            throw posixError(code)
        }
        return plan.destination
    }
}

fileprivate struct MovePaths {
    let root: URL
    let sourceParent: String
    let destinationParent: String
    let filename: String

    init(source: URL, destinationDirectory: URL, root: URL) throws {
        let rootComponents = try Self.components(of: root)
        let sourceComponents = try Self.components(of: source)
        let destinationComponents = try Self.components(of: destinationDirectory)
        self.root = root
        // A component comparison keeps similarly named sibling directories out of scope.
        sourceParent = try Self.relativePath(Array(sourceComponents.dropLast()), under: rootComponents)
        destinationParent = try Self.relativePath(destinationComponents, under: rootComponents)
        filename = sourceComponents[sourceComponents.count - 1]
    }

    private static func components(of url: URL) throws -> [String] {
        let components = url.pathComponents
        guard url.isFileURL, components.first == "/", !url.path.utf8.contains(0),
              !components.contains("."), !components.contains("..") else {
            throw MoveError.outsideAuthorizedDirectory
        }
        return components
    }

    private static func relativePath(_ components: [String], under root: [String]) throws -> String {
        guard components.starts(with: root, by: { $0.utf8.elementsEqual($1.utf8) }) else {
            throw MoveError.outsideAuthorizedDirectory
        }
        let relative = components.dropFirst(root.count)
        return relative.isEmpty ? "." : relative.joined(separator: "/")
    }

    func withDirectories<Result>(_ body: (MoveDirectories) throws -> Result) throws -> Result {
        let flags = O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY
        let rootFD = open(root.path, flags)
        guard rootFD >= 0 else { throw directoryError(errno, .outsideAuthorizedDirectory) }
        defer { close(rootFD) }

        let sourceFD = openat(rootFD, sourceParent, flags | O_RESOLVE_BENEATH)
        guard sourceFD >= 0 else { throw directoryError(errno, .invalidSource) }
        defer { close(sourceFD) }

        let destinationFD = openat(rootFD, destinationParent, flags | O_RESOLVE_BENEATH)
        guard destinationFD >= 0 else { throw directoryError(errno, .invalidDestinationDirectory) }
        defer { close(destinationFD) }

        return try body(MoveDirectories(root: rootFD, source: sourceFD, destination: destinationFD))
    }

    private func directoryError(_ code: Int32, _ invalid: MoveError) -> any Error {
        switch code {
        case ENOENT, ENOTDIR, ELOOP, ENOTCAPABLE: invalid
        default: posixError(code)
        }
    }
}

fileprivate struct MoveDirectories {
    let root: Int32
    let source: Int32
    let destination: Int32

    func snapshot(of filename: String) throws -> MoveSnapshot {
        var info = stat()
        guard fstatat(source, filename, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
            let code = errno
            if code == ENOENT { throw MoveError.invalidSource }
            throw posixError(code)
        }
        guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else { throw MoveError.invalidSource }

        return try MoveSnapshot(
            root: identity(of: root),
            sourceParent: identity(of: source),
            destinationParent: identity(of: destination),
            source: FileIdentity(info),
            sourceChangeSeconds: info.st_ctimespec.tv_sec,
            sourceChangeNanoseconds: info.st_ctimespec.tv_nsec
        )
    }

    func checkVacancy(of filename: String) throws {
        var info = stat()
        guard fstatat(destination, filename, &info, AT_SYMLINK_NOFOLLOW) != 0 else {
            throw MoveError.destinationOccupied
        }
        let code = errno
        guard code == ENOENT else { throw posixError(code) }
    }

    private func identity(of descriptor: Int32) throws -> FileIdentity {
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw posixError(errno) }
        return FileIdentity(info)
    }
}

fileprivate struct MoveSnapshot {
    let root: FileIdentity
    let sourceParent: FileIdentity
    let destinationParent: FileIdentity
    let source: FileIdentity
    let sourceChangeSeconds: Int
    let sourceChangeNanoseconds: Int
}

fileprivate struct FileIdentity: Equatable {
    let device: dev_t
    let inode: ino_t
    let birthSeconds: Int
    let birthNanoseconds: Int

    init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
        birthSeconds = info.st_birthtimespec.tv_sec
        birthNanoseconds = info.st_birthtimespec.tv_nsec
    }
}

private func posixError(_ code: Int32) -> POSIXError {
    POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
}
