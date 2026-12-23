import Darwin
import Foundation

public struct TrashPlan: Sendable {
    public let source: URL

    fileprivate let paths: TransferPaths
    let snapshot: TransferSnapshot

    /// Validate the entire reviewed batch before staging its first file.
    public func revalidate(within directory: URL) throws {
        guard directory.isFileURL, paths.root.path.utf8.elementsEqual(directory.path.utf8) else {
            throw MoveError.outsideAuthorizedDirectory
        }
        try paths.withRevalidatedDirectories(matching: snapshot) { _ in }
    }
}

public struct TrashReceipt: Codable, Sendable {
    public let original: URL
    public let trashed: URL
    fileprivate let originalSnapshot: TransferSnapshot
    fileprivate let trashedFile: FileVersion
}

public struct TrashResult: Sendable {
    public let destination: URL?
    public let receipt: TrashReceipt?
}

public struct RestoreTrashPlan: Sendable {
    fileprivate let transfer: FileTransferPlan

    public var source: URL { transfer.source }
    public var destination: URL { transfer.destination }
}

public enum TrashError: LocalizedError, Equatable {
    case recoveryRequired(URL)
    case locationUnverified(URL)

    public var errorDescription: String? {
        switch self {
        case .recoveryRequired(let url):
            "O arquivo foi preservado em \(url.path). O nome original não pôde ser restaurado."
        case .locationUnverified(let url):
            "Não foi possível confirmar a localização do arquivo. O último caminho conhecido é \(url.path)."
        }
    }
}

/// Prepares the exact regular file that will be shown for confirmation.
public func prepareTrash(from source: URL, within authorizedDirectory: URL) throws -> TrashPlan {
    let paths = try TransferPaths(source: source, destinationDirectory: source.deletingLastPathComponent(),
                                  root: authorizedDirectory)
    let snapshot = try paths.withDirectories { try $0.snapshot(of: paths.filename) }
    return TrashPlan(source: source, paths: paths, snapshot: snapshot)
}

/// Sends the reviewed file to the macOS Trash after explicit approval.
public func trashFile(_ plan: TrashPlan, approved: Bool) throws -> URL? {
    try trashFileRecordingReceipt(plan, approved: approved).destination
}

public func trashFileRecordingReceipt(_ plan: TrashPlan, approved: Bool) throws -> TrashResult {
    try trashFileRecordingReceipt(plan, approved: approved, using: sendToSystemTrash)
}

func trashFile(
    _ plan: TrashPlan, approved: Bool, using sendToTrash: (URL) throws -> URL?
) throws -> URL? {
    try trashFileRecordingReceipt(plan, approved: approved, using: sendToTrash).destination
}

