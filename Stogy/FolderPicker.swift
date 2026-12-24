import StogyCore
import SwiftUI

@MainActor
final class FolderPicker: ObservableObject {
    enum Screen {
        case downloads, authorizedFiles, destinations, settings
    }

    enum ReviewedTransfer: Sendable {
        case move(MovePlan, baseID: UUID)
        case copy(CopyPlan, baseID: UUID)
        case rename(RenamePlan)
        case trash(TrashPlan)

        var action: FileCommand.Action {
            switch self {
            case .move: .move
            case .copy: .copy
            case .rename: .rename
            case .trash: .trash
            }
        }

        var paths: (source: URL, destination: URL?) {
            switch self {
            case .move(let plan, _): (plan.source, plan.destination)
            case .copy(let plan, _): (plan.source, plan.destination)
            case .rename(let plan): (plan.source, plan.destination)
            case .trash(let plan): (plan.source, nil)
            }
        }

        func revalidateTransfer(source: URL, bases: [FolderBase]) throws {
            switch self {
            case .move(let plan, let id):
                try withDestinationScope(in: bases, id: id) {
                    try plan.revalidate(withinSource: source, withinDestination: $0)
                }
            case .copy(let plan, let id):
                try withDestinationScope(in: bases, id: id) {
                    try plan.revalidate(withinSource: source, withinDestination: $0)
                }
            case .rename(let plan):
                try plan.revalidate(within: source)
            case .trash(let plan):
                try plan.revalidate(within: source)
            }
        }

        func execute(
            using bases: [FolderBase], sendToTrash: (TrashPlan, Bool) throws -> TrashResult
        ) throws -> (destination: URL?, undoReceipt: HistoryUndoReceipt?) {
            switch self {
            case .move(let plan, let baseID):
                return try withDestinationScope(in: bases, id: baseID) {
                    let result = try moveFileRecordingReceipt(plan, approved: true, withinDestination: $0)
                    return (result.destination, result.receipt.map { .move(HistoryMoveUndo(receipt: $0, baseID: baseID)) })
                }
            case .copy(let plan, let baseID):
                return try withDestinationScope(in: bases, id: baseID) {
                    let result = try copyFileRecordingReceipt(plan, approved: true, withinDestination: $0)
                    return (result.destination, result.receipt.map { .copy(HistoryCopyUndo(receipt: $0, baseID: baseID)) })
                }
            case .rename(let plan):
                let result = try renameFileRecordingReceipt(plan, approved: true)
                return (result.destination, result.receipt.map(HistoryUndoReceipt.rename))
            case .trash(let plan):
                let result = try sendToTrash(plan, true)
                return (result.destination, result.receipt.map(HistoryUndoReceipt.trash))
            }
        }

        private func withDestinationScope<Result>(
            in bases: [FolderBase], id: UUID, _ operation: (URL) throws -> Result
        ) throws -> Result {
            guard let base = bases.first(where: { $0.id == id }), base.allowsWriting else {
                throw CommandLookupError.destinationNeedsWriteAccess
            }
            guard let root = try? base.openScope() else {
                throw CommandLookupError.destinationNeedsWriteAccess
            }
            defer { root.stopAccessingSecurityScopedResource() }
            return try operation(root)
        }
    }

    private enum CommandResolution: Sendable {
        case origins([DestinationFolder], unavailable: Set<UUID>)
        case sources([Download], selected: [Download])
        case review([ReviewedTransfer], [Download])
        case destinations([Download], [DestinationFolder], unavailable: Set<UUID>)
    }

    struct RecentSelection {
        let requested: Int
        let files: [Download]
    }

    enum BatchSelection {
        case named
        case recent(RecentSelection)
        case directFiles(filter: FileCommand.FileType?)
    }

    enum TransferReview {
        case interpreting
        case interpretationFailed(String)
        case resolvingCommand(FileCommand.Action)
        case choosingOrigin(FileCommand)
        case missingOrigin(String)
        case choosingSource(command: FileCommand, files: [Download], selected: [Download])
        case choosingDestination(command: FileCommand, sources: [Download])
        case missingDestination(String)
        case preparing
        case ready(ReviewedTransfer, sourceID: UUID?)
        case batchReady([ReviewedTransfer], sourceID: UUID?, selection: BatchSelection)
        case checkingBatch
        case batchProgress(FileCommand.Action, processed: Int, total: Int)
        case batchCompleted([ReviewedTransfer], failures: [URL: String])
        case executing(FileCommand.Action)
        case completed(URL?, FileCommand.Action)
        case failed(String)
    }

    @Published var screen: Screen = .downloads
    @Published var pathDetails: PathDetails?
    @Published private(set) var bases: [FolderBase]
    @Published private(set) var unavailable: Set<UUID> = []
    @Published private(set) var matches: [DestinationFolder] = [] {
        didSet { parents = PathSummary.folders(matches.map { $0.url.deletingLastPathComponent() }) }
    }
    private(set) var parents: [URL: String] = [:]
    @Published private(set) var loading = false
    @Published var highlighted: String?
    @Published var chosen: DestinationFolder?
    @Published private(set) var downloadsStatus: DownloadsAccess.Status?
    @Published var settingsError: String?
    @Published var moveError: String?
    @Published private(set) var moving = false
    @Published private(set) var transferReview: TransferReview?
    @Published private(set) var commandText: String?

