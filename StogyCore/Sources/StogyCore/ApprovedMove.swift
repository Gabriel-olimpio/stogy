import Darwin
import Foundation

public struct MovePlan: Sendable {
    fileprivate let transfer: FileTransferPlan

    public var source: URL { transfer.source }
    public var destination: URL { transfer.destination }

    /// Check the reviewed snapshot without publishing any file.
    public func revalidate(withinSource source: URL, withinDestination destination: URL) throws {
        try transfer.requireSourceAuthorization(at: source)
        try transfer.requireDestinationAuthorization(at: destination)
        try transfer.withRevalidatedDirectories { _ in }
    }
}

/// Prepares a preview within a canonical directory that the caller is authorized to use.
func prepareMove(from source: URL, into directory: URL, within authorizedDirectory: URL) throws -> MovePlan {
    MovePlan(transfer: try FileTransferPlan(from: source, into: directory, within: authorizedDirectory))
}

/// Prepares a move between independently authorized, canonical directories.
public func prepareMove(
    from source: URL, into directory: URL, withinSource sourceRoot: URL, withinDestination destinationRoot: URL
) throws -> MovePlan {
    MovePlan(transfer: try FileTransferPlan(from: source, into: directory, within: sourceRoot,
                                            destinationRoot: destinationRoot))
}

/// Executes the exact move shown to the user after an explicit confirmation.
func moveFile(_ plan: MovePlan, approved: Bool) throws -> URL {
    try plan.transfer.renameAfterApproval(approved)
}

/// Executes a preview while the destination authorization is active.
public func moveFile(_ plan: MovePlan, approved: Bool, withinDestination authorizedDirectory: URL) throws -> URL {
    guard approved else { throw MoveError.approvalRequired }
    try plan.transfer.requireDestinationAuthorization(at: authorizedDirectory)
    return try moveFile(plan, approved: approved)
}

/// Identifies a completed move or rename, including the state of the file after publication.
public struct MoveReceipt: Codable, Sendable {
    public let source: URL
    public let destination: URL
    fileprivate let previous: TransferSnapshot
    fileprivate let movedFile: FileVersion
}

public func moveFileRecordingReceipt(
    _ plan: MovePlan, approved: Bool, withinDestination authorizedDirectory: URL
) throws -> (destination: URL, receipt: MoveReceipt?) {
    guard approved else { throw MoveError.approvalRequired }
    try plan.transfer.requireDestinationAuthorization(at: authorizedDirectory)
    let receipt = try plan.transfer.renameAfterApproval(approved) { handles in
        plan.transfer.receipt(in: handles)
    }
    return (plan.destination, receipt)
}

/// Prepares a new move that reverses a completed one under the current authorizations.
public func prepareUndoMove(
    _ receipt: MoveReceipt, withinSource sourceRoot: URL, withinDestination destinationRoot: URL
) throws -> MovePlan {
    let reverse = try FileTransferPlan(
        from: receipt.destination, into: receipt.source.deletingLastPathComponent(),
        within: sourceRoot, destinationRoot: destinationRoot, newName: receipt.source.lastPathComponent
    )
    try reverse.requireReverse(of: receipt)
    return MovePlan(transfer: reverse)
}

public func undoMove(
    _ plan: MovePlan, approved: Bool, withinSource sourceRoot: URL, withinDestination destinationRoot: URL
) throws -> URL {
    guard approved else { throw MoveError.approvalRequired }
    try plan.transfer.requireSourceAuthorization(at: sourceRoot)
    return try moveFile(plan, approved: approved, withinDestination: destinationRoot)
}

struct FileTransferPlan: Sendable {
    let source: URL
    let destination: URL

    private let paths: TransferPaths
    let snapshot: TransferSnapshot
    private let destinationFilename: String

    var filename: String { paths.filename }

    init(
        from source: URL, into directory: URL, within authorizedDirectory: URL,
        destinationRoot: URL? = nil, newName: String? = nil
    ) throws {
        let paths = try TransferPaths(source: source, destinationDirectory: directory, root: authorizedDirectory,
                                      destinationRoot: destinationRoot)
        let name = newName ?? paths.filename
        // Check bytes so a separator is rejected even inside a multi-scalar Swift Character.
        guard !name.isEmpty, name != ".", name != "..",
              !name.utf8.contains(UInt8(ascii: "/")), !name.utf8.contains(0) else {
            throw MoveError.invalidDestinationName
        }

        self.source = source
        destination = directory.appendingPathComponent(name, isDirectory: false)
        destinationFilename = name
        self.paths = paths
        snapshot = try paths.withDirectories { handles in
            let current = try handles.snapshot(of: paths.filename)
            try handles.checkVacancy(of: name)
            return current
        }
    }

