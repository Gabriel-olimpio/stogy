import Foundation

/// A trailing run of # marks gives the minimum width, never a truncation limit.
public struct NumberedRenameRule: Equatable, Sendable {
    private let prefix: String
    private let width: Int

    init(_ pattern: String) throws {
        guard let first = pattern.firstIndex(of: "#"),
              pattern[first...].allSatisfy({ $0 == "#" }),
              !pattern[..<first].trimmingCharacters(in: .whitespaces).isEmpty,
              !pattern.hasPrefix("."), !pattern.contains(":"), !pattern.contains(",") else {
            throw FileCommand.ParseError.invalidSyntax
        }
        prefix = String(pattern[..<first])
        width = pattern[first...].count
    }

    public func name(for source: URL, at index: Int) -> String {
        let number = String(index + 1)
        let padding = String(repeating: "0", count: max(0, width - number.count))
        let ext = source.pathExtension
        return prefix + padding + number + (ext.isEmpty ? "" : "." + ext)
    }
}

public struct RenamePlan: Sendable {
    fileprivate let transfer: FileTransferPlan

    public var source: URL { transfer.source }
    public var destination: URL { transfer.destination }

    public func revalidate(within directory: URL) throws {
        try transfer.requireSourceAuthorization(at: directory)
        try transfer.withRevalidatedDirectories { _ in }
    }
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
