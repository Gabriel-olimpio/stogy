import AppKit
import StogyCore
import SwiftData

@main
struct OperationHistorySmoke {
    @MainActor
    static func main() async throws {
        let files = FileManager.default
        // Keep the bookmark path free of the /var alias for the temporary directory.
        let temporary = files.homeDirectoryForCurrentUser
            .appending(path: "StogyHistorySmoke-\(UUID())", directoryHint: .isDirectory)
        try files.createDirectory(at: temporary, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: temporary) }
        guard let canonical = realpath(temporary.path, nil) else { throw POSIXError(.ENOENT) }
        defer { free(canonical) }
        let root = URL(fileURLWithPath: String(cString: canonical), isDirectory: true)
        let downloads = root.appending(path: "Downloads", directoryHint: .isDirectory)
        let destination = root.appending(path: "Destino", directoryHint: .isDirectory)
        let simulatedTrash = root.appending(path: "Lixo simulado", directoryHint: .isDirectory)
        for directory in [downloads, destination, simulatedTrash] {
            try files.createDirectory(at: directory, withIntermediateDirectories: false)
        }
        let contents = Data("arquivo fictício".utf8)
        for name in ["mover.txt", "copiar.txt", "renomear.txt", "descartar.txt", "falha.txt"] {
            try contents.write(to: downloads.appending(path: name))
        }

        let storeURL = root.appending(path: "History.store")
        let suite = "dev.stogy.history-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let bookmarks = FolderBookmarkStore(directory: root.appending(path: "Bookmarks"))
        let grants = FolderBookmarkStore(directory: root.appending(path: "SourceAccess"))
        let access = DownloadsAccess(directory: downloads, bookmarks: grants)
        try access.authorize(downloads)
        let grantID = try grants.savedFolders().first!.id
        let simulateTrash: @Sendable (TrashPlan, Bool) throws -> TrashResult = { plan, approved in
            try trashFileRecordingReceipt(plan, approved: approved) { staged in
                let target = simulatedTrash.appending(path: staged.lastPathComponent)
                try FileManager.default.moveItem(at: staged, to: target)
                return target
            }
        }
        let simulateUndoCopy: @Sendable (TrashPlan, Bool) throws -> URL? = { plan, approved in
            try simulateTrash(plan, approved).destination
        }
        let history = OperationHistory(fileURL: storeURL, bookmarks: bookmarks, defaults: defaults,
                                       downloadsAccess: access, sendToTrash: simulateUndoCopy)
        let picker = FolderPicker(defaults: defaults, bookmarks: bookmarks, downloadsAccess: access,
                                  history: history, sendToTrash: simulateTrash)
        picker.register(destination, replacing: nil)
        precondition(picker.settingsError == nil)
        await wait(picker, "destino cadastrado") { !picker.loading }

        let context = try history.open().mainContext
        func entries() throws -> [OperationHistoryEntry] {
            try context.fetch(FetchDescriptor(sortBy: [SortDescriptor(\OperationHistoryEntry.completedAt, order: .reverse)]))
        }