    func requireDestinationAuthorization(at directory: URL) throws {
        guard directory.isFileURL, paths.destinationRoot.path.utf8.elementsEqual(directory.path.utf8) else {
            throw MoveError.destinationChanged
        }
    }

    func requireSourceAuthorization(at directory: URL) throws {
        guard directory.isFileURL, paths.root.path.utf8.elementsEqual(directory.path.utf8) else {
            throw MoveError.outsideAuthorizedDirectory
        }
    }

    func renameAfterApproval(_ approved: Bool) throws -> URL {
        try renameAfterApproval(approved) { _ in destination }
    }

    func renameAfterApproval<Result>(
        _ approved: Bool, then result: (TransferDirectories) -> Result
    ) throws -> Result {
        guard approved else { throw MoveError.approvalRequired }

        return try withRevalidatedDirectories { handles in
            try handles.publishExclusively(from: handles.source, named: filename, as: destinationFilename)
            return result(handles)
        }
    }

    func receipt(in handles: TransferDirectories) -> MoveReceipt? {
        guard let movedFile = try? FileVersion.read(named: destinationFilename, in: handles.destination),
              movedFile.matchesAfterRename(snapshot.source) else { return nil }
        return MoveReceipt(source: source, destination: destination, previous: snapshot, movedFile: movedFile)
    }

    func requireReverse(of receipt: MoveReceipt) throws {
        guard snapshot.root == receipt.previous.destinationRoot,
              snapshot.sourceParent == receipt.previous.destinationParent,
              snapshot.source == receipt.movedFile else { throw MoveError.sourceChanged }
        guard snapshot.destinationRoot == receipt.previous.root,
              snapshot.destinationParent == receipt.previous.sourceParent else { throw MoveError.destinationChanged }
    }

    func withRevalidatedDirectories<Result>(_ body: (TransferDirectories) throws -> Result) throws -> Result {
        try paths.withRevalidatedDirectories(matching: snapshot) { handles in
            try handles.checkVacancy(of: destinationFilename)
            return try body(handles)
        }
    }

    func revalidateOpenSource(_ descriptor: Int32) throws {
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw posixError(errno) }
        guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              FileVersion(info) == snapshot.source else { throw MoveError.sourceChanged }
    }
}

struct TransferPaths: Sendable {
    let root: URL
    let destinationRoot: URL
    let sourceParent: String
    let destinationParent: String
    let filename: String

    init(source: URL, destinationDirectory: URL, root: URL, destinationRoot: URL? = nil) throws {
        let destinationRoot = destinationRoot ?? root
        let rootComponents = try Self.components(of: root)
        let destinationRootComponents = try Self.components(of: destinationRoot)
        let sourceComponents = try Self.components(of: source)
        let destinationComponents = try Self.components(of: destinationDirectory)
        self.root = root
        self.destinationRoot = destinationRoot
        // A component comparison keeps similarly named sibling directories out of scope.
        sourceParent = try Self.relativePath(Array(sourceComponents.dropLast()), under: rootComponents)
        destinationParent = try Self.relativePath(destinationComponents, under: destinationRootComponents)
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

    func withDirectories<Result>(_ body: (TransferDirectories) throws -> Result) throws -> Result {
        let flags = O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY
        let rootFD = open(root.path, flags)
        guard rootFD >= 0 else { throw directoryError(errno, .outsideAuthorizedDirectory) }
        defer { close(rootFD) }

        let sourceFD = openat(rootFD, sourceParent, flags | O_RESOLVE_BENEATH)
        guard sourceFD >= 0 else { throw directoryError(errno, .invalidSource) }
        defer { close(sourceFD) }

        let sameRoot = root.path.utf8.elementsEqual(destinationRoot.path.utf8)
        if sameRoot, sourceParent.utf8.elementsEqual(destinationParent.utf8) {
            // An in-place rename uses the same opened directory for both names.
            return try body(TransferDirectories(root: rootFD, source: sourceFD,
                                                destinationRoot: rootFD, destination: sourceFD))
        }

        let destinationRootFD = sameRoot ? rootFD : open(destinationRoot.path, flags)
        guard destinationRootFD >= 0 else { throw directoryError(errno, .invalidDestinationDirectory) }
        defer { if !sameRoot { close(destinationRootFD) } }

        let destinationFD = openat(destinationRootFD, destinationParent, flags | O_RESOLVE_BENEATH)
        guard destinationFD >= 0 else { throw directoryError(errno, .invalidDestinationDirectory) }
        defer { close(destinationFD) }

        return try body(TransferDirectories(root: rootFD, source: sourceFD,
                                            destinationRoot: destinationRootFD, destination: destinationFD))
    }

    func withRevalidatedDirectories<Result>(
        matching snapshot: TransferSnapshot,
        _ body: (TransferDirectories) throws -> Result
    ) throws -> Result {
        try withDirectories { handles in
            let current = try handles.snapshot(of: filename)
            guard current.root == snapshot.root else { throw MoveError.outsideAuthorizedDirectory }
            guard current.sourceParent == snapshot.sourceParent,
                  current.source == snapshot.source else { throw MoveError.sourceChanged }
            guard current.destinationRoot == snapshot.destinationRoot,
                  current.destinationParent == snapshot.destinationParent else { throw MoveError.destinationChanged }
            return try body(handles)
        }
    }

    private func directoryError(_ code: Int32, _ invalid: MoveError) -> any Error {
        switch code {
        case ENOENT, ENOTDIR, ELOOP, ENOTCAPABLE: invalid
        default: posixError(code)
        }
    }
}

struct TransferDirectories {
    fileprivate let root: Int32
    let source: Int32
    fileprivate let destinationRoot: Int32
    let destination: Int32

