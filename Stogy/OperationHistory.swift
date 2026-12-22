import Combine
import Foundation
import StogyCore
import SwiftData

@Model
final class OperationHistoryEntry {
    var completedAt: Date
    var actionKey: String
    var sourcePath: String
    var sourceBaseID: UUID?
    var destinationPath: String?
    var moveUndoData: Data?
    var copyUndoData: Data?
    var renameUndoData: Data?
    var trashUndoData: Data?
    var undoneAt: Date?

    init(
        action: FileCommand.Action, source: URL, destination: URL?,
        moveUndoData: Data? = nil, copyUndoData: Data? = nil, renameUndoData: Data? = nil, trashUndoData: Data? = nil
    ) {
        completedAt = .now
        actionKey = action.rawValue
        sourcePath = source.path
        destinationPath = destination?.path
        self.moveUndoData = moveUndoData
        self.copyUndoData = copyUndoData
        self.renameUndoData = renameUndoData
        self.trashUndoData = trashUndoData
    }

    var action: FileCommand.Action? { FileCommand.Action(rawValue: actionKey) }
    var canUndo: Bool {
        guard undoneAt == nil else { return false }
        switch action {
        case .move: return moveUndoData != nil
        case .copy: return copyUndoData != nil
        case .rename: return renameUndoData != nil
        case .trash: return trashUndoData != nil
        case nil: return false
        }
    }
}

struct HistoryMoveUndo: Codable, Sendable {
    let receipt: MoveReceipt
    let baseID: UUID
}

struct HistoryCopyUndo: Codable, Sendable {
    let receipt: CopyReceipt
    let baseID: UUID
}

enum HistoryUndoReceipt: Sendable {
    case move(HistoryMoveUndo)
    case copy(HistoryCopyUndo)
    case rename(MoveReceipt)
    case trash(TrashReceipt)

    var baseID: UUID? {
        switch self {
        case .move(let stored): stored.baseID
        case .copy(let stored): stored.baseID
        case .rename, .trash: nil
        }
    }
}

struct HistoryUndoPreview {
    enum Operation: Sendable {
        case move(MovePlan)
        case copy(UndoCopyPlan)
        case rename(RenamePlan)
        case trash(RestoreTrashPlan)
    }

    let operation: Operation
    fileprivate let entryID: PersistentIdentifier
    fileprivate let baseID: UUID?
    fileprivate let sourceBaseID: UUID?
}

enum HistoryUndoError: Error {
    case trashAccessRequired(URL)
}

@MainActor
final class OperationHistory: ObservableObject {
    static let shared = OperationHistory(
        fileURL: URL.applicationSupportDirectory.appending(path: "Stogy/History.store")
    )

    @Published private(set) var hasUnrecordedOperations = false

    private let fileURL: URL
    private var container: ModelContainer?
    private let bookmarks: FolderBookmarkStore
    private let defaults: UserDefaults
    private let downloadsAccess: DownloadsAccess
    private var undoInProgress = false
    private let sendToTrash: @Sendable (TrashPlan, Bool) throws -> URL?

    init(
        fileURL: URL, bookmarks: FolderBookmarkStore = .stogy, defaults: UserDefaults = .standard,
        downloadsAccess: DownloadsAccess = .standard,
        sendToTrash: @escaping @Sendable (TrashPlan, Bool) throws -> URL? = StogyCore.trashFile
    ) {
        self.fileURL = fileURL
        self.bookmarks = bookmarks
        self.defaults = defaults
        self.downloadsAccess = downloadsAccess
        self.sendToTrash = sendToTrash
    }

    func open() throws -> ModelContainer {
        if let container { return container }
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let schema = Schema([OperationHistoryEntry.self])
        let configuration = ModelConfiguration(schema: schema, url: fileURL, cloudKitDatabase: .none)
        let loaded = try ModelContainer(for: schema, configurations: [configuration])
        loaded.mainContext.autosaveEnabled = false
        container = loaded
        return loaded
    }

    func record(
        action: FileCommand.Action, source: URL, destination: URL?, undoReceipt: HistoryUndoReceipt? = nil,
        sourceBaseID: UUID? = nil
    ) {
        do {
            let encoder = JSONEncoder()
            let (moveData, copyData, renameData, trashData): (Data?, Data?, Data?, Data?) = switch undoReceipt {
            case .move(let stored): (try encoder.encode(stored), nil, nil, nil)
            case .copy(let stored): (nil, try encoder.encode(stored), nil, nil)
            case .rename(let stored): (nil, nil, try encoder.encode(stored), nil)
            case .trash(let stored): (nil, nil, nil, try encoder.encode(stored))
            case nil: (nil, nil, nil, nil)
            }
            let context = try open().mainContext
            let entry = OperationHistoryEntry(action: action, source: source, destination: destination,
                                              moveUndoData: moveData, copyUndoData: copyData,
                                              renameUndoData: renameData, trashUndoData: trashData)
            entry.sourceBaseID = sourceBaseID
            context.insert(entry)
            do {
                try context.save()
            } catch {
                context.delete(entry)
                throw error
            }
        } catch {
            // The file operation already succeeded. Keep its result and surface the logging failure.
            hasUnrecordedOperations = true
        }
    }

