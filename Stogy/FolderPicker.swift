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
        case sources([Download])
        case review(ReviewedTransfer)
        case destinations(Download, [DestinationFolder], unavailable: Set<UUID>)
    }

    enum TransferReview {
        case interpreting
        case interpretationFailed(String)
        case resolvingCommand(FileCommand.Action)
        case choosingSource(command: FileCommand, files: [Download])
        case choosingDestination(name: String, source: Download, action: FileCommand.Action)
        case missingDestination(String)
        case preparing
        case ready(ReviewedTransfer)
        case executing(FileCommand.Action)
        case completed(URL?, FileCommand.Action)
        case failed(String)
    }

    @Published var screen: Screen = .downloads
    @Published private(set) var bases: [FolderBase]
    @Published private(set) var unavailable: Set<UUID> = []
    @Published private(set) var matches: [DestinationFolder] = []
    @Published private(set) var loading = false
    @Published var highlighted: String?
    @Published var chosen: DestinationFolder?
    @Published private(set) var downloadsStatus: DownloadsAccess.Status?
    @Published var settingsError: String?
    @Published var moveError: String?
    @Published private(set) var moving = false
    @Published private(set) var transferReview: TransferReview?
    @Published private(set) var commandText: String?

    var needsWriteAccess: Bool { bases.contains { !$0.allowsWriting } }

    var isChoosingCandidate: Bool {
        switch transferReview {
        case .choosingSource, .choosingDestination: true
        default: false
        }
    }

    func reviewMove(_ download: Download) {
        guard screen == .destinations, transferReview == nil, !loading, !moving, let folder = chosen else { return }
        prepareReview(download, in: folder, action: .move)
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
        } catch FileCommand.ParseError.invalidName {
            transferReview = .failed("Use o nome do arquivo e da pasta, sem caminhos.")
        } catch {
            let example = FileCommand.example(for: text) ?? FileCommand.Action.move.example
            transferReview = .failed("Informe um arquivo de Downloads por vez. Use aspas em nomes com “para” ou “to”.\n\(example)")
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

    private func resolve(_ command: FileCommand, selectedFile: Download? = nil) {
        highlighted = nil
        transferReview = .resolvingCommand(command.action)
        let bases = self.bases
        let work = Task.detached(priority: .userInitiated) { [downloadsAccess] () throws -> CommandResolution in
            let sourceRoot = try downloadsAccess.openScope()
            defer { sourceRoot.stopAccessingSecurityScopedResource() }
            let file: Download
            if let selectedFile {
                file = selectedFile
            } else {
                let downloads = try Download.list(in: sourceRoot)
                switch matchSourceFile(command.filename, in: downloads, by: \.name) {
                case .missing: throw CommandLookupError.missingFile
                case .choices(let files): return .sources(files)
                case .unique(let match): file = match
                }
            }
            try Task.checkCancellation()
            switch command.action {
            case .rename:
                return .review(.rename(try prepareRename(from: file.url, toName: command.targetName, within: sourceRoot)))
            case .trash:
                return .review(.trash(try prepareTrash(from: file.url, within: sourceRoot)))
            case .move, .copy:
                break
            }
            let inventory = try DestinationInventory.load(bases: bases, includeSubfolders: true)
            let destinations = matchingFullName(command.targetName, in: inventory.folders, by: \.name)
            return .destinations(file, destinations, unavailable: inventory.unavailable)
        }
        reviewTask = Task {
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            switch result {
            case .success(.sources(let files)):
                transferReview = .choosingSource(command: command, files: files)
            case .success(.review(let plan)):
                transferReview = .ready(plan)
            case .success(.destinations(let file, let destinations, let unavailable)):
                self.unavailable = unavailable
                if destinations.isEmpty {
                    transferReview = .missingDestination(command.targetName)
                } else if destinations.count == 1, let folder = destinations.first {
                    prepareReview(file, in: folder, action: command.action)
                } else {
                    matches = destinations
                    transferReview = .choosingDestination(name: command.targetName, source: file, action: command.action)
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
        case .choosingSource(let command, let files):
            guard let file = files.first(where: { $0.url.path == highlighted }) else { return }
            resolve(command, selectedFile: file)
        case .choosingDestination(_, let source, let action):
            guard let folder = matches.first(where: { $0.id == highlighted }) else { return }
            prepareReview(source, in: folder, action: action)
        default: return
        }
    }

    private enum CommandLookupError: Error {
        case missingFile
        case destinationNeedsWriteAccess
    }

    private func prepareReview(
        _ download: Download, in folder: DestinationFolder, action: FileCommand.Action
    ) {
        chosen = folder
        guard let base = bases.first(where: { $0.id == folder.baseID }), base.allowsWriting else {
            transferReview = .failed("Reautorize a pasta de destino em Configurar pastas e revise a operação novamente.")
            return
        }
        transferReview = .preparing
        let work = Task.detached(priority: .userInitiated) { [downloadsAccess] in
            try Task.checkCancellation()
            let sourceRoot = try downloadsAccess.openScope()
            defer { sourceRoot.stopAccessingSecurityScopedResource() }
            let destinationRoot = try base.openScope()
            defer { destinationRoot.stopAccessingSecurityScopedResource() }
            switch action {
            case .move:
                let plan = try prepareMove(from: download.url, into: folder.url, withinSource: sourceRoot,
                                           withinDestination: destinationRoot)
                return ReviewedTransfer.move(plan, baseID: base.id)
            case .copy:
                let plan = try prepareCopy(from: download.url, into: folder.url, withinSource: sourceRoot,
                                           withinDestination: destinationRoot)
                return ReviewedTransfer.copy(plan, baseID: base.id)
            case .rename, .trash:
                // These commands only resolve the source file in Downloads.
                throw FileCommand.ParseError.invalidSyntax
            }
        }
        reviewTask = Task {
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            switch result {
            case .success(let plan): transferReview = .ready(plan)
            case .failure(let error):
                transferReview = .failed(Self.transferMessage(for: error, action: action, fallback: "Não foi possível preparar a prévia."))
            }
        }
    }

    func confirmReview(destructive: Bool = false) {
        guard screen == .destinations, !loading, !moving, case .ready(let plan) = transferReview,
              (plan.action == .trash) == destructive else { return }

        transferReview = .executing(plan.action)
        let bases = self.bases
        let sendToTrash = self.sendToTrash
        runFileOperation({ [downloadsAccess] in
            let root = try downloadsAccess.openScope()
            defer { root.stopAccessingSecurityScopedResource() }
            guard plan.paths.source.deletingLastPathComponent().path == root.path else {
                throw DownloadsAccess.Failure.unavailable
            }
            return try plan.execute(using: bases, sendToTrash: sendToTrash)
        }) { result in
            switch result {
            case .success(let completed):
                self.history?.record(action: plan.action, source: plan.paths.source,
                                     destination: completed.destination, undoReceipt: completed.undoReceipt)
                self.transferReview = .completed(completed.destination, plan.action)
            case .failure(let error):
                self.transferReview = .failed(Self.transferMessage(for: error, action: plan.action, fallback: "Não foi possível concluir a operação."))
            }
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
        case CommandLookupError.missingFile:
            "Arquivo não encontrado em Downloads. Tente outro trecho do nome ou confira a pasta de origem."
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
                ? "Sem acesso ao arquivo. Confira as permissões da pasta Downloads e do arquivo."
                : "Sem acesso ao arquivo ou à pasta. Confira a autorização em Configurar pastas."
        case let denied as POSIXError where denied.code == .EPERM || denied.code == .EACCES:
            action == .rename || action == .trash
                ? "Sem acesso ao arquivo. Confira as permissões da pasta Downloads e do arquivo."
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

    func authorizeDestination(_ url: URL) {
        guard case .missingDestination(let name) = transferReview, !moving else { return }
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

    func reload() {
        cancelReview()
        cancelScan()
        moveError = nil
        folders = []
        matches = []
        highlighted = nil
        chosen = nil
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
        if case .choosingSource(_, let files) = transferReview {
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
                            LauncherRow(icon: "doc", title: file.name, detail: file.url.path,
                                        selected: selected, wrapsText: true)
                        }
                        .buttonStyle(.plain)
                        .help(file.url.path)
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
                            LauncherLabel(text: "Pastas de destino")
                            ForEach(picker.matches) { folder in
                                row(for: folder)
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

    private func row(for folder: DestinationFolder) -> some View {
        let selected = folder.id == picker.highlighted
        return Button {
            picker.highlighted = folder.id
        } label: {
            LauncherRow(icon: "folder.fill", title: folder.name, detail: folder.path,
                        selected: selected, wrapsText: true)
        }
        .help(folder.path)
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
                    LauncherLabel(text: "Origem dos comandos")
                    downloadsRow
                    LauncherLabel(text: "Busca e destinos")
                        .padding(.top, 8)
                    Text("A busca inclui subpastas. Revogar preserva os arquivos. Uma pasta ainda pode ser acessada por outra autorização que a inclua.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    ForEach(picker.bases) { base in
                        folderRow(base)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
            }
            Divider().opacity(0.6)
            HStack {
                Button("Voltar", action: done).buttonStyle(LauncherButtonStyle())
                Spacer()
                Button {
                    selectFolder(nil)
                } label: {
                    Label("Adicionar pastas…", systemImage: "plus")
                }
                .buttonStyle(LauncherButtonStyle(kind: .primary))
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

    private func folderRow(_ base: FolderBase) -> some View {
        let unavailable = picker.unavailable.contains(base.id)
        return HStack(spacing: 10) {
            LauncherGlyph(symbol: "folder.fill", tone: .accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(URL(fileURLWithPath: base.path).lastPathComponent)
                    .font(.system(size: 13, weight: .medium))
                Text(base.path)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                if unavailable || !base.allowsWriting {
                    Label(unavailable ? "Indisponível" : "Somente leitura", systemImage: "exclamationmark.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(2)
            .truncationMode(.middle)
            .help(base.path)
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
