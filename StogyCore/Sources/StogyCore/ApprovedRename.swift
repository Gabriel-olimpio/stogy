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

public func renameFileRecordingReceipt(
    _ plan: RenamePlan, approved: Bool
) throws -> (destination: URL, receipt: MoveReceipt?) {
    let receipt = try plan.transfer.renameAfterApproval(approved) { handles in
        plan.transfer.receipt(in: handles)
    }
    return (plan.destination, receipt)
}

/// Prepares the inverse name change in the same authorized directory.
public func prepareUndoRename(_ receipt: MoveReceipt, within authorizedDirectory: URL) throws -> RenamePlan {
    let reverse = try prepareRename(from: receipt.destination, toName: receipt.source.lastPathComponent,
                                    within: authorizedDirectory)
    try reverse.transfer.requireReverse(of: receipt)
    return reverse
}

public func undoRename(_ plan: RenamePlan, approved: Bool, within authorizedDirectory: URL) throws -> URL {
    guard approved else { throw MoveError.approvalRequired }
    try plan.transfer.requireSourceAuthorization(at: authorizedDirectory)
    return try renameFile(plan, approved: approved)
}
