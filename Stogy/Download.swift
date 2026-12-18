import Foundation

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

    static func directory(_ folder: URL? = nil) throws -> URL {
        // The sandbox's Downloads directory is a symlink to the user's folder.
        try folder ?? FileManager.default.url(
            for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: false
        ).resolvingSymlinksInPath()
    }

    static func list(in folder: URL? = nil) throws -> [Download] {
        let files = FileManager.default
        let directory = try directory(folder)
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
