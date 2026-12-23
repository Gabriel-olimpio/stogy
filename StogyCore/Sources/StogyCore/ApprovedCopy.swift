import Darwin
import Foundation

public struct CopyPlan: Sendable {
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

public struct CopyReceipt: Codable, Sendable {
    public let original: URL
    public let copy: URL
    fileprivate let snapshot: TransferSnapshot
    fileprivate let copiedFile: FileVersion
}

public struct UndoCopyPlan: Sendable {
    public let original: URL
    public var copy: URL { trashPlan.source }

    fileprivate let paths: TransferPaths
    fileprivate let snapshot: TransferSnapshot
    fileprivate let trashPlan: TrashPlan
}

public enum CopyError: Error, Equatable {
    case stagingFileChanged
    case stagingCleanupFailed(URL)
}

func prepareCopy(from source: URL, into directory: URL, within authorizedDirectory: URL) throws -> CopyPlan {
    CopyPlan(transfer: try FileTransferPlan(from: source, into: directory, within: authorizedDirectory))
}

/// Prepares a copy between independently authorized, canonical directories.
public func prepareCopy(
    from source: URL, into directory: URL, withinSource sourceRoot: URL, withinDestination destinationRoot: URL
) throws -> CopyPlan {
    CopyPlan(transfer: try FileTransferPlan(from: source, into: directory, within: sourceRoot,
                                            destinationRoot: destinationRoot))
}

/// Copies the reviewed file while the destination authorization is active.
public func copyFile(_ plan: CopyPlan, approved: Bool, withinDestination authorizedDirectory: URL) throws -> URL {
    guard approved else { throw MoveError.approvalRequired }
    try plan.transfer.requireDestinationAuthorization(at: authorizedDirectory)
    return try copyFile(plan, approved: approved)
}

public func copyFileRecordingReceipt(
    _ plan: CopyPlan, approved: Bool, withinDestination authorizedDirectory: URL
) throws -> (destination: URL, receipt: CopyReceipt?) {
    guard approved else { throw MoveError.approvalRequired }
    try plan.transfer.requireDestinationAuthorization(at: authorizedDirectory)
    let receipt = try publishCopy(plan, approved: approved, copyContents: copyFileContents)
    return (plan.destination, receipt)
}

public func prepareUndoCopy(
    _ receipt: CopyReceipt, withinOriginal originalRoot: URL, withinCopy copyRoot: URL
) throws -> UndoCopyPlan {
    let paths = try TransferPaths(
        source: receipt.original, destinationDirectory: receipt.copy.deletingLastPathComponent(),
        root: originalRoot, destinationRoot: copyRoot
    )
    return try paths.withRevalidatedDirectories(matching: receipt.snapshot) { _ in
        let trash = try prepareTrash(from: receipt.copy, within: copyRoot)
        guard trash.snapshot.root == receipt.snapshot.destinationRoot,
              trash.snapshot.sourceParent == receipt.snapshot.destinationParent,
              trash.snapshot.source == receipt.copiedFile else { throw MoveError.sourceChanged }
        return UndoCopyPlan(original: receipt.original, paths: paths, snapshot: receipt.snapshot, trashPlan: trash)
    }
}

public func undoCopy(
    _ plan: UndoCopyPlan, approved: Bool, withinOriginal originalRoot: URL, withinCopy copyRoot: URL,
    sendToTrash: (TrashPlan, Bool) throws -> URL? = trashFile
) throws -> URL? {
    guard approved else { throw MoveError.approvalRequired }
    guard originalRoot.isFileURL, copyRoot.isFileURL,
          plan.paths.root.path.utf8.elementsEqual(originalRoot.path.utf8),
          plan.paths.destinationRoot.path.utf8.elementsEqual(copyRoot.path.utf8) else {
        throw MoveError.outsideAuthorizedDirectory
    }
    return try plan.paths.withRevalidatedDirectories(matching: plan.snapshot) { _ in
        try sendToTrash(plan.trashPlan, approved)
    }
}

/// Stages a complete copy in the destination directory before publishing it exclusively.
func copyFile(
    _ plan: CopyPlan,
    approved: Bool,
    copyContents: (Int32, Int32) throws -> Void = copyFileContents
) throws -> URL {
    _ = try publishCopy(plan, approved: approved, copyContents: copyContents)
    return plan.destination
}

private func publishCopy(
    _ plan: CopyPlan, approved: Bool, copyContents: (Int32, Int32) throws -> Void
) throws -> CopyReceipt? {
    guard approved else { throw MoveError.approvalRequired }

    let transfer = plan.transfer
    return try transfer.withRevalidatedDirectories { handles in
        let input = openat(handles.source, transfer.filename, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard input >= 0 else { throw posixError(errno) }
        defer { close(input) }
        try transfer.revalidateOpenSource(input)

        let temporaryName = ".stogy-copy-\(UUID().uuidString)"
        let flags = O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC
        let output = openat(handles.destination, temporaryName, flags, mode_t(0o600))
        guard output >= 0 else { throw posixError(errno) }
        defer { close(output) }

        do {
            try copyContents(input, output)
            guard fsync(output) == 0 else { throw posixError(errno) }

            return try transfer.withRevalidatedDirectories { current in
                try transfer.revalidateOpenSource(input)
                guard try matchesOpenFile(output, named: temporaryName, in: handles.destination) else {
                    throw CopyError.stagingFileChanged
                }
                try current.publishExclusively(
                    from: handles.destination, named: temporaryName, as: transfer.filename
                )
                // Build the receipt only if the published name still identifies the open output.
                guard let outputVersion = try? FileVersion.read(from: output),
                      let published = try? FileVersion.read(named: transfer.filename, in: current.destination),
                      outputVersion == published else { return nil }
                return CopyReceipt(original: plan.source, copy: plan.destination,
                                   snapshot: transfer.snapshot, copiedFile: published)
            }
        } catch {
            do {
                if try matchesOpenFile(output, named: temporaryName, in: handles.destination),
                   unlinkat(handles.destination, temporaryName, 0) != 0, errno != ENOENT {
                    throw posixError(errno)
                }
            } catch {
                let directory = plan.destination.deletingLastPathComponent()
                throw CopyError.stagingCleanupFailed(directory.appendingPathComponent(temporaryName))
            }
            throw error
        }
    }
}

private func matchesOpenFile(_ descriptor: Int32, named name: String, in directory: Int32) throws -> Bool {
    var opened = stat()
    guard fstat(descriptor, &opened) == 0 else { throw posixError(errno) }
    var entry = stat()
    if fstatat(directory, name, &entry, AT_SYMLINK_NOFOLLOW) != 0 {
        let code = errno
        if code == ENOENT { return false }
        throw posixError(code)
    }
    return opened.st_dev == entry.st_dev && opened.st_ino == entry.st_ino
}

private func copyFileContents(from source: Int32, to destination: Int32) throws {
    let flags = copyfile_flags_t(COPYFILE_DATA | COPYFILE_XATTR)
    guard fcopyfile(source, destination, nil, flags) == 0 else { throw posixError(errno) }
}
