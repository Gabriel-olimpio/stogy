import Foundation

public struct RenamePlan: Sendable {
    fileprivate let transfer: FileTransferPlan

    public var source: URL { transfer.source }
    public var destination: URL { transfer.destination }
}

/// Prepares a name change within the source directory.
public func prepareRename(from source: URL, toName newName: String, within authorizedDirectory: URL) throws -> RenamePlan {
    RenamePlan(transfer: try FileTransferPlan(
        from: source,
        into: source.deletingLastPathComponent(),
        within: authorizedDirectory,
        newName: newName
    ))
}

public func renameFile(_ plan: RenamePlan, approved: Bool) throws -> URL {
    try plan.transfer.renameAfterApproval(approved)
}