/// Captures the file's identity across trash publication without needing to open the Trash directory.
public func trashFileRecordingReceipt(
    _ plan: TrashPlan, approved: Bool, using sendToTrash: (URL) throws -> URL?
) throws -> TrashResult {
    guard approved else { throw MoveError.approvalRequired }

    return try plan.paths.withRevalidatedDirectories(matching: plan.snapshot) { handles in
        let filename = plan.paths.filename
        let stagingName = ".stogy-trash-\(UUID().uuidString)"
        let stagingDirectory = plan.source.deletingLastPathComponent()
            .appendingPathComponent(stagingName, isDirectory: true)
        let stagedURL = stagingDirectory.appendingPathComponent(filename, isDirectory: false)
        guard mkdirat(handles.source, stagingName, mode_t(0o700)) == 0 else { throw posixError(errno) }
        // AT_REMOVEDIR only removes an empty directory, including after a failed rollback.
        defer { _ = unlinkat(handles.source, stagingName, AT_REMOVEDIR) }
        let flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC
        let staging = openat(handles.source, stagingName, flags)
        guard staging >= 0 else { throw posixError(errno) }
        defer { close(staging) }

        try renameExclusively(from: handles.source, named: filename, into: staging, as: filename)
        guard let staged = try? FileVersion.read(named: filename, in: staging) else {
            throw TrashError.locationUnverified(lastKnownURL(in: staging, for: stagedURL))
        }

        do {
            guard staged.matchesAfterRename(plan.snapshot.source) else { throw MoveError.sourceChanged }

            // Foundation takes a URL. Check that it still resolves to the opened staging directory.
            let visible = open(stagingDirectory.path, flags)
            guard visible >= 0 else { throw MoveError.sourceChanged }
            defer { close(visible) }
            guard try FileIdentity.read(from: visible) == FileIdentity.read(from: staging),
                  try FileVersion.read(named: filename, in: visible) == staged else {
                throw MoveError.sourceChanged
            }

            let item = openat(visible, filename, O_EVTONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            defer { if item >= 0 { close(item) } }
            let openedVersion = item >= 0 ? try? FileVersion.read(from: item) : nil
            let destination = try sendToTrash(stagedURL)
            let receipt: TrashReceipt?
            if let destination, destination.isFileURL,
               destination.path != plan.source.path, destination.path != stagedURL.path,
               openedVersion == staged, let trashed = try? FileVersion.read(from: item),
               trashed.matchesAfterRename(staged) {
                receipt = TrashReceipt(original: plan.source, trashed: destination,
                                       originalSnapshot: plan.snapshot, trashedFile: trashed)
            } else {
                receipt = nil
            }
            return TrashResult(destination: destination, receipt: receipt)
        } catch {
            let recoveryURL = lastKnownURL(in: staging, for: stagedURL)
            guard let current = try? FileVersion.read(named: filename, in: staging),
                  current.identity == staged.identity else {
                throw TrashError.locationUnverified(recoveryURL)
            }
            do {
                try renameExclusively(from: staging, named: filename, into: handles.source, as: filename)
            } catch {
                throw TrashError.recoveryRequired(recoveryURL)
            }
            throw error
        }
    }
}

/// Restores only the recorded item to the exact original folder and filename.
public func prepareRestoreTrash(
    _ receipt: TrashReceipt, withinTrash trashDirectory: URL, withinOriginal originalRoot: URL
) throws -> RestoreTrashPlan {
    guard trashDirectory.isFileURL,
          receipt.trashed.deletingLastPathComponent().path.utf8.elementsEqual(trashDirectory.path.utf8) else {
        throw MoveError.outsideAuthorizedDirectory
    }
    let transfer = try FileTransferPlan(
        from: receipt.trashed, into: receipt.original.deletingLastPathComponent(), within: trashDirectory,
        destinationRoot: originalRoot, newName: receipt.original.lastPathComponent
    )
    guard transfer.snapshot.source == receipt.trashedFile else { throw MoveError.sourceChanged }
    guard transfer.snapshot.destinationRoot == receipt.originalSnapshot.root,
          transfer.snapshot.destinationParent == receipt.originalSnapshot.sourceParent else {
        throw MoveError.destinationChanged
    }
    return RestoreTrashPlan(transfer: transfer)
}

public func restoreTrashedFile(
    _ plan: RestoreTrashPlan, approved: Bool, withinTrash trashDirectory: URL, withinOriginal originalRoot: URL
) throws -> URL {
    guard approved else { throw MoveError.approvalRequired }
    try plan.transfer.requireSourceAuthorization(at: trashDirectory)
    try plan.transfer.requireDestinationAuthorization(at: originalRoot)
    return try plan.transfer.renameAfterApproval(approved)
}

private func lastKnownURL(in directory: Int32, for stagedURL: URL) -> URL {
    var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
    guard fcntl(directory, F_GETPATH, &buffer) == 0 else { return stagedURL }
    let path = buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    return URL(fileURLWithPath: path, isDirectory: true)
        .appendingPathComponent(stagedURL.lastPathComponent, isDirectory: false)
}

private func sendToSystemTrash(_ url: URL) throws -> URL? {
    var resultingURL: NSURL?
    try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
    return resultingURL as URL?
}
