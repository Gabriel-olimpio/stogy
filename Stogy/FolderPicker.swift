import StogyCore
import SwiftUI

@MainActor
final class FolderPicker: ObservableObject {
    enum Screen {
        case downloads, destinations, settings
    }

    enum ReviewedTransfer: Sendable {
        case move(MovePlan, baseID: UUID)
        case copy(CopyPlan, baseID: UUID)
        case rename(RenamePlan)

        var action: FileCommand.Action {
            switch self {
            case .move: .move
            case .copy: .copy
            case .rename: .rename
            }
        }

        var paths: (source: URL, destination: URL) {
            switch self {
            case .move(let plan, _): (plan.source, plan.destination)
            case .copy(let plan, _): (plan.source, plan.destination)
            case .rename(let plan): (plan.source, plan.destination)
            }
        }

        func execute(using bases: [FolderBase]) throws -> URL {
            switch self {
            case .move(let plan, let baseID):
                try withDestinationScope(in: bases, id: baseID) {
                    try moveFile(plan, approved: true, withinDestination: $0)
                }
            case .copy(let plan, let baseID):
                try withDestinationScope(in: bases, id: baseID) {
                    try copyFile(plan, approved: true, withinDestination: $0)
                }
            case .rename(let plan):
                try renameFile(plan, approved: true)
            }
        }

        private func withDestinationScope(
            in bases: [FolderBase], id: UUID, _ operation: (URL) throws -> URL
        ) throws -> URL {
            guard let base = bases.first(where: { $0.id == id }), base.allowsWriting else {
                throw CommandLookupError.destinationNeedsWriteAccess
            }
            let root = try base.openScope()
            defer { root.stopAccessingSecurityScopedResource() }
            return try operation(root)
        }
    }

    private enum CommandResolution: Sendable {
        case rename(RenamePlan)
        case destinations(Download, [DestinationFolder], unavailable: Set<UUID>)
    }

    enum TransferReview {
        case resolvingCommand(FileCommand.Action)
        case choosingDestination(name: String, source: Download, action: FileCommand.Action)
        case preparing
        case ready(ReviewedTransfer)
        case executing(FileCommand.Action)
        case completed(URL, FileCommand.Action)
        case failed(String)
    }

    @Published var screen: Screen = .downloads
    @Published private(set) var bases: [FolderBase]
    @Published private(set) var unavailable: Set<UUID> = []
    @Published private(set) var matches: [DestinationFolder] = []
    @Published private(set) var loading = false
    @Published var highlighted: String?
    @Published var chosen: DestinationFolder?
    @Published var settingsError: String?
    @Published var moveError: String?
    @Published private(set) var moving = false
    @Published private(set) var transferReview: TransferReview?
    @Published private(set) var commandText: String?

    var needsWriteAccess: Bool { bases.contains { !$0.allowsWriting } }

    func reviewMove(_ download: Download, from downloadsDirectory: URL?) {
        guard screen == .destinations, transferReview == nil, !loading, !moving, let folder = chosen else { return }
        prepareReview(download, in: folder, from: downloadsDirectory, action: .move)
    }

    func resolveCommand(_ text: String, from downloadsDirectory: URL?) {
        guard screen == .destinations, transferReview == nil, !moving else { return }
        cancelScan()
        chosen = nil
        highlighted = nil
        unavailable = []
        commandText = text
        guard let command = try? FileCommand(parsing: text) else {
            let example = (FileCommand.action(in: text) ?? .move).example
            transferReview = .failed("Use nomes completos entre aspas, no formato \(example).")
            return
        }

        transferReview = .resolvingCommand(command.action)
        let bases = self.bases
        let work = Task.detached(priority: .userInitiated) { () throws -> CommandResolution in
            let files = try Download.list(in: downloadsDirectory).filter { $0.name == command.filename }
            guard let file = files.first else { throw CommandLookupError.missingFile }
            guard files.count == 1 else { throw CommandLookupError.ambiguousFile }
            try Task.checkCancellation()
            if command.action == .rename {
                let sourceRoot = try Download.directory(downloadsDirectory)
                return .rename(try prepareRename(from: file.url, toName: command.targetName, within: sourceRoot))
            }
            let inventory = try DestinationInventory.load(bases: bases, includeSubfolders: true)
            let destinations = inventory.folders.filter { $0.name == command.targetName }
            guard !destinations.isEmpty else { throw CommandLookupError.missingDestination }
            return .destinations(file, destinations, unavailable: inventory.unavailable)
        }
        reviewTask = Task {
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            switch result {
            case .success(.rename(let plan)):
                transferReview = .ready(.rename(plan))
            case .success(.destinations(let file, let destinations, let unavailable)):
                self.unavailable = unavailable
                if destinations.count == 1, let folder = destinations.first {
                    prepareReview(file, in: folder, from: downloadsDirectory, action: command.action)
                } else {
                    matches = destinations
                    transferReview = .choosingDestination(name: command.targetName, source: file, action: command.action)
                }
            case .failure(let error):
                let fallback = command.action == .rename
                    ? "Não foi possível preparar a renomeação." : "Não foi possível localizar o arquivo e a pasta."
                transferReview = .failed(Self.transferMessage(for: error, action: command.action, fallback: fallback))
            }
        }
    }

