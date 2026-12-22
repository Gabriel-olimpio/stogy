import Foundation
import StogyCore

/// The source grant is independent of destination folders and never joins their search index.
struct DownloadsAccess: Sendable {
    static let standard = DownloadsAccess(
        directory: .downloadsDirectory,
        bookmarks: FolderBookmarkStore(directory: URL.applicationSupportDirectory.appending(path: "Stogy/DownloadsAccess"))
    )
    private static let id = UUID(uuidString: "756C88CC-9CA4-41DF-942A-E9E60421C970")!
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

    var id: URL { url }
    var name: String { url.lastPathComponent }

    init(url: URL, addedAt: Date?, modifiedAt: Date?) {
        self.url = url
        date = addedAt ?? modifiedAt ?? .distantPast
    }

    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || name.localizedStandardContains(query)
    }

    static func list(in directory: URL) throws -> [Download] {
        let files = FileManager.default
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .isSymbolicLinkKey, .addedToDirectoryDateKey, .contentModificationDateKey
        ]
        let urls = try files.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
        )
        return try urls.compactMap { url -> Download? in
            try Task.checkCancellation()
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink == false else { return nil }
            return Download(url: url, addedAt: values.addedToDirectoryDate, modifiedAt: values.contentModificationDate)
        }.sorted {
            if $0.date == $1.date { return $0.name < $1.name }
            return $0.date > $1.date
        }
    }

    static func isAccessDenied(_ error: Error) -> Bool {
        let error = error as NSError
        return (error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError)
            || (error.domain == NSPOSIXErrorDomain
                && [POSIXErrorCode.EACCES.rawValue, POSIXErrorCode.EPERM.rawValue].contains(Int32(clamping: error.code)))
    }
}
