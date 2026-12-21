import StogyCore
import SwiftUI

@MainActor
final class DownloadPicker: ObservableObject {
    @Published private(set) var matches: [Download] = []
    @Published private(set) var message = "Carregando Downloads…"
    @Published private(set) var needsAuthorization = false
    @Published var highlighted: URL?
    @Published var chosen: Download?

    private var downloads: [Download] = []
    private(set) var query = ""
    private var loadTask: Task<Void, Never>?

    func authorize(_ folder: URL, using access: DownloadsAccess) {
        do {
            try access.authorize(folder)
            reload(using: access, preservingQuery: true)
        } catch let error as DownloadsAccess.Failure {
            message = error.localizedDescription
        } catch {
            message = "Não foi possível salvar o acesso. Selecione Downloads novamente."
        }
    }

    func reload(using access: DownloadsAccess, preservingQuery: Bool = false) {
        loadTask?.cancel()
        downloads = []
        matches = []
        highlighted = nil
        chosen = nil
        if !preservingQuery { query = "" }
        needsAuthorization = false
        message = "Carregando Downloads…"

        let listing = Task.detached(priority: .userInitiated) {
            let directory = try access.openScope()
            defer { directory.stopAccessingSecurityScopedResource() }
            return try Download.list(in: directory)
        }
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
                needsAuthorization = error is DownloadsAccess.Failure || Download.isAccessDenied(error)
                message = needsAuthorization
                    ? "Selecione Downloads no macOS. O Stogy vai guardar o acesso para as próximas vezes."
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
    let useExample: (FileCommand.Action) -> Void

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if picker.query.isEmpty {
                        examples
                        LauncherLabel(text: "Downloads").padding(.top, 8)
                    } else if !picker.matches.isEmpty {
                        LauncherLabel(text: "Arquivos encontrados")
                    }
                    if picker.matches.isEmpty {
                        Text(picker.message)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 12)
                    } else {
                        ForEach(picker.matches) { file in
                            row(for: file)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .onChange(of: picker.highlighted) { previous, current in
                if previous != nil, let current { scroll.scrollTo(current) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            LauncherLabel(text: "Exemplos de comandos")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 245), spacing: 8)], spacing: 8) {
                example(.move)
                example(.copy)
                example(.rename)
                example(.trash)
            }
        }
    }

    private func example(_ action: FileCommand.Action) -> some View {
        Button {
            useExample(action)
        } label: {
            LauncherRow(icon: action.launcherSymbol, title: action.example, height: 42, wrapsText: true)
        }
        .buttonStyle(.plain)
        .help(action.example)
        .accessibilityHint("Preenche o campo com este exemplo")
    }

    private func row(for file: Download) -> some View {
        let selected = picker.highlighted == file.id
        return Button {
            picker.highlighted = file.id
        } label: {
            LauncherRow(icon: "doc", title: file.name, selected: selected)
        }
        .buttonStyle(.plain)
        .help(file.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(file.id)
    }
}