    var hasResult: Bool {
        switch transferReview {
        case .completed, .batchCompleted: true
        default: false
        }
    }

    var needsWriteAccess: Bool { bases.contains { !$0.allowsWriting } }

    var isChoosingCandidate: Bool {
        switch transferReview {
        case .choosingOrigin, .choosingSource, .choosingDestination: true
        default: false
        }
    }

    func reviewMove(_ download: Download) {
        guard screen == .destinations, transferReview == nil, !loading, !moving, let folder = chosen else { return }
        prepareReview([download], in: folder, action: .move)
    }

    func interpretCommand(_ text: String) {
        guard beginCommand(text) else { return }
        transferReview = .interpreting
        let interpretTransfer = self.interpretTransfer
        reviewTask = Task { [weak self] in
            do {
                let command = try await interpretTransfer(text)
                try Task.checkCancellation()
                self?.resolve(command)
            } catch {
                guard !Task.isCancelled else { return }
                let message = (error as? NaturalTransferError)?.localizedDescription
                    ?? "Tente reformular o pedido ou use um dos comandos dos exemplos."
                self?.transferReview = .interpretationFailed(message)
            }
        }
    }

    func resolveCommand(_ text: String) {
        guard beginCommand(text) else { return }
        do {
            let command = try FileCommand(parsing: text)
            resolve(command)
        } catch FileCommand.ParseError.invalidCount {
            transferReview = .failed(NaturalTransferError.invalidCount.localizedDescription)
        } catch FileCommand.ParseError.invalidName {
            transferReview = .failed("Use o nome do arquivo e da pasta, sem caminhos.")
        } catch {
            let example = FileCommand.example(for: text) ?? FileCommand.Action.move.example
            if FileCommand.action(in: text) == .trash {
                transferReview = .failed("Use aspas nos nomes com separadores e indique apenas uma origem. O Stogy só envia arquivos ao Lixo.\n\(example)")
                return
            }
            if FileCommand.action(in: text) == .rename {
                let batch = example.hasPrefix("rename ") ? "rename all PDFs to Lesson-##" : "renomeie todos os PDFs para Aula-##"
                transferReview = .failed("Use aspas nos nomes com separadores. Em lote, termine a regra com # para numerar e manter as extensões.\n\(batch)")
                return
            }
            transferReview = .failed("Use aspas nos nomes com separadores. Para mover ou copiar, tente “os últimos 2 arquivos”, “todos os arquivos” ou “todos os PDFs”.\n\(example)")
        }
    }

    private func beginCommand(_ text: String) -> Bool {
        guard screen == .destinations, transferReview == nil, !moving else { return false }
        cancelScan()
        chosen = nil
        highlighted = nil
        unavailable = []
        commandText = text
        return true
    }

    // A missing source ID means the default Downloads grant, never a global search.
    private nonisolated static func openSource(
        _ id: UUID?, directory: URL?, bases: [FolderBase], downloads: DownloadsAccess
    ) throws -> URL {
        let root: URL
        if let id, id != DownloadsAccess.id {
            guard let base = bases.first(where: { $0.id == id }), base.allowsWriting,
                  let authorized = try? base.openScope() else { throw CommandLookupError.sourceUnavailable }
            root = authorized
        } else {
            root = try downloads.openScope()
        }
        if let directory {
            let components = directory.standardizedFileURL.pathComponents
            guard components.starts(with: root.pathComponents, by: { $0.utf8.elementsEqual($1.utf8) }),
                  directory.resolvingSymlinksInPath().path.utf8.elementsEqual(directory.path.utf8),
                  (id != nil && id != DownloadsAccess.id) || directory.path == root.path else {
                root.stopAccessingSecurityScopedResource()
                throw CommandLookupError.sourceUnavailable
            }
        }
        return root
    }

