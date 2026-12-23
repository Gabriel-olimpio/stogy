import Foundation
import StogyCore
import UniformTypeIdentifiers

extension FileCommand.FileType {
    var filterLabel: String {
        switch self {
        case .fileExtension(let ext): "Extensão .\(ext)"
        case .images: "Imagens por extensão"
        case .videos: "Vídeos por extensão"
        case .audio: "Áudios por extensão"
        }
    }

    func matches(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        guard !ext.isEmpty else { return false }
        switch self {
        case .fileExtension(let expected): return ext == expected
        case .images: return UTType(filenameExtension: ext)?.conforms(to: .image) == true
        case .audio: return UTType(filenameExtension: ext)?.conforms(to: .audio) == true
        case .videos:
            guard let type = UTType(filenameExtension: ext) else { return false }
            return type.conforms(to: .movie) || type.conforms(to: .video)
        }
    }
}

/// Downloads stays independent of registered folders and never joins the recursive search index.
struct DownloadsAccess: Equatable, Sendable {
    static let standard = DownloadsAccess(
        directory: .downloadsDirectory,
        bookmarks: FolderBookmarkStore(directory: URL.applicationSupportDirectory.appending(path: "Stogy/DownloadsAccess"))
    )
    static let id = UUID(uuidString: "756C88CC-9CA4-41DF-942A-E9E60421C970")!
    let directory: URL
    let bookmarks: FolderBookmarkStore

    enum Failure: LocalizedError {
        case wrongDirectory, unavailable

        var errorDescription: String? {
            switch self {
            case .wrongDirectory: "Selecione a pasta Downloads deste Mac."
            case .unavailable: "Reabra o painel do Stogy e autorize o acesso a Downloads."
            }
        }
    }

    enum Status: Sendable {
        case notAuthorized, available, unavailable
    }

    func status() -> Status {
        do {
            guard try bookmarks.savedFolders().contains(where: { $0.id == Self.id }) else { return .notAuthorized }
            let root = try openScope()
            defer { root.stopAccessingSecurityScopedResource() }
            return .available
        } catch {
            return .unavailable
        }
    }

    func revoke() throws {
        try bookmarks.remove(Self.id)
    }

    func authorize(_ selection: URL) throws {
        guard isDownloads(selection) else { throw Failure.wrongDirectory }
        try bookmarks.save(selection, as: Self.id)
    }

    func openScope() throws -> URL {
        let folder: URL
        do {
            folder = try bookmarks.openScope(to: Self.id)
        } catch {
            throw Failure.unavailable
        }
        guard isDownloads(folder) else {
            folder.stopAccessingSecurityScopedResource()
            throw Failure.unavailable
        }
        return folder
    }

    private func isDownloads(_ folder: URL) -> Bool {
        // Resolve the sandbox's Downloads alias only after the system grants access.
        folder.standardizedFileURL.path == directory.resolvingSymlinksInPath().standardizedFileURL.path
    }
}

struct Download: Identifiable, Sendable {
    let url: URL
    let date: Date
    let usesModificationDate: Bool
    let sourceBaseID: UUID?

    var id: URL { url }
    var name: String { url.lastPathComponent }

    init(url: URL, addedAt: Date?, modifiedAt: Date?, sourceBaseID: UUID? = nil) {
        self.sourceBaseID = sourceBaseID
        self.url = url
        func usable(_ date: Date?) -> Date? {
            guard let date, date > .distantPast, date < .distantFuture else { return nil }
            return date
        }
        let added = usable(addedAt)
        let modified = usable(modifiedAt)
        usesModificationDate = added == nil && modified != nil
        date = added ?? modified ?? .distantPast
    }

    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || name.localizedStandardContains(query)
    }

    static func list(
        in directory: URL, sourceBaseID: UUID? = nil, requireComplete: Bool = false,
        filter: FileCommand.FileType? = nil
    ) throws -> [Download] {
        let files = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .isSymbolicLinkKey, .addedToDirectoryDateKey, .contentModificationDateKey
        ]
        let urls = try files.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
        )
        return try urls.compactMap { url -> Download? in
            try Task.checkCancellation()
            if let filter, !filter.matches(url) { return nil }
            // A request for all files must not silently omit an unreadable item.
            guard let values = try? url.resourceValues(forKeys: keys),
                  let regular = values.isRegularFile, let link = values.isSymbolicLink else {
                if requireComplete { throw CocoaError(.fileReadUnknown) }
                return nil
            }
            guard regular, !link else { return nil }
            return Download(url: url, addedAt: values.addedToDirectoryDate, modifiedAt: values.contentModificationDate, sourceBaseID: sourceBaseID)
        }.sorted(by: newestFirst)
    }

    static func newestFirst(_ lhs: Download, _ rhs: Download) -> Bool {
        if lhs.date != rhs.date { return lhs.date > rhs.date }
        return lhs.name.utf8.lexicographicallyPrecedes(rhs.name.utf8)
    }

    static func recent(in directory: URL, count: Int, sourceBaseID: UUID?) throws -> [Download] {
        let ordered = try list(in: directory, sourceBaseID: sourceBaseID)
        // Undated files remain searchable by name but cannot establish recency.
        return Array(ordered.prefix(count).prefix { $0.date != .distantPast })
    }

    static func isAccessDenied(_ error: Error) -> Bool {
        let error = error as NSError
        return (error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError)
            || (error.domain == NSPOSIXErrorDomain
                && [POSIXErrorCode.EACCES.rawValue, POSIXErrorCode.EPERM.rawValue].contains(Int32(clamping: error.code)))
    }
}
