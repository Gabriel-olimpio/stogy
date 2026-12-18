import Foundation

struct RenamePlan {
    fileprivate let transfer: FileTransferPlan

    var source: URL { transfer.source }
    var destination: URL { transfer.destination }
}

/// Prepares a name change within the source directory.
func prepareRename(from source: URL, toName newName: String, within authorizedDirectory: URL) throws -> RenamePlan {
    RenamePlan(transfer: try FileTransferPlan(
        from: source,
        into: source.deletingLastPathComponent(),
        within: authorizedDirectory,
        newName: newName
    ))
}

func renameFile(_ plan: RenamePlan, approved: Bool) throws -> URL {
    try plan.transfer.renameAfterApproval(approved)
}