        picker.screen = .destinations
        picker.resolveCommand(#"renomeie "renomear.txt" para "renomeado.txt""#)
        await wait(picker, "prévia de renomeação") { if case .ready = picker.transferReview { return true }; return false }
        try check(entries().isEmpty)
        picker.cancelReview()
        picker.confirmReview()
        try check(entries().isEmpty)

        picker.resolveCommand("renomeie falha.txt para bloqueado.txt")
        await wait(picker, "prévia antes da revogação") { if case .ready = picker.transferReview { return true }; return false }
        try grants.remove(grantID)
        picker.confirmReview()
        await wait(picker, "revogação de Downloads") { if case .failed = picker.transferReview { return true }; return false }
        try check(entries().isEmpty && Data(contentsOf: downloads.appending(path: "falha.txt")) == contents)
        precondition(!files.fileExists(atPath: downloads.appending(path: "bloqueado.txt").path))
        picker.cancelReview()
        try access.authorize(downloads)

        let occupied = downloads.appending(path: "ocupado.txt")
        picker.resolveCommand(#"renomeie "falha.txt" para "ocupado.txt""#)
        await wait(picker, "prévia antes da colisão") { if case .ready = picker.transferReview { return true }; return false }
        let otherContents = Data("outro arquivo fictício".utf8)
        try otherContents.write(to: occupied, options: .withoutOverwriting)
        picker.confirmReview()
        await wait(picker, "colisão de nome após a prévia") { if case .failed = picker.transferReview { return true }; return false }
        try check(entries().isEmpty)
        try check(Data(contentsOf: occupied) == otherContents)
        try check(Data(contentsOf: downloads.appending(path: "falha.txt")) == contents)
        picker.cancelReview()

        let cases: [(String, FileCommand.Action, URL, URL)] = [
            (#"mova "mover.txt" para "Destino""#, .move, downloads.appending(path: "mover.txt"), destination.appending(path: "mover.txt")),
            (#"copie "copiar.txt" para "Destino""#, .copy, downloads.appending(path: "copiar.txt"), destination.appending(path: "copiar.txt")),
            (#"renomeie "renomear.txt" para "renomeado.txt""#, .rename, downloads.appending(path: "renomear.txt"), downloads.appending(path: "renomeado.txt")),
            (#"envie "descartar.txt" ao Lixo"#, .trash, downloads.appending(path: "descartar.txt"), simulatedTrash.appending(path: "descartar.txt")),
        ]
        for (index, item) in cases.enumerated() {
            let (command, action, source, target) = item
            picker.resolveCommand(command)
            await wait(picker, "prévia de \(action)") { if case .ready = picker.transferReview { return true }; return false }
            try check(entries().count == index)
            if action == .trash {
                picker.confirmReview()
                try check(entries().count == index)
            }
            picker.confirmReview(destructive: action == .trash)
            picker.confirmReview(destructive: action == .trash)
            await wait(picker, "resultado de \(action)") { if case .completed = picker.transferReview { return true }; return false }
            let records = try entries()
            precondition(records.count == index + 1)
            let latest = records[0]
            precondition(latest.action == action && latest.sourcePath == source.path && latest.destinationPath == target.path)
            precondition(latest.canUndo)
            try check(Data(contentsOf: target) == contents)
            precondition(files.fileExists(atPath: source.path) == (action == .copy))
            picker.cancelReview()
        }

        let reopenedHistory = OperationHistory(fileURL: storeURL, bookmarks: bookmarks, defaults: defaults,
                                               downloadsAccess: access, sendToTrash: simulateUndoCopy)
        let reopened = try reopenedHistory.open()
        let persisted = try reopened.mainContext.fetch(
            FetchDescriptor(sortBy: [SortDescriptor(\OperationHistoryEntry.completedAt, order: .reverse)])
        )
        precondition(persisted.compactMap(\.action) == [.trash, .rename, .copy, .move])
        precondition(!history.hasUnrecordedOperations)
        let blockedStore = OperationHistory(fileURL: downloads.appending(path: "ocupado.txt/History.store"))
        blockedStore.record(action: .rename, source: downloads.appending(path: "falha.txt"), destination: nil)
        precondition(blockedStore.hasUnrecordedOperations)
        try check(entries().count == cases.count)
        let moved = persisted[3]
        let source = destination.appending(path: "mover.txt")
        let target = downloads.appending(path: "mover.txt")
        let preview = try await reopenedHistory.prepareUndo(for: moved)
        guard case .move(let reverse) = preview.operation else { preconditionFailure("Prévia de movimento esperada.") }
        precondition(reverse.source == source && reverse.destination == target)
        do {
            try await reopenedHistory.undo(preview, for: moved, approved: false)
            preconditionFailure("Desfazer executou sem confirmação.")
        } catch MoveError.approvalRequired {
        }
        precondition(files.fileExists(atPath: source.path) && !files.fileExists(atPath: target.path))
        try grants.remove(grantID)
        do {
            try await reopenedHistory.undo(preview, for: moved, approved: true)
            preconditionFailure("Desfazer executou sem autorização para Downloads.")
        } catch DownloadsAccess.Failure.unavailable {}
        precondition(moved.canUndo && !files.fileExists(atPath: target.path))
        try access.authorize(downloads)
        let baseID = picker.bases[0].id
        try bookmarks.remove(baseID)
        do {
            try await reopenedHistory.undo(preview, for: moved, approved: true)
            preconditionFailure("Desfazer executou com o acesso revogado.")
        } catch let error as CocoaError where error.code == .fileWriteNoPermission {
        }
        precondition(moved.canUndo && !files.fileExists(atPath: target.path))
        try bookmarks.save(destination, as: baseID)
        try await reopenedHistory.undo(preview, for: moved, approved: true)
        try check(Data(contentsOf: target) == contents)
        precondition(!files.fileExists(atPath: source.path) && moved.undoneAt != nil)
        precondition(!moved.canUndo)
        do {
            try await reopenedHistory.undo(preview, for: moved, approved: true)
            preconditionFailure("A movimentação foi desfeita duas vezes.")
        } catch MoveError.approvalRequired {
        }
        let copied = persisted[2]
        let original = downloads.appending(path: "copiar.txt")
        let duplicate = destination.appending(path: "copiar.txt")
        let copyPreview = try await reopenedHistory.prepareUndo(for: copied)
        guard case .copy(let reverseCopy) = copyPreview.operation else { preconditionFailure("Prévia de cópia esperada.") }
        precondition(reverseCopy.original.path == original.path && reverseCopy.copy.path == duplicate.path)
        do {
            try await reopenedHistory.undo(copyPreview, for: copied, approved: false)
            preconditionFailure("Desfazer cópia executou sem confirmação.")
        } catch MoveError.approvalRequired {
        }
        precondition(files.fileExists(atPath: original.path) && files.fileExists(atPath: duplicate.path))
        try await reopenedHistory.undo(copyPreview, for: copied, approved: true)
        precondition(!files.fileExists(atPath: duplicate.path) && copied.undoneAt != nil && !copied.canUndo)
        try check(Data(contentsOf: original) == contents)
        try check(Data(contentsOf: simulatedTrash.appending(path: "copiar.txt")) == contents)
        let renamed = persisted[1]
        let originalName = downloads.appending(path: "renomear.txt")
        let currentName = downloads.appending(path: "renomeado.txt")
        let renamePreview = try await reopenedHistory.prepareUndo(for: renamed)
        guard case .rename(let reverseRename) = renamePreview.operation else {
            preconditionFailure("Prévia de renomeação esperada.")
        }
        precondition(reverseRename.source.path == currentName.path && reverseRename.destination.path == originalName.path)
        do {
            try await reopenedHistory.undo(renamePreview, for: renamed, approved: false)
            preconditionFailure("Desfazer renomeação executou sem confirmação.")
        } catch MoveError.approvalRequired {
        }
        try otherContents.write(to: originalName, options: .withoutOverwriting)
        do {
            try await reopenedHistory.undo(renamePreview, for: renamed, approved: true)
            preconditionFailure("Desfazer renomeação sobrescreveu o nome original.")
        } catch MoveError.destinationOccupied {
        }
        precondition(renamed.canUndo && renamed.undoneAt == nil)
        try check(Data(contentsOf: originalName) == otherContents)
        try check(Data(contentsOf: currentName) == contents)
        try files.removeItem(at: originalName)
        let renewedPreview = try await reopenedHistory.prepareUndo(for: renamed)
        try await reopenedHistory.undo(renewedPreview, for: renamed, approved: true)
        try check(Data(contentsOf: originalName) == contents)
        precondition(!files.fileExists(atPath: currentName.path) && renamed.undoneAt != nil && !renamed.canUndo)
        let discarded = persisted[0]
        let discardedURL = simulatedTrash.appending(path: "descartar.txt")
        let originalURL = downloads.appending(path: "descartar.txt")
        let restorePreview = try await reopenedHistory.prepareUndo(for: discarded)
        guard case .trash(let restore) = restorePreview.operation else {
            preconditionFailure("Prévia de restauração esperada.")
        }
        precondition(restore.source.path == discardedURL.path && restore.destination.path == originalURL.path)
        do {
            try await reopenedHistory.undo(restorePreview, for: discarded, approved: false)
            preconditionFailure("Restauração executou sem confirmação.")
        } catch MoveError.approvalRequired {
        }
        try otherContents.write(to: originalURL, options: .withoutOverwriting)
        do {
            try await reopenedHistory.undo(restorePreview, for: discarded, approved: true)
            preconditionFailure("Restauração sobrescreveu o caminho original.")
        } catch MoveError.destinationOccupied {
        }
        precondition(discarded.canUndo && discarded.undoneAt == nil)
        try check(Data(contentsOf: originalURL) == otherContents)
        try check(Data(contentsOf: discardedURL) == contents)
        try files.removeItem(at: originalURL)
        let renewedRestore = try await reopenedHistory.prepareUndo(for: discarded)
        try await reopenedHistory.undo(renewedRestore, for: discarded, approved: true)
        try check(Data(contentsOf: originalURL) == contents)
        precondition(!files.fileExists(atPath: discardedURL.path) && discarded.undoneAt != nil && !discarded.canUndo)
        let reloaded = try OperationHistory(fileURL: storeURL).open()
        let finalEntries = try reloaded.mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
        precondition(finalEntries.count == cases.count && finalEntries.first { $0.action == .move }?.undoneAt != nil)
        precondition(finalEntries.first { $0.action == .copy }?.undoneAt != nil)
        precondition(finalEntries.first { $0.action == .rename }?.undoneAt != nil)
        precondition(finalEntries.first { $0.action == .trash }?.undoneAt != nil)
        print("Histórico local: quatro ações, ordem, persistência, cancelamento, colisão, falha de gravação e desfazer movimentação, cópia, renomeação e envio ao Lixo após reabertura, com Lixo simulado.")
        // Run the four actions without a Downloads grant, under an authorized parent.
        try access.revoke()
        let parent = root.appending(path: "Estudos", directoryHint: .isDirectory)
        let origin = parent.appending(path: "Faculdade", directoryHint: .isDirectory)
        let empty = origin.appending(path: "Vazia")
        try files.createDirectory(at: empty, withIntermediateDirectories: true)
        picker.register([parent])
        await wait(picker, "cadastro da origem") { !picker.loading }
        let sourceID = picker.bases.first { $0.path == parent.path }!.id
        let commands: [(String, FileCommand.Action, String, URL)] = [
            ("mova plano.pdf de Faculdade para Destino", .move, "plano.pdf", destination.appending(path: "plano.pdf")),
            ("copy Notes.txt from Faculdade to Destino", .copy, "Notes.txt", destination.appending(path: "Notes.txt")),
            ("renomeie Aula.pdf da pasta Faculdade para Aula final.pdf", .rename, "Aula.pdf", origin.appending(path: "Aula final.pdf")),
            ("send Temp.txt from Faculdade to Trash", .trash, "Temp.txt", simulatedTrash.appending(path: "Temp.txt"))
        ]
        for (_, _, name, _) in commands {
            try contents.write(to: origin.appending(path: name))
        }
        for command in ["mova plano.pdf de Faculdade para Faculdade", "copy Notes.txt from Vazia to Destino",
                        "envie Temp.txt de Estudos ao Lixo", "renomeie Aula.pdf para Sem origem.pdf"] {
            picker.resolveCommand(command)
            await wait(picker, command) { if case .failed = picker.transferReview { return true }; return false }
            picker.cancelReview()
        }
        picker.resolveCommand(commands[0].0)
        await wait(picker, "prévia com origem cadastrada") { if case .ready = picker.transferReview { return true }; return false }
        try bookmarks.remove(sourceID)
        picker.confirmReview()
        await wait(picker, "origem revogada antes da confirmação") { if case .failed = picker.transferReview { return true }; return false }
        precondition(!files.fileExists(atPath: commands[0].3.path))
        picker.cancelReview()
        try bookmarks.save(parent, as: sourceID)

        for (text, action, name, target) in commands {
            let source = origin.appending(path: name)
            picker.resolveCommand(text)
            await wait(picker, text) { if case .ready = picker.transferReview { return true }; return false }
            guard case .ready(let plan, let grant) = picker.transferReview else { fatalError(text) }
            precondition(grant == sourceID && plan.action == action && plan.paths.source.path == source.path)
            precondition(plan.paths.destination?.path == (action == .trash ? nil : target.path))
            precondition(!files.fileExists(atPath: target.path))
            if action == .trash {
                picker.confirmReview()
                guard case .ready = picker.transferReview else { fatalError("Lixo sem confirmação destrutiva") }
            }
            picker.confirmReview(destructive: action == .trash)
            await wait(picker, text) { if case .completed = picker.transferReview { return true }; return false }
            try check(Data(contentsOf: target) == contents)
            precondition(files.fileExists(atPath: source.path) == (action == .copy))
            picker.cancelReview()
        }

        let restored = OperationHistory(fileURL: storeURL, bookmarks: bookmarks, defaults: defaults,
                                        downloadsAccess: access, sendToTrash: simulateUndoCopy)
        let records = try restored.open().mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
            .filter { $0.sourceBaseID == sourceID }
        precondition(records.count == 4 && records.allSatisfy(\.canUndo))
        for entry in records {
            let preview = try await restored.prepareUndo(for: entry)
            if entry.action == .move {
                try bookmarks.remove(sourceID)
                do {
                    try await restored.undo(preview, for: entry, approved: true)
                    preconditionFailure("Desfazer aceitou origem revogada")
                } catch let error as CocoaError where error.code == .fileWriteNoPermission {}
                precondition(entry.canUndo && !files.fileExists(atPath: entry.sourcePath))
                try bookmarks.save(parent, as: sourceID)
            }
            try await restored.undo(preview, for: entry, approved: true)
            try check(Data(contentsOf: URL(fileURLWithPath: entry.sourcePath)) == contents)
            precondition(!files.fileExists(atPath: entry.destinationPath!) && !entry.canUndo)
        }
        print("OPS-01: quatro ações e desfazer após reabertura sem Downloads, revogação, mesma pasta e busca direta OK.")

    }

    static func check(_ condition: Bool, file: StaticString = #fileID, line: UInt = #line) {
        precondition(condition, file: file, line: line)
    }

    @MainActor
    static func wait(_ picker: FolderPicker, _ description: String, until condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition() && .now < deadline { try? await Task.sleep(for: .milliseconds(15)) }
        precondition(condition(), "Estado não atingido: \(description). \(String(describing: picker.transferReview))")
    }
}
