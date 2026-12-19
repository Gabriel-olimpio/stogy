import Combine
import Foundation
import StogyCore
import SwiftData

@Model
final class OperationHistoryEntry {
    var completedAt: Date
    var actionKey: String
    var sourcePath: String
    var destinationPath: String?
    var moveUndoData: Data?
    var copyUndoData: Data?
    var undoneAt: Date?

    init(
        action: FileCommand.Action, source: URL, destination: URL?, moveUndoData: Data? = nil, copyUndoData: Data? = nil
    ) {
        completedAt = .now
        actionKey = action.rawValue
        sourcePath = source.path
        destinationPath = destination?.path
        self.moveUndoData = moveUndoData
        self.copyUndoData = copyUndoData
    }

    var action: FileCommand.Action? { FileCommand.Action(rawValue: actionKey) }
    var canUndo: Bool {
        guard undoneAt == nil else { return false }
        return (action == .move && moveUndoData != nil) || (action == .copy && copyUndoData != nil)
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

    var baseID: UUID {
        switch self {
        case .move(let stored): stored.baseID
        case .copy(let stored): stored.baseID
        }
    }
}

struct HistoryUndoPreview {
    enum Operation: Sendable {
        case move(MovePlan)
        case copy(UndoCopyPlan)
    }

    let operation: Operation
    fileprivate let entryID: PersistentIdentifier
    fileprivate let baseID: UUID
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
    private let downloadsDirectory: URL?
    private var undoInProgress = false
    private let sendToTrash: @Sendable (TrashPlan, Bool) throws -> URL?

    init(
        fileURL: URL, bookmarks: FolderBookmarkStore = .stogy, defaults: UserDefaults = .standard,
        downloadsDirectory: URL? = nil,
        sendToTrash: @escaping @Sendable (TrashPlan, Bool) throws -> URL? = StogyCore.trashFile
    ) {
        self.fileURL = fileURL
        self.bookmarks = bookmarks
        self.defaults = defaults
        self.downloadsDirectory = downloadsDirectory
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
        action: FileCommand.Action, source: URL, destination: URL?, undoReceipt: HistoryUndoReceipt? = nil
    ) {
        do {
            let encoder = JSONEncoder()
            let (moveData, copyData): (Data?, Data?) = switch undoReceipt {
            case .move(let stored): (try encoder.encode(stored), nil)
            case .copy(let stored): (nil, try encoder.encode(stored))
            case nil: (nil, nil)
            }
            let context = try open().mainContext
            let entry = OperationHistoryEntry(action: action, source: source, destination: destination,
                                              moveUndoData: moveData, copyUndoData: copyData)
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
        } else {
            throw MoveError.invalidSource
        }
        let entryID = entry.persistentModelID
        let base = try authorizedBase(stored.baseID)
        let downloadsDirectory = self.downloadsDirectory
        let operation = try await Task.detached(priority: .userInitiated) {
            try base.withAccess { authorizedRoot -> HistoryUndoPreview.Operation in
                let downloads = try Download.directory(downloadsDirectory)
                switch stored {
                case .move(let move):
                    return .move(try prepareUndoMove(move.receipt, withinSource: authorizedRoot,
                                                     withinDestination: downloads))
                case .copy(let copy):
                    return .copy(try prepareUndoCopy(copy.receipt, withinOriginal: downloads,
                                                     withinCopy: authorizedRoot))
                }
            }
        }.value
        return HistoryUndoPreview(operation: operation, entryID: entryID, baseID: stored.baseID)
    }

    func undo(_ preview: HistoryUndoPreview, for entry: OperationHistoryEntry, approved: Bool) async throws {
        guard approved, entry.canUndo, entry.persistentModelID == preview.entryID, !undoInProgress else {
            throw MoveError.approvalRequired
        }
        let context = try open().mainContext
        undoInProgress = true
        defer { undoInProgress = false }
        let base = try authorizedBase(preview.baseID)
        let downloadsDirectory = self.downloadsDirectory
        let operation = preview.operation
        let sendToTrash = self.sendToTrash
        try await Task.detached(priority: .userInitiated) {
            try base.withAccess { authorizedRoot in
                let downloads = try Download.directory(downloadsDirectory)
                switch operation {
                case .move(let move):
                    _ = try undoMove(move, approved: approved, withinSource: authorizedRoot,
                                     withinDestination: downloads)
                case .copy(let copy):
                    _ = try undoCopy(copy, approved: approved, withinOriginal: downloads,
                                     withinCopy: authorizedRoot, sendToTrash: sendToTrash)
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

    private func authorizedBase(_ id: UUID) throws -> FolderBase {
        let bases = try FolderBase.loadRegistered(from: defaults, bookmarks: bookmarks)
        guard let base = bases.first(where: { $0.id == id }), base.allowsWriting else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return base
    }
}
