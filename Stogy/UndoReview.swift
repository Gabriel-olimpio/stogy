import AppKit
import StogyCore
import SwiftUI

struct UndoReview: View {
    enum Phase {
        case preparing
        case needsTrashAccess(URL)
        case ready(HistoryUndoPreview)
        case executing
        case completed
        case failed(String)
    }

    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.preparing
    @State private var trashAccess: TrashFolderAccess?
    @State private var choosingTrashFolder = false
    let history: OperationHistory
    let entry: OperationHistoryEntry

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch phase {
                case .preparing:
                    LauncherStatus(title: "Preparando a prévia…", symbol: "arrow.uturn.backward", busy: true)
                case .needsTrashAccess(let folder):
                    LauncherStatus(title: "Autorize o acesso ao Lixo",
                                   detail: "Selecione a pasta indicada para conferir o arquivo.\n\(folder.path)",
                                   symbol: "folder.badge.questionmark")
                case .ready(let preview):
                    switch preview.operation {
                    case .move(let move):
                        TransferPreviewView(action: .move, source: move.source, destination: move.destination,
                                            title: entry.action?.undoTitle)
                    case .copy(let copy):
                        TransferPreviewView(action: .trash, source: copy.copy, destination: nil,
                                            title: entry.action?.undoTitle, preservedOriginal: copy.original)
                    case .rename(let rename):
                        TransferPreviewView(action: .rename, source: rename.source, destination: rename.destination,
                                            title: entry.action?.undoTitle, restoresOriginalName: true)
                    case .trash(let restore):
                        TransferPreviewView(action: .trash, source: restore.source, destination: restore.destination,
                                            title: entry.action?.undoTitle)
                    }
                case .executing:
                    LauncherStatus(title: progressTitle, symbol: "arrow.uturn.backward", busy: true)
                case .completed:
                    LauncherStatus(title: entry.action?.undoneTitle ?? "Operação desfeita", symbol: "checkmark", tone: .success)
                case .failed(let message):
                    LauncherStatus(title: "Não foi possível desfazer a operação", detail: message,
                                   symbol: "exclamationmark.triangle", tone: .warning)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            HStack {
                Spacer()
                switch phase {
                case .ready(let preview):
                    Button("Cancelar") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button(confirmationTitle, role: isCopy ? .destructive : nil) { confirm(preview) }
                        .buttonStyle(LauncherButtonStyle(kind: isCopy ? .destructive : .primary))
                case .needsTrashAccess(let folder):
                    Button("Cancelar") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Selecionar pasta do Lixo") { Task { await chooseTrashFolder(folder) } }
                        .buttonStyle(LauncherButtonStyle(kind: .primary))
                        .disabled(choosingTrashFolder)
                case .preparing:
                    Button("Cancelar") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                case .completed, .failed:
                    Button("Fechar") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                case .executing:
                    EmptyView()
                }
            }
            .padding(14)
        }
        .frame(width: 510, height: 330)
        .interactiveDismissDisabled(isExecuting || choosingTrashFolder)
        .task { await prepare() }
        .onDisappear { trashAccess = nil }
    }

    private var isCopy: Bool { entry.action == .copy }

    private var confirmationTitle: String {
        switch entry.action {
        case .copy: "Enviar cópia ao Lixo"
        case .rename: "Restaurar nome original"
        case .trash: "Restaurar arquivo"
        default: "Devolver arquivo"
        }
    }

    private var progressTitle: String {
        switch entry.action {
        case .copy: "Enviando cópia ao Lixo…"
        case .rename: "Restaurando nome original…"
        case .trash: "Restaurando arquivo…"
        default: "Devolvendo arquivo…"
        }
    }

    private var isExecuting: Bool {
        if case .executing = phase { return true }
        return false
    }

    private func prepare() async {
        do {
            let preview = try await history.prepareUndo(for: entry)
            if !Task.isCancelled { phase = .ready(preview) }
        } catch HistoryUndoError.trashAccessRequired(let folder) where trashAccess == nil {
            if !Task.isCancelled { phase = .needsTrashAccess(folder) }
        } catch {
            if !Task.isCancelled { phase = .failed(message(for: error)) }
        }
    }

    private func chooseTrashFolder(_ expected: URL) async {
        guard !choosingTrashFolder else { return }
        choosingTrashFolder = true
        defer { choosingTrashFolder = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.resolvesAliases = false
        panel.showsHiddenFiles = true
        panel.directoryURL = expected
        panel.message = "Selecione a pasta do Lixo indicada para conferir o arquivo."
        panel.prompt = "Autorizar pasta"
        guard await panel.begin() == .OK, let selection = panel.url else { return }
        let access = TrashFolderAccess(url: selection)
        guard selection.standardizedFileURL.path.utf8.elementsEqual(expected.standardizedFileURL.path.utf8) else {
            phase = .failed("A pasta escolhida é diferente do local registrado no histórico.")
            return
        }
        trashAccess = access
        phase = .preparing
        await prepare()
    }

    private func confirm(_ preview: HistoryUndoPreview) {
        guard case .ready = phase else { return }
        phase = .executing
        let access = trashAccess
        Task {
            defer {
                trashAccess = nil
                withExtendedLifetime(access) {}
            }
            do {
                try await history.undo(preview, for: entry, approved: true)
                phase = .completed
            } catch {
                phase = .failed(message(for: error))
            }
        }
    }

    private func message(for error: any Error) -> String {
        switch error {
        case let failure as DownloadsAccess.Failure:
            failure.localizedDescription
        case MoveError.destinationOccupied:
            "Já existe um item com esse nome na pasta original."
        case MoveError.invalidSource, MoveError.sourceChanged:
            switch entry.action {
            case .copy: "O original, a cópia ou a pasta que os contém mudou desde a operação."
            case .rename: "O arquivo renomeado ou a pasta que o contém mudou desde a operação."
            case .trash: "O arquivo não está mais no local registrado ou foi modificado no Lixo."
            default: "O arquivo movido ou a pasta que o contém mudou desde a operação."
            }
        case MoveError.destinationChanged, MoveError.invalidDestinationDirectory:
            isCopy ? "A pasta da cópia mudou ou está indisponível."
                : "A pasta original mudou ou está indisponível."
        case MoveError.approvalRequired:
            "Abra uma nova prévia antes de confirmar."
        case HistoryUndoError.trashAccessRequired:
            "O macOS não concedeu acesso ao arquivo no Lixo ou à pasta original."
        case let error as POSIXError where entry.action == .trash && (error.code == .EACCES || error.code == .EPERM):
            "O macOS não concedeu acesso ao arquivo no Lixo ou à pasta original."
        case let error as TrashError:
            error.localizedDescription
        default:
            entry.action == .rename ? "Confira se Downloads está disponível e se o Stogy tem acesso à pasta."
                : "Confira se as pastas continuam disponíveis e autorizadas em Configurar pastas."
        }
    }
}

extension FileCommand.Action {
    var undoTitle: String? {
        switch self {
        case .move: "Desfazer movimentação"
        case .copy: "Desfazer cópia"
        case .rename: "Desfazer renomeação"
        case .trash: "Restaurar do Lixo"
        }
    }

    var undoneTitle: String? {
        switch self {
        case .move: "Movimentação desfeita"
        case .copy: "Cópia desfeita"
        case .rename: "Renomeação desfeita"
        case .trash: "Arquivo restaurado"
        }
    }
}

private final class TrashFolderAccess {
    let url: URL

    init(url: URL) { self.url = url }

    deinit { url.stopAccessingSecurityScopedResource() }
}