    func prepareUndo(for entry: OperationHistoryEntry) async throws -> HistoryUndoPreview {
        guard entry.canUndo else { throw MoveError.invalidSource }
        let decoder = JSONDecoder()
        let stored: HistoryUndoReceipt
        if entry.action == .move, let data = entry.moveUndoData {
            stored = .move(try decoder.decode(HistoryMoveUndo.self, from: data))
        } else if entry.action == .copy, let data = entry.copyUndoData {
            stored = .copy(try decoder.decode(HistoryCopyUndo.self, from: data))
        } else if entry.action == .rename, let data = entry.renameUndoData {
            stored = .rename(try decoder.decode(MoveReceipt.self, from: data))
        } else if entry.action == .trash, let data = entry.trashUndoData {
            stored = .trash(try decoder.decode(TrashReceipt.self, from: data))
        } else {
            throw MoveError.invalidSource
        }
        let entryID = entry.persistentModelID
        let base = try stored.baseID.map(authorizedBase)
        let origin = try entry.sourceBaseID.map(authorizedBase) ?? downloadsAccess.commandBase
        let operation = try await Task.detached(priority: .userInitiated) { () throws -> HistoryUndoPreview.Operation in
            try Self.withUndoAccess(base, origin: origin) { originalRoot, authorizedRoot in
                switch stored {
                case .move(let move):
                    return .move(try prepareUndoMove(move.receipt, withinSource: authorizedRoot,
                                                     withinDestination: originalRoot))
                case .copy(let copy):
                    return .copy(try prepareUndoCopy(copy.receipt, withinOriginal: originalRoot,
                                                     withinCopy: authorizedRoot))
                case .rename(let receipt):
                    return .rename(try prepareUndoRename(receipt, within: originalRoot))
                case .trash(let receipt):
                    let trashDirectory = receipt.trashed.deletingLastPathComponent()
                    do {
                        return .trash(try prepareRestoreTrash(receipt, withinTrash: trashDirectory,
                                                              withinOriginal: originalRoot))
                    } catch let error as POSIXError where error.code == .EPERM || error.code == .EACCES {
                        throw HistoryUndoError.trashAccessRequired(trashDirectory)
                    }
                }
            }
        }.value
        return HistoryUndoPreview(operation: operation, entryID: entryID, baseID: stored.baseID, sourceBaseID: entry.sourceBaseID)
    }

    func undo(_ preview: HistoryUndoPreview, for entry: OperationHistoryEntry, approved: Bool) async throws {
        guard approved, entry.canUndo, entry.persistentModelID == preview.entryID,
              entry.sourceBaseID == preview.sourceBaseID, !undoInProgress else {
            throw MoveError.approvalRequired
        }
        let context = try open().mainContext
        undoInProgress = true
        defer { undoInProgress = false }
        let base = try preview.baseID.map(authorizedBase)
        let origin = try entry.sourceBaseID.map(authorizedBase) ?? downloadsAccess.commandBase
        let operation = preview.operation
        let sendToTrash = self.sendToTrash
        try await Task.detached(priority: .userInitiated) {
            try Self.withUndoAccess(base, origin: origin) { originalRoot, authorizedRoot in
                switch operation {
                case .move(let move):
                    _ = try undoMove(move, approved: approved, withinSource: authorizedRoot,
                                     withinDestination: originalRoot)
                case .copy(let copy):
                    _ = try undoCopy(copy, approved: approved, withinOriginal: originalRoot,
                                     withinCopy: authorizedRoot, sendToTrash: sendToTrash)
                case .rename(let rename):
                    _ = try undoRename(rename, approved: approved, within: originalRoot)
                case .trash(let restore):
                    _ = try restoreTrashedFile(restore, approved: approved,
                                               withinTrash: restore.source.deletingLastPathComponent(),
                                               withinOriginal: originalRoot)
                }
            }
        }.value
        entry.undoneAt = .now
        do {
            try context.save()
        } catch {
            hasUnrecordedOperations = true
        }
    }

    private nonisolated static func withUndoAccess<Result>(
        _ base: FolderBase?, origin: FolderBase, _ work: (URL, URL) throws -> Result
    ) throws -> Result {
        try origin.withAccess { root in
            guard let base else { return try work(root, root) }
            return try base.withAccess { try work(root, $0) }
        }
    }

    private func authorizedBase(_ id: UUID) throws -> FolderBase {
        if id == DownloadsAccess.id { return downloadsAccess.commandBase }
        let bases = try FolderBase.loadRegistered(from: defaults, bookmarks: bookmarks)
        guard let base = bases.first(where: { $0.id == id }), base.allowsWriting else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return base
    }
}
