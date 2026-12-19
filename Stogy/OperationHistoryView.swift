import StogyCore
import SwiftData
import SwiftUI

struct OperationHistoryView: View {
    @ObservedObject var history: OperationHistory
    @State private var container: ModelContainer?
    @State private var failedToOpen = false

    var body: some View {
        VStack(spacing: 0) {
            if history.hasUnrecordedOperations {
                Label("Algumas alterações não puderam ser salvas no histórico.", systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                Divider()
            }
            Group {
                if let container {
                    OperationHistoryList(history: history).modelContainer(container)
                } else if failedToOpen {
                    ContentUnavailableView {
                        Label("Histórico indisponível", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Tentar novamente", action: load)
                    }
                } else {
                    ProgressView("Abrindo histórico…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 460, minHeight: 300)
        .task { load() }
    }

    private func load() {
        do {
            container = try history.open()
            failedToOpen = false
        } catch {
            failedToOpen = true
        }
    }
}

private struct OperationHistoryList: View {
    let history: OperationHistory
    @State private var undoEntry: OperationHistoryEntry?
    @Query(sort: \OperationHistoryEntry.completedAt, order: .reverse) private var entries: [OperationHistoryEntry]

    var body: some View {
        if _entries.fetchError != nil {
            ContentUnavailableView("Não foi possível ler o histórico", systemImage: "exclamationmark.triangle")
        } else if entries.isEmpty {
            ContentUnavailableView("Nenhuma operação concluída", systemImage: "clock.arrow.circlepath")
        } else {
            List(entries) { entry in
                OperationHistoryRow(entry: entry) { undoEntry = entry }
            }
            .listStyle(.inset)
            .sheet(item: $undoEntry) { entry in
                UndoReview(history: history, entry: entry)
            }
        }
    }
}

private struct OperationHistoryRow: View {
    let entry: OperationHistoryEntry
    let reviewUndo: () -> Void

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 9) {
                location("Origem", path: entry.sourcePath)
                if let destination = entry.destinationPath {
                    location("Destino", path: destination)
                } else if entry.action == .trash {
                    location("Destino", path: "Lixo")
                }
                if entry.canUndo {
                    Button(entry.action == .copy ? "Desfazer cópia" : "Desfazer movimentação", action: reviewUndo)
                } else if entry.undoneAt == nil, entry.action == .move || entry.action == .copy {
                    Text("Desfazer indisponível para esta operação.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 6)
        } label: {
            HStack(spacing: 10) {
                LauncherGlyph(symbol: entry.action?.launcherSymbol ?? "checkmark", tone: .accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(URL(fileURLWithPath: entry.sourcePath).lastPathComponent)
                        .font(.headline)
                        .lineLimit(2)
                    Text(resultTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 10)
                Text(entry.completedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.vertical, 5)
            .accessibilityElement(children: .combine)
        }
    }

    private var resultTitle: String {
        if entry.undoneAt != nil { return entry.action == .copy ? "Cópia desfeita" : "Movimentação desfeita" }
        return entry.action?.resultTitle ?? "Operação concluída"
    }

    private func location(_ title: String, path: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(path).textSelection(.enabled)
        }
    }
}