    func snapshot(of filename: String) throws -> TransferSnapshot {
        try TransferSnapshot(
            root: FileIdentity.read(from: root),
            sourceParent: FileIdentity.read(from: source),
            destinationRoot: FileIdentity.read(from: destinationRoot),
            destinationParent: FileIdentity.read(from: destination),
            source: FileVersion.read(named: filename, in: source)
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

    func publishExclusively(from directory: Int32, named name: String, as filename: String) throws {
        try renameExclusively(from: directory, named: name, into: destination, as: filename)
    }
}

func renameExclusively(from directory: Int32, named name: String, into destination: Int32, as filename: String) throws {
    // Vacancy is enforced by the filesystem at the time of publication.
    let flags = UInt32(RENAME_EXCL | RENAME_NOFOLLOW_ANY)
    guard renameatx_np(directory, name, destination, filename, flags) == 0 else {
        let code = errno
        if code == EEXIST { throw MoveError.destinationOccupied }
        throw posixError(code)
    }
}

struct TransferSnapshot: Codable, Sendable {
    let root: FileIdentity
    let sourceParent: FileIdentity
    let destinationRoot: FileIdentity
    let destinationParent: FileIdentity
    let source: FileVersion
}

struct FileVersion: Codable, Equatable, Sendable {
    let identity: FileIdentity
    let changeSeconds: Int
    let changeNanoseconds: Int
    private let size: off_t
    private let modifiedSeconds: Int
    private let modifiedNanoseconds: Int

    init(_ info: stat) {
        identity = FileIdentity(info)
        changeSeconds = info.st_ctimespec.tv_sec
        changeNanoseconds = info.st_ctimespec.tv_nsec
        size = info.st_size
        modifiedSeconds = info.st_mtimespec.tv_sec
        modifiedNanoseconds = info.st_mtimespec.tv_nsec
    }

    static func read(from descriptor: Int32) throws -> FileVersion {
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw posixError(errno) }
        return FileVersion(info)
    }

    static func read(named filename: String, in directory: Int32) throws -> FileVersion {
        var info = stat()
        guard fstatat(directory, filename, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
            let code = errno
            if code == ENOENT { throw MoveError.invalidSource }
            throw posixError(code)
        }
        guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else { throw MoveError.invalidSource }
        return FileVersion(info)
    }

    // Renaming can change ctime, so compare the inode, size and mtime after staging.
    func matchesAfterRename(_ original: FileVersion) -> Bool {
        identity == original.identity && size == original.size
            && modifiedSeconds == original.modifiedSeconds && modifiedNanoseconds == original.modifiedNanoseconds
    }
}

struct FileIdentity: Codable, Equatable, Sendable {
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

    static func read(from descriptor: Int32) throws -> FileIdentity {
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw posixError(errno) }
        return FileIdentity(info)
    }
}

func posixError(_ code: Int32) -> POSIXError {
    POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
}
