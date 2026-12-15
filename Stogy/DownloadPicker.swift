import SwiftUI

@MainActor
final class DownloadPicker: ObservableObject {
    @Published private(set) var matches: [Download] = []
    @Published private(set) var message = "Carregando Downloads…"
    @Published var highlighted: URL?
    @Published var chosen: Download?

    private var downloads: [Download] = []
    private(set) var query = ""
    private var loadTask: Task<Void, Never>?

    func reload(from directory: URL?) {
        loadTask?.cancel()
        downloads = []
        matches = []
        highlighted = nil
        chosen = nil
        query = ""
        message = "Carregando Downloads…"

        let listing = Task.detached(priority: .userInitiated) { try Download.list(in: directory) }
        loadTask = Task {
            let result = await withTaskCancellationHandler {
                await listing.result
            } onCancel: {
                listing.cancel()
            }
            guard !Task.isCancelled else { return }

            switch result {
            case .success(let files):
                downloads = files
                message = files.isEmpty ? "A pasta Downloads está vazia." : "Nenhum arquivo corresponde à busca."
                updateMatches()
            case .failure(let error):
                message = Download.isAccessDenied(error)
                    ? "Sem acesso à pasta Downloads."
                    : "Não foi possível carregar Downloads."
            }
        }
    }

    func search(for query: String) {
        self.query = query
        chosen = nil
        updateMatches()
    }

    func moveSelection(by step: Int) {
        guard !matches.isEmpty else { return }
        let index = matches.firstIndex { $0.id == highlighted } ?? 0
        highlighted = matches[min(max(index + step, 0), matches.count - 1)].id
    }

    func confirmSelection() {
        chosen = matches.first { $0.id == highlighted }
    }

    private func updateMatches() {
        matches = downloads.filter { $0.matches(query) }
        if !matches.contains(where: { $0.id == highlighted }) {
            highlighted = matches.first?.id
        }
    }
}

struct DownloadResults: View {
    @ObservedObject var picker: DownloadPicker

    var body: some View {
        Group {
            if picker.matches.isEmpty {
                Text(picker.message)
                    .foregroundStyle(.secondary)
                    .padding(20)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(picker.matches) { file in
                                row(for: file)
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

    private func row(for file: Download) -> some View {
        let isHighlighted = picker.highlighted == file.id
        return Button {
            picker.highlighted = file.id
        } label: {
            Label(file.name, systemImage: "doc")
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(isHighlighted ? Color.accentColor.opacity(0.2) : .clear,
                            in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .id(file.id)
    }
}