    private func resolve(
        _ command: FileCommand, selectedFolder: DestinationFolder? = nil, selectedFiles: [Download] = []
    ) {
        highlighted = nil
        transferReview = .resolvingCommand(command.action)
        let bases = self.bases
        let work = Task.detached(priority: .userInitiated) { [downloadsAccess] () throws -> CommandResolution in
            var inventory: DestinationInventory?
            var folder = selectedFolder
            if let name = command.sourceName, folder == nil, selectedFiles.isEmpty {
                let index = try DestinationInventory.load(bases: bases, includeSubfolders: true)
                inventory = index
                let options = index.matching(name, downloads: downloadsAccess)
                guard options.count == 1 else { return .origins(options, unavailable: index.unavailable) }
                folder = options[0]
            }
            let id = selectedFiles.first?.sourceBaseID ?? folder?.baseID
            let directory = selectedFiles.first?.url.deletingLastPathComponent() ?? folder?.url
            let sourceRoot = try Self.openSource(id, directory: directory, bases: bases, downloads: downloadsAccess)
            defer { sourceRoot.stopAccessingSecurityScopedResource() }
            var selection = selectedFiles
            let location = directory ?? sourceRoot
            switch command.selection {
            case .allDirectFiles, .fileType:
                let filter = command.selection.typeFilter
                selection = try Download.list(in: location, sourceBaseID: id, requireComplete: true, filter: filter)
                guard !selection.isEmpty else {
                    throw CommandLookupError.noDirectFiles(location.lastPathComponent, filter)
                }
            case .recent(let limit):
                selection = try Download.recent(in: location, count: limit, sourceBaseID: id)
                guard !selection.isEmpty else { throw CommandLookupError.noRecentFiles(location.lastPathComponent) }
            case .named(let names):
                guard selection.count < names.count else { break }
                let files = try Download.list(in: location, sourceBaseID: id)
                for name in names.dropFirst(selection.count) {
                    try Task.checkCancellation()
                    switch matchSourceFile(name, in: files, by: \.name) {
                    case .missing: throw CommandLookupError.missingFile(name, location.lastPathComponent)
                    case .choices(let files): return .sources(files, selected: selection)
                    case .unique(let match): selection.append(match)
                    }
                }
            }
            var paths = Set<String>()
            for file in selection where !paths.insert(file.url.path).inserted {
                throw CommandLookupError.duplicate(file.name)
            }
            guard !selection.isEmpty else { throw MoveError.invalidSource }
            try Task.checkCancellation()
            switch command.action {
            case .rename:
                var destinations = Set<String>()
                let plans = try selection.enumerated().map { index, item -> ReviewedTransfer in
                    try Task.checkCancellation()
                    let name = command.renameRule?.name(for: item.url, at: index) ?? command.targetName
                    do {
                        guard destinations.insert(name).inserted else { throw MoveError.destinationOccupied }
                        return .rename(try prepareRename(from: item.url, toName: name, within: sourceRoot))
                    } catch {
                        throw ItemFailure(name: "\(item.name) → \(name)", cause: error)
                    }
                }
                return .review(plans, selection)
            case .trash:
                let plans = try selection.map { item -> ReviewedTransfer in
                    try Task.checkCancellation()
                    do {
                        return .trash(try prepareTrash(from: item.url, within: sourceRoot))
                    } catch {
                        throw ItemFailure(name: item.name, cause: error)
                    }
                }
                return .review(plans, selection)
            case .move, .copy:
                break
            }
            let index = try inventory ?? DestinationInventory.load(bases: bases, includeSubfolders: true)
            let destinations = index.matching(command.targetName, downloads: downloadsAccess)
            return .destinations(selection, destinations, unavailable: index.unavailable)
        }
        reviewTask = Task {
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            switch result {
            case .success(.origins(let folders, let unavailable)):
                self.unavailable = unavailable
                matches = folders
                if folders.isEmpty, let name = command.sourceName {
                    transferReview = .missingOrigin(name)
                } else {
                    transferReview = .choosingOrigin(command)
                }
            case .success(.sources(let files, let selected)):
                transferReview = .choosingSource(command: command, files: files, selected: selected)
            case .success(.review(let plans, let downloads)):
                showReview(plans, downloads: downloads, selection: command.selection)
            case .success(.destinations(let files, let destinations, let unavailable)):
                self.unavailable = unavailable
                if destinations.isEmpty {
                    transferReview = .missingDestination(command.targetName)
                } else if destinations.count == 1, let folder = destinations.first {
                    prepareReview(files, in: folder, action: command.action, selection: command.selection)
                } else {
                    matches = destinations
                    transferReview = .choosingDestination(command: command, sources: files)
                }
            case .failure(let error):
                transferReview = .failed(Self.transferMessage(for: error, action: command.action,
                                                               fallback: "Não foi possível preparar a prévia."))
            }
        }
    }

    func reviewCandidate() {
        guard let highlighted else { return }
        switch transferReview {
        case .choosingOrigin(let command):
            guard let folder = matches.first(where: { $0.id == highlighted }) else { return }
            resolve(command, selectedFolder: folder)
        case .choosingSource(let command, let files, let selected):
            guard let file = files.first(where: { $0.url.path == highlighted }) else { return }
            resolve(command, selectedFiles: selected + [file])
        case .choosingDestination(let command, let files):
            guard let folder = matches.first(where: { $0.id == highlighted }) else { return }
            prepareReview(files, in: folder, action: command.action, selection: command.selection)
        default: return
        }
    }

    private enum CommandLookupError: Error {
        case noDirectFiles(String, FileCommand.FileType?)
        case noRecentFiles(String)
        case missingFile(String, String)
        case duplicate(String)
        case sourceUnavailable
        case sameFolder
        case destinationNeedsWriteAccess
    }

    private struct ItemFailure: Error {
        let name: String
        let cause: any Error
    }

