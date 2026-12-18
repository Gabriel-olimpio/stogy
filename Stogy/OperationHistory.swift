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
    var undoneAt: Date?

    init(action: FileCommand.Action, source: URL, destination: URL?, moveUndoData: Data? = nil) {
        completedAt = .now
        actionKey = action.rawValue
        sourcePath = source.path
        destinationPath = destination?.path
        self.moveUndoData = moveUndoData
    }

    var action: FileCommand.Action? { FileCommand.Action(rawValue: actionKey) }
    var canUndoMove: Bool { action == .move && undoneAt == nil && moveUndoData != nil }
}

struct HistoryMoveUndo: Codable, Sendable {
    let receipt: MoveReceipt
    let baseID: UUID
}

struct HistoryUndoPreview {
    let move: MovePlan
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

    init(
        fileURL: URL, bookmarks: FolderBookmarkStore = .stogy, defaults: UserDefaults = .standard,
        downloadsDirectory: URL? = nil
    ) {
        self.fileURL = fileURL
        self.bookmarks = bookmarks
        self.defaults = defaults
        self.downloadsDirectory = downloadsDirectory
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
        action: FileCommand.Action, source: URL, destination: URL?, moveUndo: HistoryMoveUndo? = nil
    ) {
        do {
            let data = try moveUndo.map { try JSONEncoder().encode($0) }
            let context = try open().mainContext
            let entry = OperationHistoryEntry(action: action, source: source, destination: destination, moveUndoData: data)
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
        guard entry.canUndoMove, let data = entry.moveUndoData else { throw MoveError.invalidSource }
        let stored = try JSONDecoder().decode(HistoryMoveUndo.self, from: data)
        let entryID = entry.persistentModelID
        let base = try authorizedBase(stored.baseID)
        let downloadsDirectory = self.downloadsDirectory
        let move = try await Task.detached(priority: .userInitiated) {
            try base.withAccess { sourceRoot in
                try prepareUndoMove(stored.receipt, withinSource: sourceRoot,
                                    withinDestination: Download.directory(downloadsDirectory))
            }
        }.value
        return HistoryUndoPreview(move: move, entryID: entryID, baseID: stored.baseID)
    }

    func undo(_ preview: HistoryUndoPreview, for entry: OperationHistoryEntry, approved: Bool) async throws {
        guard approved, entry.canUndoMove, entry.persistentModelID == preview.entryID, !undoInProgress else {
            throw MoveError.approvalRequired
        }
        let context = try open().mainContext
        undoInProgress = true
        defer { undoInProgress = false }
        let base = try authorizedBase(preview.baseID)
        let downloadsDirectory = self.downloadsDirectory
        let move = preview.move
        _ = try await Task.detached(priority: .userInitiated) {
            try base.withAccess { sourceRoot in
                try undoMove(move, approved: approved, withinSource: sourceRoot,
                             withinDestination: Download.directory(downloadsDirectory))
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
