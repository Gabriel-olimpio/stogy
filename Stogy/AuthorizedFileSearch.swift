import StogyCore
import SwiftUI

@MainActor
final class AuthorizedFileSearch: ObservableObject {
    struct Match: Identifiable, Sendable {
        let file: FileNameMatch
        let baseID: UUID

        var id: URL { file.url }
    }

    private struct Results: Sendable {
        var matches: [Match] = []
        var incomplete = false
    }

    @Published private(set) var matches: [Match] = [] {
        didSet { parents = PathSummary.folders(matches.map { $0.id.deletingLastPathComponent() }) }
    }
    private(set) var parents: [URL: String] = [:]
    @Published private(set) var loading = false
    @Published private(set) var incomplete = false
    @Published private(set) var revealFailed = false
    @Published var highlighted: URL?

    private(set) var query = ""
    private var task: Task<Void, Never>?

    func search(for query: String, in bases: [FolderBase]) {
        cancel()
        self.query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !self.query.isEmpty, !bases.isEmpty else { return }
        let name = self.query
        loading = true
        task = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(180))
                let scan = Task.detached(priority: .userInitiated) { try Self.find(name, in: bases) }
                let results = try await withTaskCancellationHandler { try await scan.value } onCancel: { scan.cancel() }
                guard !Task.isCancelled, let self else { return }
                matches = results.matches
                incomplete = results.incomplete
                highlighted = matches.first?.id
                loading = false
            } catch {}
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        matches = []
        highlighted = nil
        loading = false
        incomplete = false
        revealFailed = false
    }

    func moveSelection(by offset: Int) {
        guard let index = matches.firstIndex(where: { $0.id == highlighted }) else { return }
        highlighted = matches[min(max(index + offset, 0), matches.count - 1)].id
    }

    func reveal(in bases: [FolderBase], using reveal: @escaping @Sendable (URL) -> Void) {
        guard let match = matches.first(where: { $0.id == highlighted }) else { return }
        guard let base = bases.first(where: { $0.id == match.baseID }) else {
            revealFailed = true
            return
        }
        revealFailed = false
        task?.cancel()
        let work = Task.detached(priority: .userInitiated) {
            try base.withAccess { root in
                let url = try match.file.verifiedURL(within: root)
                try Task.checkCancellation()
                reveal(url)
            }
        }
        task = Task { [weak self] in
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            guard !Task.isCancelled, let self else { return }
            if case .failure = result { revealFailed = true }
        }
    }

    nonisolated private static func find(_ name: String, in bases: [FolderBase]) throws -> Results {
        var results = Results()
        var seen: Set<URL> = []
        for base in bases {
            try Task.checkCancellation()
            do {
                let found = try base.withAccess { try searchFiles(named: name, in: $0) }
                results.matches += found.matches.compactMap { file in
                    seen.insert(file.url).inserted ? Match(file: file, baseID: base.id) : nil
                }
                results.incomplete = results.incomplete || found.skippedEntries
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                results.incomplete = true
            }
        }
        results.matches.sort {
            let order = $0.id.lastPathComponent.localizedStandardCompare($1.id.lastPathComponent)
            return order == .orderedSame
                ? $0.id.path.localizedStandardCompare($1.id.path) == .orderedAscending
                : order == .orderedAscending
        }
        return results
    }
}

struct AuthorizedFileResults: View {
    @ObservedObject var search: AuthorizedFileSearch
    let hasBases: Bool

    var body: some View {
        VStack(spacing: 0) {
            if search.revealFailed || search.incomplete {
                Label(search.revealFailed ? "O arquivo mudou ou o acesso à pasta foi removido."
                                           : "Algumas pastas ou itens não puderam ser consultados.",
                      systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(10)
            }
            if !hasBases {
                LauncherStatus(title: "Nenhuma pasta autorizada", detail: "Cadastre uma pasta em Configurar pastas.",
                               symbol: "folder")
            } else if search.query.isEmpty {
                LauncherStatus(title: "Digite parte do nome de um arquivo", detail: "A busca inclui subpastas autorizadas.",
                               symbol: "magnifyingglass")
            } else if search.loading {
                LauncherStatus(title: "Buscando arquivos…", symbol: "magnifyingglass", busy: true)
            } else if search.matches.isEmpty {
                LauncherStatus(title: "Nenhum arquivo encontrado", symbol: "magnifyingglass")
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(search.matches) { match in
                                let url = match.id
                                Button { search.highlighted = url } label: {
                                    LauncherRow(icon: "doc", title: url.lastPathComponent,
                                                detail: search.parents[url.deletingLastPathComponent()],
                                                selected: search.highlighted == url, wrapsText: true)
                                }
                                .buttonStyle(.plain)
                                .help(url.path)
                                .accessibilityValue(url.path)
                                .accessibilityAddTraits(search.highlighted == url ? .isSelected : [])
                                .id(url)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                    }
                    .onChange(of: search.highlighted) { _, current in
                        if let current { scroll.scrollTo(current) }
                    }
                }
            }
        }
    }
}