    private func prepareReview(
        _ downloads: [Download], in folder: DestinationFolder, action: FileCommand.Action, selection: FileCommand.Selection? = nil
    ) {
        guard let download = downloads.first else { return }
        chosen = folder
        let bases = self.bases + [downloadsAccess.commandBase]
        guard let base = bases.first(where: { $0.id == folder.baseID }), base.allowsWriting else {
            transferReview = .failed("Reautorize a pasta de destino em Configurar pastas e revise a operação novamente.")
            return
        }
        transferReview = .preparing
        let work = Task.detached(priority: .userInitiated) { [downloadsAccess] in
            try Task.checkCancellation()
            let parent = download.url.deletingLastPathComponent()
            guard folder.url.path != parent.path else { throw CommandLookupError.sameFolder }
            let sourceRoot = try Self.openSource(download.sourceBaseID, directory: parent, bases: bases, downloads: downloadsAccess)
            defer { sourceRoot.stopAccessingSecurityScopedResource() }
            let destinationRoot = try base.openScope()
            defer { destinationRoot.stopAccessingSecurityScopedResource() }
            return try downloads.map { item -> ReviewedTransfer in
                try Task.checkCancellation()
                do {
                    switch action {
                    case .move:
                        let plan = try prepareMove(from: item.url, into: folder.url, withinSource: sourceRoot,
                                                   withinDestination: destinationRoot)
                        return .move(plan, baseID: base.id)
                    case .copy:
                        let plan = try prepareCopy(from: item.url, into: folder.url, withinSource: sourceRoot,
                                                   withinDestination: destinationRoot)
                        return .copy(plan, baseID: base.id)
                    case .rename, .trash:
                        throw FileCommand.ParseError.invalidSyntax
                    }
                } catch {
                    throw ItemFailure(name: item.name, cause: error)
                }
            }
        }
        reviewTask = Task {
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            switch result {
            case .success(let plans):
                showReview(plans, downloads: downloads, selection: selection)
            case .failure(let error):
                transferReview = .failed(Self.transferMessage(for: error, action: action, fallback: "Não foi possível preparar a prévia."))
            }
        }
    }

    private func showReview(
        _ plans: [ReviewedTransfer], downloads: [Download], selection: FileCommand.Selection?
    ) {
        guard let download = downloads.first, plans.count == downloads.count else {
            transferReview = .failed("Não foi possível revisar todos os arquivos. Confira a seleção.")
            return
        }
        let scope: BatchSelection
        switch selection {
        case .recent(let count):
            scope = .recent(RecentSelection(requested: count, files: downloads))
        case .allDirectFiles, .fileType:
            scope = .directFiles(filter: selection?.typeFilter)
        case .named, nil:
            guard plans.count > 1 else {
                transferReview = .ready(plans[0], sourceID: download.sourceBaseID)
                return
            }
            scope = .named
        }
        transferReview = .batchReady(plans, sourceID: download.sourceBaseID, selection: scope)
    }

    func confirmReview(destructive: Bool = false) {
        guard screen == .destinations, !loading, !moving, pathDetails == nil else { return }
        let plans: [ReviewedTransfer]
        let sourceID: UUID?
        switch transferReview {
        case .ready(let plan, let id):
            plans = [plan]
            sourceID = id
        case .batchReady(let batch, let id, _):
            plans = batch
            sourceID = id
        default: return
        }
        guard let first = plans.first, (first.action == .trash) == destructive,
              plans.allSatisfy({ $0.action == first.action }) else { return }
        moving = true
        transferReview = plans.count > 1 ? .checkingBatch : .executing(first.action)
        let bases = self.bases + [downloadsAccess.commandBase]
        let parent = first.paths.source.deletingLastPathComponent()
        let sendToTrash = self.sendToTrash
        Task {
            defer { moving = false }
            if plans.count > 1 {
                // Fail the entire review before the first mutation, then check again per file.
                do {
                    try await Task.detached(priority: .userInitiated) { [downloadsAccess] in
                        let root = try Self.openSource(sourceID, directory: parent, bases: bases, downloads: downloadsAccess)
                        defer { root.stopAccessingSecurityScopedResource() }
                        for plan in plans {
                            do { try plan.revalidateTransfer(source: root, bases: bases) }
                            catch { throw ItemFailure(name: plan.paths.source.lastPathComponent, cause: error) }
                        }
                    }.value
                } catch {
                    let reason = Self.transferMessage(for: error, action: first.action, fallback: "Revise a seleção.")
                    let summary = switch first.action {
                    case .trash: "Nenhum arquivo enviado ao Lixo."
                    case .rename: "Nenhum arquivo renomeado."
                    case .move, .copy: "Nenhum arquivo transferido."
                    }
                    transferReview = .failed("\(summary) \(reason)")
                    return
                }
            }
            var failures: [URL: String] = [:]
            for (index, plan) in plans.enumerated() {
                if plans.count > 1 {
                    transferReview = .batchProgress(plan.action, processed: index, total: plans.count)
                }
                do {
                    let completed = try await Task.detached(priority: .userInitiated) { [downloadsAccess] in
                        let root = try Self.openSource(sourceID, directory: parent, bases: bases, downloads: downloadsAccess)
                        defer { root.stopAccessingSecurityScopedResource() }
                        return try plan.execute(using: bases, sendToTrash: sendToTrash)
                    }.value
                    history?.record(action: plan.action, source: plan.paths.source,
                                    destination: completed.destination, undoReceipt: completed.undoReceipt,
                                    sourceBaseID: sourceID)
                    if plans.count == 1 { transferReview = .completed(completed.destination, plan.action) }
                } catch {
                    let message = Self.transferMessage(for: error, action: plan.action, fallback: "Não foi possível concluir a operação.")
                    if plans.count == 1 { transferReview = .failed(message) }
                    failures[plan.paths.source] = message
                }
            }
            if plans.count > 1 { transferReview = .batchCompleted(plans, failures: failures) }
        }
    }

