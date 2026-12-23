import AppKit
import Combine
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

        try await checkBatches(picker, history: history, bookmarks: bookmarks, sourceID: sourceID,
                               parent: parent, origin: origin, destination: destination)
        try await checkRecency(picker, history: history, origin: empty, destination: destination)
        try await checkAllDirectFiles(picker, history: history, parent: parent, destination: destination)
        try await checkFileType(picker, history: history, parent: parent)
        try await checkBatchRename(picker, history: history, parent: parent, bookmarks: bookmarks, sourceID: sourceID)
        try await checkBatchTrash(picker, history: history, parent: parent, bookmarks: bookmarks,
                                  sourceID: sourceID, simulatedTrash: simulatedTrash)
    }

    @MainActor
    static func checkBatchTrash(
        _ picker: FolderPicker, history: OperationHistory, parent: URL, bookmarks: FolderBookmarkStore,
        sourceID: UUID, simulatedTrash: URL
    ) async throws {
        let files = FileManager.default
        let origin = parent.appending(path: "Descartes")
        let nested = origin.appending(path: "Interna")
        try files.createDirectory(at: nested, withIntermediateDirectories: true)
        let hidden = origin.appending(path: ".oculto.pdf")
        let child = nested.appending(path: "Dentro.pdf")
        let link = origin.appending(path: "Atalho.pdf")
        let later = origin.appending(path: "Posterior.pdf")
        let contents = Data("fictício".utf8)
        try contents.write(to: hidden)
        try contents.write(to: child)
        try files.createSymbolicLink(at: link, withDestinationURL: child)
        let names = ["Lote-A.pdf", "Lote-B.pdf", "Lote-C.pdf", "Lote-D.pdf"]
        let sources = names.map { origin.appending(path: $0) }
        let targets = names.map { simulatedTrash.appending(path: $0) }
        let command = "envie Lote-A.pdf, Lote-B.pdf, Lote-C.pdf e Lote-D.pdf de Descartes ao Lixo"
        func records() throws -> [OperationHistoryEntry] {
            try history.open().mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
                .filter { $0.sourcePath.hasPrefix(origin.path + "/") }
        }
        func preview(_ text: String) async {
            picker.cancelReview()
            picker.resolveCommand(text)
            await wait(picker, text) { if case .batchReady = picker.transferReview { return true }; return false }
            guard case .batchReady(let plans, let id, _) = picker.transferReview else { fatalError("Sem lote") }
            precondition(id == sourceID && plans.count == sources.count)
            precondition(plans.allSatisfy { $0.action == .trash && $0.paths.destination == nil })
            let paths = plans.map { $0.paths.source.path }
            precondition(Set(paths) == Set(sources.map(\.path)))
            if text == command { precondition(paths == sources.map(\.path)) }
        }
        func blocked(_ reason: String) async throws {
            await wait(picker, reason) { if case .failed = picker.transferReview { return true }; return false }
            precondition(targets.allSatisfy { !files.fileExists(atPath: $0.path) })
            try check(records().isEmpty)
        }
        picker.cancelReview()
        picker.resolveCommand("apague todos os arquivos da pasta Descartes")
        try await blocked("apenas subpasta, oculto e link")
        for file in sources { try contents.write(to: file) }
        await preview("delete all files from Descartes")
        picker.confirmReview()
        precondition(!picker.moving)
        picker.cancelReview()
        picker.confirmReview(destructive: true)
        precondition(!picker.moving && sources.allSatisfy { files.fileExists(atPath: $0.path) })
        for request in ["delete Lote-A.pdf and Ausente.pdf from Descartes",
                        "envie Lote-A e Lote-A.pdf de Descartes ao Lixo"] {
            picker.cancelReview()
            picker.resolveCommand(request)
            try await blocked(request)
        }
        await preview(command)
        let changed = Data("outro arquivo".utf8)
        try changed.write(to: sources[3], options: .atomic)
        picker.confirmReview(destructive: true)
        try await blocked("última origem trocada após prévia")
        try check(Data(contentsOf: sources[3]) == changed)
        await preview(command)
        try bookmarks.remove(sourceID)
        picker.confirmReview(destructive: true)
        try await blocked("acesso revogado antes de enviar")
        try bookmarks.save(parent, as: sourceID)

        await preview(command)
        try contents.write(to: later)
        // The simulated Trash refuses B. Replace C after preflight to exercise per-item checks.
        try changed.write(to: targets[1], options: .withoutOverwriting)
        let subscription = picker.$transferReview.sink { review in
            if case .batchProgress(.trash, 1, _) = review {
                do { try changed.write(to: sources[2], options: .atomic) }
                catch { preconditionFailure("Falha ao simular troca: \(error)") }
            }
        }
        picker.confirmReview(destructive: true)
        picker.confirmReview(destructive: true)
        await wait(picker, "resultado parcial do Lixo") { picker.hasResult }
        subscription.cancel()
        guard case .batchCompleted(let plans, let failures) = picker.transferReview else { fatalError("Sem resultado") }
        precondition(plans.count == 4 && Set(failures.keys) == [sources[1], sources[2]])
        try check(Data(contentsOf: targets[1]) == changed && Data(contentsOf: sources[1]) == contents)
        try check(Data(contentsOf: sources[2]) == changed && !files.fileExists(atPath: targets[2].path))
        for file in [child, hidden, later] { try check(Data(contentsOf: file) == contents) }
        try check(files.destinationOfSymbolicLink(atPath: link.path) == child.path)
        let entries = try records()
        precondition(entries.count == 2 && entries.allSatisfy { $0.action == .trash && $0.canUndo && $0.sourceBaseID == sourceID })
        precondition(Set(entries.map(\.sourcePath)) == [sources[0].path, sources[3].path])
        for entry in entries {
            let restore = try await history.prepareUndo(for: entry)
            try await history.undo(restore, for: entry, approved: true)
            precondition(!entry.canUndo && !files.fileExists(atPath: entry.destinationPath!))
        }
        try check(Data(contentsOf: sources[0]) == contents && Data(contentsOf: sources[3]) == changed)
        print("T28: seleção direta, vazio, ausência, duplicidade, cancelamento, troca, revogação, falha parcial 2/4 e restauração OK.")
    }

    @MainActor
    static func checkBatchRename(
        _ picker: FolderPicker, history: OperationHistory, parent: URL, bookmarks: FolderBookmarkStore, sourceID: UUID
    ) async throws {
        let files = FileManager.default
        let origin = parent.appending(path: "Semestre")
        try files.createDirectory(at: origin, withIntermediateDirectories: false)
        let sources = ["B.final.PDF", "A.txt", "Notas"].map { origin.appending(path: $0) }
        let targets = ["Aula-01.PDF", "Aula-02.txt", "Aula-03"].map { origin.appending(path: $0) }
        for file in sources { try Data(file.lastPathComponent.utf8).write(to: file) }
        let command = "renomeie B.final.PDF, A.txt e Notas de Semestre para Aula-##"
        let outsider = Data("ocupado".utf8)
        func entries() throws -> [OperationHistoryEntry] {
            try history.open().mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
                .filter { $0.sourcePath.hasPrefix(origin.path + "/") }
        }
        func preview() async {
            picker.cancelReview()
            picker.resolveCommand(command)
            await wait(picker, command) { if case .batchReady = picker.transferReview { return true }; return false }
            guard case .batchReady(let plans, let id, .named) = picker.transferReview else { fatalError("Sem lote") }
            precondition(id == sourceID && plans.map { $0.paths.source.path } == sources.map(\.path))
            precondition(plans.compactMap { $0.paths.destination?.path } == targets.map(\.path))
        }
        func blocked(_ label: String) async throws {
            await wait(picker, label) { if case .failed = picker.transferReview { return true }; return false }
            precondition(sources.allSatisfy { files.fileExists(atPath: $0.path) })
            precondition(!files.fileExists(atPath: targets[0].path))
            try check(entries().isEmpty)
        }
        picker.cancelReview()
        try outsider.write(to: targets[1])
        picker.resolveCommand(command)
        try await blocked("nome ocupado antes da prévia")
        try check(Data(contentsOf: targets[1]) == outsider)
        try files.removeItem(at: targets[1])
        await preview()
        try outsider.write(to: targets[1])
        picker.confirmReview()
        try await blocked("nome ocupado após prévia")
        try check(Data(contentsOf: targets[1]) == outsider)
        try files.removeItem(at: targets[1])
        await preview()
        try Data("substituído".utf8).write(to: sources[2], options: .atomic)
        picker.confirmReview()
        try await blocked("última origem substituída")
        await preview()
        try bookmarks.remove(sourceID)
        picker.confirmReview()
        try await blocked("permissão revogada")
        try bookmarks.save(parent, as: sourceID)

        await preview()
        let subscription = picker.$transferReview.sink { review in
            if case .batchProgress(.rename, 1, _) = review {
                do { try outsider.write(to: targets[1], options: .withoutOverwriting) }
                catch { preconditionFailure("Falha ao injetar colisão: \(error)") }
            }
        }
        picker.confirmReview()
        picker.confirmReview()
        await wait(picker, "renomeação parcial") { picker.hasResult }
        subscription.cancel()
        guard case .batchCompleted(_, let failures) = picker.transferReview else { fatalError("Sem resultado") }
        precondition(failures.count == 1 && failures[sources[1]]?.contains("Já existe") == true)
        try check(Data(contentsOf: targets[1]) == outsider && Data(contentsOf: sources[1]) == Data("A.txt".utf8))
        let successes = try entries()
        precondition(successes.count == 2 && successes.allSatisfy { $0.action == .rename && $0.canUndo })
        precondition(Set(successes.map(\.sourcePath)) == [sources[0].path, sources[2].path])
        for entry in successes {
            let undo = try await history.prepareUndo(for: entry)
            try await history.undo(undo, for: entry, approved: true)
        }
        try check(Data(contentsOf: sources[0]) == Data("B.final.PDF".utf8))
        try check(Data(contentsOf: sources[2]) == Data("substituído".utf8))
        print("OPS-02: renomeação, conflitos antes e após a prévia, troca, revogação, falha parcial 2/3 e desfazer OK.")

        picker.cancelReview()
        let image = origin.appending(path: "Foto.PNG")
        let late = origin.appending(path: "Outra.jpg")
        try Data("imagem".utf8).write(to: image)
        picker.resolveCommand("rename all images from Semestre to Image-###")
        await wait(picker, "um único arquivo elegível") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let plans, _, .directFiles(.images)) = picker.transferReview else { fatalError("Sem filtro") }
        precondition(plans.count == 1 && plans[0].paths.source.path == image.path)
        let target = origin.appending(path: "Image-001.PNG")
        precondition(plans[0].paths.destination?.path == target.path)
        try Data("nova".utf8).write(to: late)
        picker.confirmReview()
        await wait(picker, "renomeação da imagem revisada") { picker.hasResult }
        try check(Data(contentsOf: target) == Data("imagem".utf8) && Data(contentsOf: late) == Data("nova".utf8))
        try check(entries().count == 3)
        print("OPS-02: filtro com um único resultado mantém a regra e não inclui a imagem que chegou depois OK.")
    }

    @MainActor
    static func checkFileType(_ picker: FolderPicker, history: OperationHistory, parent: URL) async throws {
        let files = FileManager.default
        let x = parent.appending(path: "X")
        let y = parent.appending(path: "Y")
        for folder in [x, y] { try files.createDirectory(at: folder, withIntermediateDirectories: false) }
        let pdfs = ["p2.pdf", "Prova.final.PDF"]
        let images = ["p2.jpeg", "Mapa.PNG"]
        let originals = pdfs + images + ["p2.pdf.txt", "sem extensão"]
        for name in originals { try Data(name.utf8).write(to: x.appending(path: name)) }
        func preview(_ command: String, names: [String]) async -> [FolderPicker.ReviewedTransfer] {
            picker.cancelReview()
            picker.resolveCommand(command)
            await wait(picker, command) { if case .batchReady = picker.transferReview { return true }; return false }
            guard case .batchReady(let plans, _, .directFiles(.some)) = picker.transferReview else { fatalError("Filtro ausente") }
            precondition(plans.count == names.count && Set(plans.map { $0.paths.source.lastPathComponent }) == Set(names))
            precondition(plans.allSatisfy { $0.paths.destination?.deletingLastPathComponent().path == y.path })
            return plans
        }
        func records() throws -> [OperationHistoryEntry] {
            try history.open().mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
                .filter { $0.sourcePath.hasPrefix(x.path + "/") }
        }
        let command = "copie todos os PDFs de X para Y"
        let plans = await preview(command, names: pdfs)
        try check(files.contentsOfDirectory(atPath: y.path).isEmpty)
        let occupied = plans[1].paths.destination!
        let preserved = Data("ocupado".utf8)
        try preserved.write(to: occupied)
        picker.confirmReview()
        await wait(picker, "conflito no segundo PDF") { if case .failed = picker.transferReview { return true }; return false }
        try check(Data(contentsOf: occupied) == preserved && records().isEmpty)
        precondition(!files.fileExists(atPath: plans[0].paths.destination!.path))
        try files.removeItem(at: occupied)

        _ = await preview(command, names: pdfs)
        try Data().write(to: x.appending(path: "Atrasado.pdf"))
        picker.confirmReview()
        await wait(picker, "cópia de PDFs") { picker.hasResult }
        try check(Set(files.contentsOfDirectory(atPath: y.path)) == Set(pdfs))
        for name in originals { try check(Data(contentsOf: x.appending(path: name)) == Data(name.utf8)) }
        let copies = try records()
        precondition(copies.count == 2 && copies.allSatisfy { $0.action == .copy })
        for entry in copies {
            let undo = try await history.prepareUndo(for: entry)
            try await history.undo(undo, for: entry, approved: true)
        }
        _ = await preview("move all images from X to Y", names: images)
        picker.confirmReview()
        await wait(picker, "movimentação das imagens") { picker.hasResult }
        try check(Set(files.contentsOfDirectory(atPath: y.path)) == Set(images))
        try check(Set(files.contentsOfDirectory(atPath: x.path)) == Set(pdfs + ["p2.pdf.txt", "sem extensão", "Atrasado.pdf"]))
        try check(records().filter { $0.action == .move }.count == 2)
        print("OPS-02 T14: conflito, cópia só dos PDFs revisados, originais, histórico, desfazer e mover imagens OK.")
    }

    @MainActor
    static func checkAllDirectFiles(_ picker: FolderPicker, history: OperationHistory, parent: URL, destination: URL) async throws {
        let files = FileManager.default
        let origin = parent.appending(path: "Turma")
        let nested = origin.appending(path: "Interna")
        try files.createDirectory(at: nested, withIntermediateDirectories: true)
        let child = nested.appending(path: "Dentro.txt")
        let hidden = origin.appending(path: ".segredo")
        let link = origin.appending(path: "Atalho")
        let contents = Data("fictício".utf8)
        try contents.write(to: child)
        try contents.write(to: hidden)
        try files.createSymbolicLink(at: link, withDestinationURL: child)
        let copy = "copy all files from Turma to Destino"
        let move = "mova todos os arquivos da pasta Turma para Destino"
        func records() throws -> [OperationHistoryEntry] {
            try history.open().mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
                .filter { $0.sourcePath.hasPrefix(origin.path + "/") }
        }
        func preview(_ command: String, names: [String]) async -> [FolderPicker.ReviewedTransfer] {
            picker.cancelReview()
            picker.resolveCommand(command)
            await wait(picker, command) { if case .batchReady = picker.transferReview { return true }; return false }
            guard case .batchReady(let plans, _, .directFiles(nil)) = picker.transferReview else { fatalError("Escopo incorreto") }
            precondition(plans.count == names.count && Set(plans.map { $0.paths.source.lastPathComponent }) == Set(names))
            precondition(plans.allSatisfy { !files.fileExists(atPath: $0.paths.destination!.path) })
            return plans
        }
        picker.cancelReview()
        picker.resolveCommand(move)
        await wait(picker, "sem arquivos diretos") { if case .failed = picker.transferReview { return true }; return false }
        guard case .failed(let reason) = picker.transferReview, reason.contains("Turma") else { fatalError("Faltou a origem") }
        picker.confirmReview()
        precondition(!picker.moving)
        let names = ["Roteiro da turma.pdf", "Anotações"]
        for name in names { try contents.write(to: origin.appending(path: name)) }
        let plans = await preview(move, names: names)
        let conflict = plans[1].paths.destination!
        let preserved = Data("ocupado".utf8)
        try preserved.write(to: conflict)
        picker.confirmReview()
        await wait(picker, "colisão após prévia") { if case .failed = picker.transferReview { return true }; return false }
        precondition(plans.allSatisfy { files.fileExists(atPath: $0.paths.source.path) })
        try check(Data(contentsOf: conflict) == preserved && records().isEmpty)
        try files.removeItem(at: conflict)

        let copies = await preview(copy, names: names)
        let late = "Chegou agora.txt"
        try contents.write(to: origin.appending(path: late))
        picker.confirmReview()
        await wait(picker, "cópia dos dois revisados") { picker.hasResult }
        precondition(!files.fileExists(atPath: destination.appending(path: late).path))
        for plan in copies {
            try check(Data(contentsOf: plan.paths.source) == contents && Data(contentsOf: plan.paths.destination!) == contents)
        }
        let copied = try records()
        precondition(copied.count == names.count && copied.allSatisfy { $0.action == .copy })
        for entry in copied {
            let undo = try await history.prepareUndo(for: entry)
            try await history.undo(undo, for: entry, approved: true)
        }
        let moves = await preview(move, names: names + [late])
        picker.confirmReview()
        await wait(picker, "movimentação após nova prévia") { picker.hasResult }
        for plan in moves {
            precondition(!files.fileExists(atPath: plan.paths.source.path))
            try check(Data(contentsOf: plan.paths.destination!) == contents)
        }
        try check(records().filter { $0.action == .move }.count == moves.count)
        try check(Data(contentsOf: hidden) == contents && Data(contentsOf: child) == contents)
        try check(files.destinationOfSymbolicLink(atPath: link.path) == child.path)
        print("OPS-02: todos os diretos, sem elegíveis, oculto, link, subpasta, conflito, cópia congelada, desfazer e nova prévia OK.")
    }

    @MainActor
    static func checkRecency(_ picker: FolderPicker, history: OperationHistory, origin: URL, destination: URL) async throws {
        let files = FileManager.default
        let text = "mova os últimos 2 arquivos de Vazia para Destino"
        func preview(_ command: String) async {
            picker.cancelReview()
            picker.resolveCommand(command)
            await wait(picker, command) { if case .batchReady = picker.transferReview { return true }; return false }
        }
        func records() throws -> [OperationHistoryEntry] {
            try history.open().mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
                .filter { $0.sourcePath.hasPrefix(origin.path + "/") }
        }

        picker.cancelReview()
        picker.resolveCommand(text)
        await wait(picker, "pasta vazia") { if case .failed = picker.transferReview { return true }; return false }
        let names = ["Teste-C.txt", "Teste-B.txt", "Teste-A.txt"]
        for name in names { try Data(name.utf8).write(to: origin.appending(path: name)) }
        await preview(text)
        guard case .batchReady(let planned, _, .recent(let recent)) = picker.transferReview else { fatalError("Sem recentes") }
        precondition(recent.requested == 2 && planned.count == 2)
        precondition(planned.map { $0.paths.source } == recent.files.map(\.url))
        precondition(recent.files[0].date >= recent.files[1].date)
        let conflict = planned[1].paths.destination!
        let preserved = Data("preservar".utf8)
        try preserved.write(to: conflict)
        picker.confirmReview()
        await wait(picker, "conflito no último item") { if case .failed = picker.transferReview { return true }; return false }
        precondition(!files.fileExists(atPath: planned[0].paths.destination!.path))
        try check(Data(contentsOf: conflict) == preserved)
        try check(records().isEmpty)
        try files.removeItem(at: conflict)

        await preview(text)
        guard case .batchReady(let reviewed, _, _) = picker.transferReview else { fatalError("Sem seleção") }
        let extra = origin.appending(path: "Chegou depois.txt")
        try Data("novo".utf8).write(to: extra)
        picker.confirmReview()
        await wait(picker, "movimentação dos recentes") { picker.hasResult }
        let moved = try records()
        precondition(moved.count == 2 && Set(moved.map(\.sourcePath)) == Set(reviewed.map { $0.paths.source.path }))
        precondition(files.fileExists(atPath: extra.path))
        for entry in moved {
            let undo = try await history.prepareUndo(for: entry)
            try await history.undo(undo, for: entry, approved: true)
        }
        await preview("copy the last 8 files from Vazia to Destino")
        guard case .batchReady(let copies, _, .recent(let fewer)) = picker.transferReview else { fatalError("Sem aviso") }
        precondition(fewer.requested == 8 && copies.count == 4)
        precondition(copies.allSatisfy { !files.fileExists(atPath: $0.paths.destination!.path) })
        picker.confirmReview()
        await wait(picker, "cópia parcial em quantidade") { picker.hasResult }
        try check(records().filter { $0.action == .copy }.count == 4)
        for plan in copies {
            try check(Data(contentsOf: plan.paths.source) == Data(contentsOf: plan.paths.destination!))
        }
        print("OPS-02: recência, pasta vazia, conflito, seleção congelada em 2, desfazer e cópia de 4 dos 8 pedidos OK.")
    }

    @MainActor
    static func checkBatches(
        _ picker: FolderPicker, history: OperationHistory, bookmarks: FolderBookmarkStore,
        sourceID: UUID, parent: URL, origin: URL, destination: URL
    ) async throws {
        let files = FileManager.default
        let contents = Data("arquivo fictício".utf8)
        func entries() throws -> [OperationHistoryEntry] {
            try history.open().mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
        }
        let batchNames = ["Resumo.txt", "Lista de exercícios.pdf", "Mapa.png"]
        let sources = batchNames.map { origin.appending(path: $0) }
        let targets = batchNames.map { destination.appending(path: $0) }
        for file in sources { try contents.write(to: file) }
        let move = #"mova resumo, “Lista de exercícios.pdf” e Mapa.png de Faculdade para Destino"#
        let copy = #"copy Resumo.txt and "Lista de exercícios.pdf" from Faculdade to Destino"#
        let before = try entries().count
        func preview(_ command: String) async {
            picker.cancelReview()
            picker.resolveCommand(command)
            await wait(picker, command) { if case .batchReady = picker.transferReview { return true }; return false }
        }
        func blocked(_ reason: String) async {
            await wait(picker, reason) { if case .failed = picker.transferReview { return true }; return false }
            precondition(sources.allSatisfy { files.fileExists(atPath: $0.path) })
            precondition(!files.fileExists(atPath: targets[0].path))
        }
        picker.interpretCommand("Please copy Resum and exercícios from Faculdade to Destino.")
        for index in 0..<2 {
            await wait(picker, "escolha \(index + 1) do lote") { picker.isChoosingCandidate }
            guard case .choosingSource(_, let options, let previous) = picker.transferReview else {
                fatalError("Escolha de arquivo ausente")
            }
            precondition(previous.count == index && options.count == 1 && picker.highlighted == nil)
            picker.moveSelection(by: 1)
            picker.reviewCandidate()
        }
        await wait(picker, "prévia após duas escolhas") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let selected, _, _) = picker.transferReview else { fatalError("Faltou a lista") }
        precondition(selected.map { $0.paths.source.path } == sources.prefix(2).map(\.path))
        picker.cancelReview()
        for command in ["mova Resumo.txt e resumo de Faculdade para Destino",
                        "mova Resumo.txt e ausente.pdf de Faculdade para Destino"] {
            picker.resolveCommand(command)
            await blocked(command)
            picker.cancelReview()
        }
        try contents.write(to: targets[1])
        picker.resolveCommand(move)
        await blocked("colisão no segundo item antes da prévia")
        try files.removeItem(at: targets[1])
        await preview(move)
        guard case .batchReady(let plans, let id, _) = picker.transferReview else { fatalError("Sem plano") }
        precondition(id == sourceID && plans.map { $0.paths.source.path } == sources.map(\.path))
        precondition(plans.compactMap { $0.paths.destination?.path } == targets.map(\.path))
        picker.cancelReview()
        picker.confirmReview()
        precondition(!picker.moving && targets.allSatisfy { !files.fileExists(atPath: $0.path) })

        await preview(move)
        try Data("conteúdo alterado".utf8).write(to: sources[2])
        picker.confirmReview()
        await blocked("último arquivo alterado após prévia")
        await preview(copy)
        try contents.write(to: targets[1])
        picker.confirmReview()
        await blocked("colisão após prévia")
        try files.removeItem(at: targets[1])
        await preview(move)
        try bookmarks.remove(sourceID)
        picker.confirmReview()
        await blocked("acesso revogado")
        try bookmarks.save(parent, as: sourceID)
        try check(entries().count == before)

        await preview(copy)
        picker.confirmReview()
        picker.confirmReview()
        await wait(picker, "cópia confirmada uma vez") { picker.hasResult }
        guard case .batchCompleted(let copies, let errors) = picker.transferReview else { fatalError("Sem resultado") }
        precondition(errors.isEmpty && copies.count == 2)
        let copied = try entries().filter { $0.action == .copy && sources.map(\.path).contains($0.sourcePath) }
        precondition(copied.count == 2 && copied.allSatisfy(\.canUndo))
        for entry in copied {
            let undo = try await history.prepareUndo(for: entry)
            try await history.undo(undo, for: entry, approved: true)
            try check(Data(contentsOf: URL(fileURLWithPath: entry.sourcePath)) == contents)
        }

        await preview(move)
        let extra = origin.appending(path: "Resumo novo.txt")
        try contents.write(to: extra)
        // Inject a collision deterministically after publication of the first item.
        let outsider = Data("preservar".utf8)
        let subscription = picker.$transferReview.sink { review in
            if case .batchProgress(_, 1, _) = review {
                do { try outsider.write(to: targets[1], options: .withoutOverwriting) }
                catch { preconditionFailure("Não foi possível simular a colisão: \(error)") }
            }
        }
        picker.confirmReview()
        await wait(picker, "falha parcial do lote") { picker.hasResult }
        subscription.cancel()
        guard case .batchCompleted(let moved, let failures) = picker.transferReview else { fatalError("Sem resultado parcial") }
        precondition(moved.count == 3 && failures.count == 1 && failures[sources[1]]?.contains("Já existe") == true)
        try check(Data(contentsOf: targets[1]) == outsider)
        try check(Data(contentsOf: sources[1]) == contents)
        precondition(files.fileExists(atPath: extra.path))
        let succeeded = try entries().filter { $0.action == .move && sources.map(\.path).contains($0.sourcePath) }
        precondition(Set(succeeded.map(\.sourcePath)) == [sources[0].path, sources[2].path])
        try check(entries().count == before + 4)
        for entry in succeeded {
            let undo = try await history.prepareUndo(for: entry)
            try await history.undo(undo, for: entry, approved: true)
        }
        precondition(sources.allSatisfy { files.fileExists(atPath: $0.path) })
        print("OPS-02: cópia, lote bloqueado antes de iniciar, movimento parcial 2/3, histórico e desfazer individuais OK.")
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
