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
                                            title: "Desfazer movimentação")
                    case .copy(let copy):
                        TransferPreviewView(action: .trash, source: copy.copy, destination: nil,
                                            title: "Desfazer cópia", preservedOriginal: copy.original)
                    }
                case .executing:
                    LauncherStatus(title: isCopy ? "Enviando cópia ao Lixo…" : "Devolvendo arquivo…", symbol: "arrow.uturn.backward", busy: true)
                case .completed:
                    LauncherStatus(title: isCopy ? "Cópia desfeita" : "Movimentação desfeita", symbol: "checkmark", tone: .success)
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
                    Button(isCopy ? "Enviar cópia ao Lixo" : "Devolver arquivo",
                           role: isCopy ? .destructive : nil) { confirm(preview) }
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
            isCopy ? "O original, a cópia ou a pasta que os contém mudou desde a operação."
                : "O arquivo movido ou a pasta que o contém mudou desde a operação."
        case MoveError.destinationChanged, MoveError.invalidDestinationDirectory:
            isCopy ? "A pasta da cópia mudou ou está indisponível."
                : "A pasta original mudou ou está indisponível."
        case MoveError.approvalRequired:
            "Abra uma nova prévia antes de confirmar."
        case let error as TrashError:
            error.localizedDescription
        default:
            "Confira se as pastas continuam disponíveis e autorizadas em Configurar pastas."
        }
    }
}