    func cancelReview() {
        reviewTask?.cancel()
        reviewTask = nil
        if isChoosingCandidate { highlighted = nil }
        transferReview = nil
        commandText = nil
    }

    private static func transferMessage(for error: any Error, action: FileCommand.Action, fallback: String) -> String {
        switch error {
        case let failure as DownloadsAccess.Failure:
            failure.localizedDescription
        case CommandLookupError.noDirectFiles(let name, let filter?):
            "\(filter.filterLabel) · Nenhum arquivo visível correspondente diretamente em “\(name)”. Revise o tipo ou a origem."
        case CommandLookupError.noDirectFiles(let name, nil):
            "Nenhum arquivo visível diretamente em “\(name)”. Subpastas e links simbólicos ficam de fora."
        case CommandLookupError.noRecentFiles(let name):
            "Nenhum arquivo com data disponível diretamente em “\(name)”. Confira a origem ou indique os nomes."
        case CommandLookupError.missingFile(let file, let name):
            "Arquivo não encontrado em \(name): “\(file)”. Confira os arquivos diretamente nessa pasta."
        case CommandLookupError.duplicate(let name):
            "“\(name)” foi selecionado mais de uma vez. Revise os nomes e tente novamente."
        case let failure as ItemFailure:
            "“\(failure.name)” — " + transferMessage(for: failure.cause, action: action, fallback: fallback)
        case CommandLookupError.sourceUnavailable:
            "Reautorize a pasta de origem em Configurar pastas e revise a operação novamente."
        case CommandLookupError.sameFolder:
            "Origem e destino são a mesma pasta. Escolha outro destino."
        case CommandLookupError.destinationNeedsWriteAccess:
            "Reautorize a pasta de destino em Configurar pastas e revise a operação novamente."
        case MoveError.destinationOccupied:
            action == .rename
                ? "Já existe um item com esse nome na pasta. Escolha outro nome."
                : "Já existe um arquivo com esse nome no destino. Escolha outra pasta."
        case MoveError.invalidDestinationName:
            "Use um nome de arquivo válido, incluindo a extensão desejada."
        case MoveError.invalidSource, MoveError.sourceChanged:
            "O arquivo de origem mudou ou está indisponível. Volte e selecione o arquivo novamente."
        case MoveError.destinationChanged, MoveError.invalidDestinationDirectory, MoveError.outsideAuthorizedDirectory:
            "A pasta de destino mudou ou está indisponível. Escolha uma pasta autorizada e revise novamente."
        case let failure as TrashError:
            failure.localizedDescription
        case let failure as CopyError:
            switch failure {
            case .stagingFileChanged: "O arquivo temporário da cópia mudou. Revise a operação novamente."
            case .stagingCleanupFailed: "A cópia foi interrompida. Pode haver um arquivo temporário no destino."
            }
        case let denied as CocoaError where [.fileReadNoPermission, .fileWriteNoPermission].contains(denied.code):
            action == .rename || action == .trash
                ? "Sem acesso ao arquivo. Confira as permissões da pasta de origem e do arquivo."
                : "Sem acesso ao arquivo ou à pasta. Confira a autorização em Configurar pastas."
        case let denied as POSIXError where denied.code == .EPERM || denied.code == .EACCES:
            action == .rename || action == .trash
                ? "Sem acesso ao arquivo. Confira as permissões da pasta de origem e do arquivo."
                : "Sem acesso ao arquivo ou à pasta. Confira a autorização em Configurar pastas."
        case let error as POSIXError where error.code == .EXDEV:
            "Origem e destino estão em volumes diferentes. Escolha uma pasta no mesmo volume."
        default:
            fallback
        }
    }

    func moveSelected(
        _ download: Download,
        using move: @escaping @Sendable (Download, DestinationFolder, FolderBase) throws -> URL = DownloadMove.move,
        onConflict: @escaping (DownloadConflict) -> Void = { _ in },
        onSuccess: @escaping (URL) -> Void
    ) {
        guard !moving, let folder = chosen else { return }
        guard let base = bases.first(where: { $0.id == folder.baseID }), base.allowsWriting else {
            moveError = "Recadastre a pasta-base em Configurar pastas para permitir movimentos."
            return
        }
        moving = true
        moveError = nil
        let operation = Task.detached(priority: .userInitiated) { try move(download, folder, base) }
        Task {
            let result = await operation.result
            moving = false
            switch result {
            case .success(let target): onSuccess(target)
            case .failure(let conflict as DownloadConflict): onConflict(conflict)
            case .failure(let error): moveError = error.localizedDescription
            }
        }
    }

