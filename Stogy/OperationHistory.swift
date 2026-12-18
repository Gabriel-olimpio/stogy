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

    init(action: FileCommand.Action, source: URL, destination: URL?) {
        completedAt = .now
        actionKey = action.rawValue
        sourcePath = source.path
        destinationPath = destination?.path
    }

    var action: FileCommand.Action? { FileCommand.Action(rawValue: actionKey) }
}

@MainActor
final class OperationHistory: ObservableObject {
    static let shared = OperationHistory(
        fileURL: URL.applicationSupportDirectory.appending(path: "Stogy/History.store")
    )

    @Published private(set) var hasUnrecordedOperations = false

    private let fileURL: URL
    private var container: ModelContainer?

    init(fileURL: URL) {
        self.fileURL = fileURL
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

    func record(action: FileCommand.Action, source: URL, destination: URL?) {
        do {
            let context = try open().mainContext
            context.insert(OperationHistoryEntry(action: action, source: source, destination: destination))
            do {
                try context.save()
            } catch {
                context.rollback()
                throw error
            }
        } catch {
            // The file operation already succeeded. Keep its result and surface the logging failure.
            hasUnrecordedOperations = true
        }
    }
}
