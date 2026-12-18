import Darwin
import Foundation

public struct CopyPlan: Sendable {
    fileprivate let transfer: FileTransferPlan

    public var source: URL { transfer.source }
    public var destination: URL { transfer.destination }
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

/// Stages a complete copy in the destination directory before publishing it exclusively.
func copyFile(
    _ plan: CopyPlan,
    approved: Bool,
    copyContents: (Int32, Int32) throws -> Void = copyFileContents
) throws -> URL {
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

            try transfer.withRevalidatedDirectories { current in
                try transfer.revalidateOpenSource(input)
                guard try matchesOpenFile(output, named: temporaryName, in: handles.destination) else {
                    throw CopyError.stagingFileChanged
                }
                try current.publishExclusively(
                    from: handles.destination, named: temporaryName, as: transfer.filename
                )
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
        return plan.destination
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