    func trashDownload(
        _ conflict: DownloadConflict,
        using trash: @escaping @Sendable (DownloadConflict, DestinationFolder, FolderBase) throws
            -> DownloadConflict.TrashResult = DownloadMove.trash,
        completion: @escaping (Result<DownloadConflict.TrashResult, Error>) -> Void
    ) {
        guard !moving, let folder = chosen,
              let base = bases.first(where: { $0.id == folder.baseID }) else { return }
        runFileOperation({ try trash(conflict, folder, base) }, completion: completion)
    }

    func runFileOperation<Value: Sendable>(
        _ work: @escaping @Sendable () throws -> Value,
        completion: @escaping (Result<Value, Error>) -> Void
    ) {
        guard !moving else { return }
        moving = true
        let operation = Task.detached(priority: .userInitiated, operation: work)
        Task {
            let result = await operation.result
            moving = false
            completion(result)
        }
    }

    func chooseAnotherDestination() {
        chosen = nil
        moveError = nil
    }

    private(set) var query = ""
    private let defaults: UserDefaults
    let downloadsAccess: DownloadsAccess
    private let bookmarks: FolderBookmarkStore
    private let history: OperationHistory?
    private let sendToTrash: @Sendable (TrashPlan, Bool) throws -> TrashResult
    private var folders: [DestinationFolder] = []
    private var loadTask: Task<Void, Never>?
    private var reviewTask: Task<Void, Never>?
    private let interpretTransfer: @Sendable (String) async throws -> FileCommand

    init(
        defaults: UserDefaults = .standard,
        bookmarks: FolderBookmarkStore = .stogy,
        downloadsAccess: DownloadsAccess = .standard,
        history: OperationHistory? = nil,
        interpretTransfer: @escaping @Sendable (String) async throws -> FileCommand = NaturalTransferInterpreter.interpret,
        sendToTrash: @escaping @Sendable (TrashPlan, Bool) throws -> TrashResult = StogyCore.trashFileRecordingReceipt
    ) {
        self.defaults = defaults
        self.downloadsAccess = downloadsAccess
        self.bookmarks = bookmarks
        self.history = history
        self.sendToTrash = sendToTrash
        self.interpretTransfer = interpretTransfer
        bases = FolderBase.load(from: defaults)
        refreshBases()
    }

    func authorizeDownloads(_ url: URL) {
        guard screen == .settings, !moving else { return }
        do {
            try downloadsAccess.authorize(url)
            settingsError = nil
            downloadsStatus = .available
        } catch {
            settingsError = (error as? DownloadsAccess.Failure)?.localizedDescription
                ?? "Não foi possível autorizar Downloads."
        }
    }

    func revokeDownloads() {
        guard screen == .settings, !moving else { return }
        do {
            try downloadsAccess.revoke()
            settingsError = nil
            downloadsStatus = .notAuthorized
        } catch {
            settingsError = "Não foi possível revogar o acesso a Downloads."
        }
    }

    func register(_ url: URL, replacing id: UUID?) {
        register([url], replacing: id)
    }

    func register(_ urls: [URL], replacing id: UUID? = nil) {
        guard !moving, !urls.isEmpty, id == nil || urls.count == 1 else { return }
        var paths = Set(bases.filter { $0.id != id }.map(\.path))
        var errors: [String] = []
        for url in urls {
            let path = url.standardizedFileURL.path
            if let id, !bases.contains(where: { $0.id == id && $0.path == path }) {
                errors.append("Selecione a mesma pasta. Para outro caminho, adicione uma nova autorização.")
                continue
            }
            guard paths.insert(path).inserted else {
                errors.append("Já autorizada: \(path)")
                continue
            }
            do {
                let identifier = id ?? UUID()
                try bookmarks.save(url, as: identifier)
                if let id {
                    let legacy = FolderBase.load(from: defaults)
                    if legacy.contains(where: { $0.id == id }) {
                        try FolderBase.save(legacy.filter { $0.id != id }, in: defaults)
                    }
                }
            } catch {
                errors.append("Não foi possível autorizar \(path).")
            }
        }
        refreshBases()
        if !errors.isEmpty { settingsError = errors.joined(separator: "\n") }
        reload()
    }

    var missingFolderName: String? {
        switch transferReview {
        case .missingOrigin(let name), .missingDestination(let name): name
        default: nil
        }
    }

    func authorizeMissingFolder(_ url: URL) {
        guard let name = missingFolderName, !moving else { return }
        guard !matchingFullName(name, in: [url], by: \.lastPathComponent).isEmpty else {
            transferReview = .failed("Escolha a pasta “\(name)”. Nenhuma autorização foi salva.")
            return
        }
        let existing = bases.first { $0.path == url.standardizedFileURL.path }
        register(url, replacing: existing?.id)
    }

    func remove(_ base: FolderBase) {
        guard !moving else { return }
        do {
            let legacy = FolderBase.load(from: defaults)
            if legacy.contains(where: { $0.id == base.id }) {
                try FolderBase.save(legacy.filter { $0.id != base.id }, in: defaults)
            }
            if base.store != nil { try bookmarks.remove(base.id) }
            refreshBases()
            reload()
        } catch {
            settingsError = "Não foi possível revogar o acesso à pasta."
        }
    }