    func reviewCommandDestination(from downloadsDirectory: URL?) {
        guard case .choosingDestination(_, let source, let action) = transferReview,
              let folder = matches.first(where: { $0.id == highlighted }) else { return }
        prepareReview(source, in: folder, from: downloadsDirectory, action: action)
    }

    private enum CommandLookupError: Error {
        case missingFile
        case ambiguousFile
        case missingDestination
        case destinationNeedsWriteAccess
    }

    private func prepareReview(
        _ download: Download, in folder: DestinationFolder, from downloadsDirectory: URL?, action: FileCommand.Action
    ) {
        chosen = folder
        guard let base = bases.first(where: { $0.id == folder.baseID }), base.allowsWriting else {
            transferReview = .failed("Recadastre a pasta de destino para autorizar o acesso de escrita.")
            return
        }
        transferReview = .preparing
        let work = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let sourceRoot = try Download.directory(downloadsDirectory)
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
            case .rename:
                // Commands that rename are resolved in Downloads, without a destination folder choice.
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

    func confirmReview() {
        guard screen == .destinations, !loading, !moving, case .ready(let plan) = transferReview else { return }

        transferReview = .executing(plan.action)
        let bases = self.bases
        runFileOperation({ try plan.execute(using: bases) }) { result in
            switch result {
            case .success(let destination): self.transferReview = .completed(destination, plan.action)
            case .failure(let error):
                self.transferReview = .failed(Self.transferMessage(for: error, action: plan.action, fallback: "Não foi possível concluir a operação."))
            }
        }
    }

    func cancelReview() {
        reviewTask?.cancel()
        reviewTask = nil
        transferReview = nil
        commandText = nil
    }

    private static func transferMessage(for error: any Error, action: FileCommand.Action, fallback: String) -> String {
        switch error {
        case CommandLookupError.missingFile:
            "Arquivo não encontrado em Downloads. Confira o nome completo, incluindo a extensão."
        case CommandLookupError.ambiguousFile:
            "Há mais de um arquivo com esse nome. Escolha o arquivo pela busca de Downloads."
        case CommandLookupError.missingDestination:
            "Pasta não encontrada entre os destinos autorizados. Confira o nome ou cadastre a pasta."
        case CommandLookupError.destinationNeedsWriteAccess:
            "Recadastre a pasta de destino para autorizar o acesso de escrita."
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
        case let failure as CopyError:
            switch failure {
            case .stagingFileChanged: "O arquivo temporário da cópia mudou. Revise a operação novamente."
            case .stagingCleanupFailed: "A cópia foi interrompida. Pode haver um arquivo temporário no destino."
            }
        case let denied as CocoaError where [.fileReadNoPermission, .fileWriteNoPermission].contains(denied.code):
            action == .rename
                ? "Sem acesso ao arquivo. Confira as permissões da pasta Downloads e do arquivo."
                : "Sem acesso ao arquivo ou à pasta. Confira a autorização em Configurar pastas."
        case let denied as POSIXError where denied.code == .EPERM || denied.code == .EACCES:
            action == .rename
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
    private let bookmarks: FolderBookmarkStore
    private var folders: [DestinationFolder] = []
    private var loadTask: Task<Void, Never>?
    private var reviewTask: Task<Void, Never>?

    init(
        defaults: UserDefaults = .standard,
        bookmarks: FolderBookmarkStore = FolderBookmarkStore(
            directory: URL.applicationSupportDirectory
                .appendingPathComponent("Stogy/Bookmarks", isDirectory: true)
        )
    ) {
        self.defaults = defaults
        self.bookmarks = bookmarks
        bases = FolderBase.load(from: defaults)
        refreshBases()
    }

    func register(_ url: URL, replacing id: UUID?) {
        let path = url.standardizedFileURL.path
        guard !bases.contains(where: { $0.path == path && $0.id != id }) else {
            settingsError = "Essa pasta já está cadastrada."
            return
        }
        do {
            let legacy = FolderBase.load(from: defaults)
            let identifier = id ?? UUID()
            try bookmarks.save(url, as: identifier)
            if legacy.contains(where: { $0.id == identifier }) {
                try FolderBase.save(legacy.filter { $0.id != identifier }, in: defaults)
            }
            refreshBases()
            reload()
        } catch {
            settingsError = "Não foi possível guardar o acesso a essa pasta."
        }
    }

    func remove(_ base: FolderBase) {
        do {
            let legacy = FolderBase.load(from: defaults)
            if legacy.contains(where: { $0.id == base.id }) {
                try FolderBase.save(legacy.filter { $0.id != base.id }, in: defaults)
            }
            if base.store != nil { try bookmarks.remove(base.id) }
            refreshBases()
            reload()
        } catch {
            settingsError = "Não foi possível remover a pasta da lista."
        }
    }

    private func refreshBases() {
        do {
            let saved = try bookmarks.savedFolders().map { folder in
                FolderBase(id: folder.id, path: folder.path ?? "Pasta sem identificação",
                           bookmark: nil, writable: true, store: bookmarks)
            }
            let ids = Set(saved.map(\.id))
            bases = (saved + FolderBase.load(from: defaults).filter { !ids.contains($0.id) })
                .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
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
        loading = !bases.isEmpty
        guard loading else {
            unavailable = []
            return
        }

        let bases = self.bases
        let includeSubfolders = screen == .destinations
        let scan = Task.detached(priority: .userInitiated) {
            try DestinationInventory.load(bases: bases, includeSubfolders: includeSubfolders)
        }
        loadTask = Task {
            let result = await withTaskCancellationHandler { await scan.result } onCancel: { scan.cancel() }
            guard !Task.isCancelled else { return }
            loading = false
            guard case .success(let inventory) = result else { return }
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
        guard !matches.isEmpty else { return }
        guard let index = matches.firstIndex(where: { $0.id == highlighted }) else {
            highlighted = step < 0 ? matches.last?.id : matches.first?.id
            return
        }
        highlighted = matches[min(max(index + step, 0), matches.count - 1)].id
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

struct DestinationResults: View {
    @ObservedObject var picker: FolderPicker
    let configure: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            if !picker.loading && (!picker.unavailable.isEmpty || picker.needsWriteAccess) {
                HStack {
                    Text(picker.needsWriteAccess ? "Recadastre as pastas-base com acesso só de leitura."
                                                : "Há pastas-base indisponíveis.").foregroundStyle(.secondary)
                    Button("Configurar pastas", action: configure)
                }
                .padding(.top, 8)
            }
            if let folder = picker.chosen {
                VStack(spacing: 8) {
                    Text("Destino selecionado").foregroundStyle(.secondary)
                    Text(folder.name).font(.headline)
                    Text(folder.path).textSelection(.enabled)
                    if picker.moving {
                        ProgressView("Movendo…").controlSize(.small)
                    }
                    if let error = picker.moveError {
                        Text(error).foregroundStyle(.red)
                    }
                }
                .padding(16)
                .frame(maxHeight: .infinity)
            } else if picker.bases.isEmpty {
                VStack(spacing: 8) {
                    Text("Cadastre uma pasta-base para buscar destinos.")
                    Button("Configurar pastas", action: configure)
                }
                .frame(maxHeight: .infinity)
            } else if picker.matches.isEmpty {
                Text(emptyMessage).foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(picker.matches) { folder in
                                row(for: folder)
                            }
                        }
                        .padding(8)
                    }
                    .task(id: picker.highlighted) {
                        if let id = picker.highlighted { scroll.scrollTo(id) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            VStack(alignment: .leading, spacing: 2) {
                Label(folder.name, systemImage: "folder")
                Text(folder.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .truncationMode(.middle)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? Color.accentColor.opacity(0.2) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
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
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Pastas-base").font(.headline)
                Spacer()
                Button("Adicionar pasta") { selectFolder(nil) }
                Button("Voltar", action: done)
            }
            if let error = picker.settingsError {
                Text(error).foregroundStyle(.red)
            }
            if picker.bases.isEmpty {
                Text("As pastas cadastradas e suas subpastas aparecem na busca de destinos.")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(picker.bases) { base in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(base.path).lineLimit(2).truncationMode(.middle)
                                    if !base.allowsWriting {
                                        Text("Recadastre para permitir movimentos").font(.caption).foregroundStyle(.secondary)
                                    } else if picker.unavailable.contains(base.id) {
                                        Text("Pasta indisponível").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .help(base.path)
                                Spacer()
                                if !base.allowsWriting || picker.unavailable.contains(base.id) {
                                    Button("Recadastrar") { selectFolder(base.id) }
                                }
                                Button("Remover") { picker.remove(base) }
                                    .accessibilityLabel("Remover \(base.path)")
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
