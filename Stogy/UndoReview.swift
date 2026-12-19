import StogyCore
import SwiftUI

struct UndoReview: View {
    enum Phase {
        case preparing
        case ready(HistoryUndoPreview)
        case executing
        case completed
        case failed(String)
    }

    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.preparing
    let history: OperationHistory
    let entry: OperationHistoryEntry

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch phase {
                case .preparing:
                    LauncherStatus(title: "Preparando a prévia…", symbol: "arrow.uturn.backward", busy: true)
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
        .interactiveDismissDisabled(isExecuting)
        .task {
            do {
                let preview = try await history.prepareUndo(for: entry)
                if !Task.isCancelled { phase = .ready(preview) }
            } catch {
                if !Task.isCancelled { phase = .failed(message(for: error)) }
            }
        }
    }

    private var isCopy: Bool { entry.action == .copy }

    private var confirmationTitle: String {
        switch entry.action {
        case .copy: "Enviar cópia ao Lixo"
        case .rename: "Restaurar nome original"
        default: "Devolver arquivo"
        }
    }

    private var progressTitle: String {
        switch entry.action {
        case .copy: "Enviando cópia ao Lixo…"
        case .rename: "Restaurando nome original…"
        default: "Devolvendo arquivo…"
        }
    }

    private var isExecuting: Bool {
        if case .executing = phase { return true }
        return false
    }

    private func confirm(_ preview: HistoryUndoPreview) {
        guard case .ready = phase else { return }
        phase = .executing
        Task {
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
        case MoveError.destinationOccupied:
            "Já existe um item com esse nome na pasta original."
        case MoveError.invalidSource, MoveError.sourceChanged:
            switch entry.action {
            case .copy: "O original, a cópia ou a pasta que os contém mudou desde a operação."
            case .rename: "O arquivo renomeado ou a pasta que o contém mudou desde a operação."
            default: "O arquivo movido ou a pasta que o contém mudou desde a operação."
            }
        case MoveError.destinationChanged, MoveError.invalidDestinationDirectory:
            isCopy ? "A pasta da cópia mudou ou está indisponível."
                : "A pasta original mudou ou está indisponível."
        case MoveError.approvalRequired:
            "Abra uma nova prévia antes de confirmar."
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
        case .trash: nil
        }
    }

    var undoneTitle: String? {
        switch self {
        case .move: "Movimentação desfeita"
        case .copy: "Cópia desfeita"
        case .rename: "Renomeação desfeita"
        case .trash: nil
        }
    }
}