    private func refreshBases() {
        do {
            bases = try FolderBase.loadRegistered(from: defaults, bookmarks: bookmarks)
            settingsError = nil
        } catch {
            settingsError = "Não foi possível carregar as pastas cadastradas."
        }
    }

    func clearDestinations(preservingQuery: Bool = false) {
        cancelScan()
        moveError = nil
        if !preservingQuery { query = "" }
        folders = []
        matches = []
        highlighted = nil
        chosen = nil
    }

    func reload() {
        cancelReview()
        clearDestinations(preservingQuery: true)
        let checkingAccess = screen == .settings
        if checkingAccess { downloadsStatus = nil }
        loading = checkingAccess || !bases.isEmpty
        guard loading else {
            unavailable = []
            return
        }

        let bases = self.bases
        let includeSubfolders = screen == .destinations
        let scan = Task.detached(priority: .userInitiated) { [downloadsAccess] in
            let inventory = try DestinationInventory.load(bases: bases, includeSubfolders: includeSubfolders)
            return (inventory, checkingAccess ? downloadsAccess.status() : nil)
        }
        loadTask = Task {
            let result = await withTaskCancellationHandler { await scan.result } onCancel: { scan.cancel() }
            guard !Task.isCancelled else { return }
            loading = false
            guard case .success(let (inventory, status)) = result else { return }
            downloadsStatus = status
            unavailable = inventory.unavailable
            if screen == .settings, settingsError == nil { refreshBases() }
            folders = inventory.folders
            updateMatches()
        }
    }

    func cancelScan() {
        loadTask?.cancel()
        loading = false
    }

    func search(for query: String) {
        cancelReview()
        moveError = nil
        self.query = query
        chosen = nil
        updateMatches()
    }

    func moveSelection(by step: Int) {
        if case .choosingSource(_, let files, _) = transferReview {
            moveSelection(by: step, in: files, path: \.url.path)
        } else {
            moveSelection(by: step, in: matches, path: \.id)
        }
    }

    private func moveSelection<Item>(by step: Int, in items: [Item], path: KeyPath<Item, String>) {
        guard !items.isEmpty else { return }
        guard let index = items.firstIndex(where: { $0[keyPath: path] == highlighted }) else {
            highlighted = (step < 0 ? items.last : items.first)?[keyPath: path]
            return
        }
        highlighted = items[min(max(index + step, 0), items.count - 1)][keyPath: path]
    }

    func confirmSelection() {
        chosen = matches.first { $0.id == highlighted }
    }

    private func updateMatches() {
        matches = folders.filter { $0.matches(query) }
        if !matches.contains(where: { $0.id == highlighted }) {
            highlighted = matches.first?.id
        }
    }
}

struct SourceResults: View {
    @ObservedObject var picker: FolderPicker
    let files: [Download]

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(files) { file in
                        let selected = picker.highlighted == file.url.path
                        Button {
                            picker.highlighted = file.url.path
                        } label: {
                            LauncherRow(icon: "doc", title: file.name, detail: PathSummary.folder(file.url.deletingLastPathComponent()),
                                        selected: selected, wrapsText: true)
                        }
                        .buttonStyle(.plain)
                        .help(file.url.path)
                        .accessibilityValue(file.url.path)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .id(file.url.path)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .task(id: picker.highlighted) {
                if let id = picker.highlighted { scroll.scrollTo(id) }
            }
        }
    }
}

