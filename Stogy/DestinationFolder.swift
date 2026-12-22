import Foundation
import StogyCore

extension FolderBookmarkStore {
    static let stogy = FolderBookmarkStore(
        directory: URL.applicationSupportDirectory.appendingPathComponent("Stogy/Bookmarks", isDirectory: true)
    )
}

extension DownloadsAccess {
    var commandBase: FolderBase {
        FolderBase(id: Self.id, path: directory.path, bookmark: nil, writable: true, downloads: self)
    }
}

struct FolderBase: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let path: String
    let bookmark: Data?
    var writable: Bool? = nil
    var store: FolderBookmarkStore? = nil
    var downloads: DownloadsAccess? = nil

    private enum CodingKeys: String, CodingKey {
        case id, path, bookmark, writable
    }

    var allowsWriting: Bool { writable == true }

    func openScope() throws -> URL {
        if let downloads { return try downloads.openScope() }
        if let store { return try store.openScope(to: id) }
        guard let bookmark else { throw CocoaError(.fileReadNoPermission) }
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark,
                          options: [.withSecurityScope, .withoutUI, .withoutMounting],
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, url.startAccessingSecurityScopedResource() else {
            throw CocoaError(.fileReadNoPermission)
        }
        return url
    }

    func withAccess<Result>(_ work: (URL) throws -> Result) throws -> Result {
        let root = try openScope()
        defer { root.stopAccessingSecurityScopedResource() }
        return try work(root)
    }

    static func loadRegistered(from defaults: UserDefaults, bookmarks: FolderBookmarkStore) throws -> [FolderBase] {
        let saved = try bookmarks.savedFolders().map { folder in
            FolderBase(id: folder.id, path: folder.path ?? "Pasta sem identificação",
                       bookmark: nil, writable: true, store: bookmarks)
        }
        let ids = Set(saved.map(\.id))
        return (saved + load(from: defaults).filter { !ids.contains($0.id) })
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    private static let defaultsKey = "destinationFolderBases"

    static func load(from defaults: UserDefaults) -> [FolderBase] {
        guard let data = defaults.data(forKey: defaultsKey) else { return [] }
        return (try? PropertyListDecoder().decode([FolderBase].self, from: data)) ?? []
    }

    static func save(_ bases: [FolderBase], in defaults: UserDefaults) throws {
        defaults.set(try PropertyListEncoder().encode(bases), forKey: defaultsKey)
    }
}

struct DestinationFolder: Identifiable, Sendable {
    let url: URL
    let baseID: UUID

    var id: String { path }
    var name: String { url.lastPathComponent.isEmpty ? path : url.lastPathComponent }
    var path: String { url.path }

    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || path.localizedStandardContains(query)
    }

    static func list(in base: URL, baseID: UUID) throws -> [DestinationFolder] {
        let files = FileManager.default
        let root = base.resolvingSymlinksInPath().standardizedFileURL
        let rootComponents = root.pathComponents
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
        var pending = try files.contentsOfDirectory(
            at: root, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
        )
        var folders = [DestinationFolder(url: root, baseID: baseID)]

        while let entry = pending.popLast() {
            try Task.checkCancellation()
            guard let values = try? entry.resourceValues(forKeys: keys),
                  values.isDirectory == true, values.isSymbolicLink != true, values.isPackage != true else { continue }
            let folder = entry.resolvingSymlinksInPath().standardizedFileURL
            guard folder.pathComponents.starts(with: rootComponents),
                  folder.path == entry.standardizedFileURL.path,
                  let children = try? files.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
                  ) else { continue }
            folders.append(DestinationFolder(url: folder, baseID: baseID))
            pending.append(contentsOf: children)
        }
        return folders
    }
}

struct DestinationInventory: Sendable {
    var folders: [DestinationFolder] = []
    var unavailable: Set<UUID> = []

    func matching(_ name: String, downloads: DownloadsAccess) -> [DestinationFolder] {
        var candidates = folders
        // A Downloads grant authorizes its root, not a recursive inventory of Downloads.
        if name.caseInsensitiveCompare("Downloads") == .orderedSame,
           let root = try? downloads.openScope() {
            defer { root.stopAccessingSecurityScopedResource() }
            if !candidates.contains(where: { $0.path == root.path }) {
                candidates.append(DestinationFolder(url: root, baseID: DownloadsAccess.id))
            }
        }
        return matchingFullName(name, in: candidates, by: \.name)
    }

    static func load(
        bases: [FolderBase],
        includeSubfolders: Bool,
        read: (FolderBase, Bool) throws -> [DestinationFolder] = DestinationInventory.read
    ) throws -> DestinationInventory {
        var inventory = DestinationInventory()
        var seen: Set<String> = []
        // Overlapping bases may expose the same path through different bookmarks.
        // Keep a writable bookmark when one is available.
        let orderedBases = bases.filter(\.allowsWriting) + bases.filter { !$0.allowsWriting }
        for base in orderedBases {
            try Task.checkCancellation()
            do {
                let found = try read(base, includeSubfolders)
                inventory.folders += found.filter { seen.insert($0.id).inserted }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                inventory.unavailable.insert(base.id)
            }
        }
        inventory.folders.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        return inventory
    }

    private static func read(_ base: FolderBase, includeSubfolders: Bool) throws -> [DestinationFolder] {
        let url = try base.openScope()
        defer { url.stopAccessingSecurityScopedResource() }

        if includeSubfolders { return try DestinationFolder.list(in: url, baseID: base.id) }
        guard try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        return []
    }
}
