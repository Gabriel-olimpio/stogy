import StogyCore
import SwiftUI

@MainActor
final class CommandSuggestions: ObservableObject {
    @Published private(set) var items: [URL] = []
    @Published private(set) var index = 0
    private(set) var request: FileCommand.Completion?
    private var pending: Task<Void, Never>?
    private var inventory: Task<[DestinationFolder], Error>?
    private var sourceFiles: (folder: URL, files: [Download])?

    var selected: URL? { items.indices.contains(index) ? items[index] : nil }

    func move(by step: Int) {
        index = max(0, min(index + step, items.count - 1))
    }

    func dismiss() {
        pending?.cancel()
        pending = nil
        request = nil
        items = []
        index = 0
    }

    func reset() {
        dismiss()
        inventory?.cancel()
        inventory = nil
        sourceFiles = nil
    }

    func search(_ text: String, cursor: Int, picker: DownloadPicker, folders: FolderPicker) {
        let next = FileCommand.Completion(text, cursor: cursor)
        guard next != request else { return }
        dismiss()
        guard let request = next else { return }
        self.request = request
        let bases = folders.bases.filter(\.allowsWriting)
        let access = folders.downloadsAccess
        pending = Task {
            do {
                try await Task.sleep(for: .milliseconds(120))
                let candidates = try await candidates(for: request.kind, picker: picker, bases: bases, access: access)
                try Task.checkCancellation()
                let ranking = Task.detached(priority: .userInitiated) {
                    try Self.rank(candidates, for: request)
                }
                let results = try await withTaskCancellationHandler {
                    try await ranking.value
                } onCancel: { ranking.cancel() }
                try Task.checkCancellation()
                items = results
            } catch {
                // Completion is optional. Enter still resolves the command and reports any access errors.
                if !Task.isCancelled { dismiss() }
            }
        }
    }

    private func candidates(for kind: FileCommand.Completion.Kind, picker: DownloadPicker,
                            bases: [FolderBase], access: DownloadsAccess) async throws -> [URL] {
        if case .file(source: nil) = kind {
            return await picker.listedFiles().map(\.url)
        }
        // Reuse a single authorized scan while editing. Leaving the editor drops the snapshot.
        if inventory == nil {
            inventory = Task.detached(priority: .userInitiated) {
                let inventory = try DestinationInventory.load(bases: bases, includeSubfolders: true)
                var folders = inventory.folders
                if let downloads = inventory.matching("Downloads", downloads: access)
                    .first(where: { $0.baseID == DownloadsAccess.id }) {
                    folders.append(downloads)
                }
                return folders
            }
        }
        guard let choices = try await inventory?.value else { return [] }
        try Task.checkCancellation()
        guard case .file(let source?) = kind else { return choices.map(\.url) }
        let matches = matchingFullName(source, in: choices, by: \.name)
        guard matches.count == 1, let folder = matches.first else { return [] }
        if let sourceFiles, sourceFiles.folder == folder.url { return sourceFiles.files.map(\.url) }

        let listing = Task.detached(priority: .userInitiated) {
            let root = try FolderPicker.openSource(folder.baseID, directory: folder.url, bases: bases, downloads: access)
            defer { root.stopAccessingSecurityScopedResource() }
            return try Download.list(in: folder.url, sourceBaseID: folder.baseID)
        }
        let files = try await withTaskCancellationHandler {
            try await listing.value
        } onCancel: { listing.cancel() }
        try Task.checkCancellation()
        sourceFiles = (folder.url, files)
        return files.map(\.url)
    }

    private nonisolated static func rank(_ urls: [URL], for request: FileCommand.Completion) throws -> [URL] {
        let limit = 8
        let locale = Locale(identifier: "en_US_POSIX")
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let key = request.prefix.folding(options: options, locale: locale)
        guard !key.isEmpty else { return [] }
        var groups = Array(repeating: [URL](), count: 5)
        for url in urls {
            try Task.checkCancellation()
            let name = url.lastPathComponent
            let folded = name.folding(options: options, locale: locale)
            guard folded.contains(key), request.replacement(for: name) != nil else { continue }
            let rank: Int
            if name == request.prefix { rank = 0 }
            else if folded == key { rank = 1 }
            else if case .file = request.kind, (folded as NSString).deletingPathExtension == key { rank = 2 }
            else if folded.hasPrefix(key) { rank = 3 }
            else { rank = 4 }
            if groups[rank].count < limit { groups[rank].append(url) }
        }
        return Array(groups.joined().prefix(limit))
    }
}

struct CommandSuggestionList: View {
    @ObservedObject var suggestions: CommandSuggestions
    let complete: (URL) -> Void

    var body: some View {
        let file = if case .file = suggestions.request?.kind { true } else { false }
        let parents = PathSummary.folders(suggestions.items.map { $0.deletingLastPathComponent() })
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    LauncherLabel(text: file ? "Arquivos sugeridos" : "Pastas sugeridas")
                    ForEach(suggestions.items, id: \.self) { url in
                        let selected = suggestions.selected == url
                        Button { complete(url) } label: {
                            LauncherRow(icon: file ? "doc" : "folder.fill", title: url.lastPathComponent,
                                        detail: parents[url.deletingLastPathComponent()], selected: selected,
                                        wrapsText: true)
                        }
                        .buttonStyle(.plain)
                        .help(url.path)
                        .accessibilityValue(url.path)
                        .accessibilityHint("Completar o nome no comando")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .id(url)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .onChange(of: suggestions.selected) { _, url in
                if let url { scroll.scrollTo(url) }
            }
        }
    }
}