struct DestinationResults: View {
    @ObservedObject var picker: FolderPicker
    let configure: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if !picker.unavailable.isEmpty || picker.needsWriteAccess {
                HStack(spacing: 10) {
                    LauncherGlyph(symbol: "exclamationmark.circle", tone: .warning)
                    Text(picker.needsWriteAccess ? "Reautorize as pastas que permitem apenas leitura."
                                                : "Há pastas-base indisponíveis.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Configurar pastas", action: configure)
                        .buttonStyle(LauncherButtonStyle())
                }
                .padding(8)
                .modifier(LauncherSurface())
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
            if let folder = picker.chosen {
                LauncherStatus(title: statusTitle, detail: picker.moveError ?? folder.path,
                               symbol: picker.moveError == nil ? "folder" : "exclamationmark.triangle",
                               tone: picker.moveError == nil ? .accent : .destructive, busy: picker.moving)
            } else if picker.bases.isEmpty {
                VStack(spacing: 10) {
                    LauncherGlyph(symbol: "folder.badge.plus", tone: .accent, size: 40)
                    Text("Cadastre uma pasta-base para buscar destinos.")
                        .foregroundStyle(.secondary)
                    Button("Configurar pastas", action: configure)
                        .buttonStyle(LauncherButtonStyle(kind: .primary))
                }
                .frame(maxHeight: .infinity)
            } else if picker.matches.isEmpty {
                LauncherStatus(title: emptyMessage, symbol: "folder", busy: picker.loading)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            LauncherLabel(text: "Pastas autorizadas")
                            ForEach(picker.matches) { folder in
                                row(for: folder, parent: picker.parents[folder.url.deletingLastPathComponent()])
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                    }
                    .task(id: picker.highlighted) {
                        if let id = picker.highlighted { scroll.scrollTo(id) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var statusTitle: String {
        if picker.moveError != nil { return "Movimentação interrompida" }
        return picker.moving ? "Movendo arquivo…" : "Destino selecionado"
    }

    private var emptyMessage: String {
        if picker.loading { return "Carregando destinos…" }
        if picker.unavailable.count == picker.bases.count { return "Nenhuma pasta-base está acessível." }
        return "Nenhuma pasta corresponde à busca."
    }

    private func row(for folder: DestinationFolder, parent: String?) -> some View {
        let selected = folder.id == picker.highlighted
        return Button {
            picker.highlighted = folder.id
        } label: {
            LauncherRow(icon: "folder.fill", title: folder.name, detail: parent,
                        selected: selected, wrapsText: true)
        }
        .help(folder.path)
        .accessibilityValue(folder.path)
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(folder.id)
    }
}

struct FolderSettings: View {
    @ObservedObject var picker: FolderPicker
    let selectFolder: (UUID?) -> Void
    let authorizeDownloads: () -> Void
    let done: () -> Void
    let showPaths: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                LauncherGlyph(symbol: "gearshape", tone: .accent, size: 38)
                Text("Pastas autorizadas")
                    .font(.system(size: 18, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
            }
            .padding(18)
            Divider().opacity(0.6)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if let error = picker.settingsError {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                    LauncherLabel(text: "Origem padrão")
                    downloadsRow
                    LauncherLabel(text: "Origens, destinos e busca")
                        .padding(.top, 8)
                    Text("A busca inclui subpastas. Revogar preserva os arquivos. Uma pasta ainda pode ser acessada por outra autorização que a inclua.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    let parents = PathSummary.folders(picker.bases.map { URL(filePath: $0.path, directoryHint: .isDirectory).deletingLastPathComponent() })
                    ForEach(picker.bases) { base in
                        folderRow(base, parents: parents)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
            }
            Divider().opacity(0.6)
            HStack {
                LauncherShortcutButton(title: "Voltar", key: .escape, action: done)
                Spacer()
                if !picker.bases.isEmpty || picker.downloadsStatus == .available {
                    LauncherShortcutButton(title: "Ver caminhos", key: .paths, action: showPaths)
                }
                LauncherShortcutButton(title: "Adicionar pastas…", key: .open, primary: true) {
                    selectFolder(nil)
                }
                .help("Escolher uma ou mais pastas no macOS (⌘O)")
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 56)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var downloadsRow: some View {
        HStack(spacing: 10) {
            LauncherGlyph(symbol: "arrow.down.circle", tone: .accent)
            VStack(alignment: .leading, spacing: 3) {
                Text("Downloads").font(.system(size: 13, weight: .medium))
                Group {
                    switch picker.downloadsStatus {
                    case .available: Text("Acesso autorizado")
                    case .notAuthorized: Text("Sem autorização")
                    case .unavailable: Text("Acesso indisponível")
                    case nil: Text("Verificando acesso…")
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            Spacer()
            if let status = picker.downloadsStatus {
                if status != .available {
                    Button("Autorizar…", action: authorizeDownloads)
                        .buttonStyle(LauncherButtonStyle())
                        .accessibilityLabel("Autorizar Downloads")
                }
                if status != .notAuthorized {
                    Button("Revogar") { picker.revokeDownloads() }
                        .buttonStyle(LauncherButtonStyle())
                        .accessibilityLabel("Revogar acesso à origem Downloads")
                }
            }
        }
        .padding(10)
        .modifier(LauncherSurface())
    }

    private func folderRow(_ base: FolderBase, parents: [URL: String]) -> some View {
        let url = URL(filePath: base.path, directoryHint: .isDirectory)
        let unavailable = picker.unavailable.contains(base.id)
        return HStack(spacing: 10) {
            LauncherGlyph(symbol: "folder.fill", tone: .accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(url.lastPathComponent)
                    .font(.system(size: 13, weight: .medium))
                Text(parents[url.deletingLastPathComponent()] ?? base.path)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                if unavailable || !base.allowsWriting {
                    Label(unavailable ? "Indisponível" : "Somente leitura", systemImage: "exclamationmark.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .help(base.path)
            .accessibilityElement(children: .combine)
            .accessibilityValue(base.path)
            Spacer(minLength: 4)
            if (!base.allowsWriting || unavailable) && base.path.hasPrefix("/") {
                Button("Reautorizar…") { selectFolder(base.id) }
                    .buttonStyle(LauncherButtonStyle())
                    .accessibilityLabel("Reautorizar \(base.path)")
            }
            Button("Revogar") { picker.remove(base) }
                .buttonStyle(LauncherButtonStyle())
                .accessibilityLabel("Revogar acesso a \(base.path)")
        }
        .padding(10)
        .modifier(LauncherSurface())
    }
}
