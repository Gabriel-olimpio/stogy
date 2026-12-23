import Foundation
import StogyCore

@main
struct DownloadsSmoke {
    static func main() throws {
        let files = FileManager.default
        let folder = files.homeDirectoryForCurrentUser.appending(path: "StogyAccessTest-\(UUID())")
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: folder) }

        let empty = try Download.list(in: folder)
        precondition(empty.isEmpty)

        let report = folder.appendingPathComponent("Relatório.PDF")
        let notes = folder.appendingPathComponent("Notas.txt")
        for file in [report, notes] {
            try Data().write(to: file)
        }
        let subfolder = folder.appendingPathComponent("Subpasta")
        try files.createDirectory(at: subfolder, withIntermediateDirectories: false)
        try Data().write(to: subfolder.appendingPathComponent("Dentro.txt"))
        try files.createSymbolicLink(at: folder.appendingPathComponent("Atalho.pdf"), withDestinationURL: report)

        let downloads = try Download.list(in: folder)
        precondition(Set(downloads.map(\.name)) == ["Relatório.PDF", "Notas.txt"])
        precondition(downloads.map(\.date) == downloads.map(\.date).sorted(by: >))
        precondition(downloads.filter { $0.matches("  RELATORIO  ") }.map(\.name) == ["Relatório.PDF"])
        precondition(downloads.allSatisfy { $0.matches("") })
        precondition(!downloads.contains { $0.matches("inexistente") })

        let added = Date(timeIntervalSince1970: 100)
        let modified = Date(timeIntervalSince1970: 200)
        precondition(Download(url: report, addedAt: added, modifiedAt: modified).date == added)
        precondition(Download(url: report, addedAt: nil, modifiedAt: modified).date == modified)
        precondition(Download(url: report, addedAt: nil, modifiedAt: nil).date == .distantPast)

        let first = Download(url: report, addedAt: added, modifiedAt: modified)
        let fallback = Download(url: notes, addedAt: nil, modifiedAt: modified)
        let tied = Download(url: notes, addedAt: added, modifiedAt: nil)
        let unknown = Download(url: notes, addedAt: nil, modifiedAt: nil)
        precondition(!first.usesModificationDate && fallback.usesModificationDate)
        precondition(Download.newestFirst(fallback, first) && Download.newestFirst(first, unknown))
        precondition([first, tied].sorted(by: Download.newestFirst).map(\.name) == ["Notas.txt", "Relatório.PDF"])
        precondition([tied, first].sorted(by: Download.newestFirst).map(\.name) == ["Notas.txt", "Relatório.PDF"])
        precondition(Download(url: report, addedAt: .distantPast, modifiedAt: modified).date == modified)
        try Data().write(to: folder.appendingPathComponent(".oculto"))
        let recent = try Download.recent(in: folder, count: 5, sourceBaseID: nil)
        precondition(recent.map(\.name) == downloads.map(\.name))
        let only = try Download.recent(in: folder, count: 1, sourceBaseID: nil)
        precondition(only.map(\.name) == Array(recent.prefix(1)).map(\.name))
        print("Recência: adição, modificação, ordem de desempate, quantidade e exclusão de ocultos, subpastas e links OK.")

        for name in ["Mapa.PNG", "Foto.JpEg", "Filme.mp4", "Som.mp3", "A.pdf.txt", "sem extensão", ".oculto.PDF"] {
            try Data(name.utf8).write(to: folder.appending(path: name))
        }
        try Data().write(to: subfolder.appending(path: "Dentro.pdf"))
        try files.createDirectory(at: folder.appending(path: "Pasta.pdf"), withIntermediateDirectories: false)
        let cases: [(FileCommand.FileType, Set<String>)] = [
            (.fileExtension("pdf"), ["Relatório.PDF"]), (.fileExtension("txt"), ["Notas.txt", "A.pdf.txt"]),
            (.images, ["Mapa.PNG", "Foto.JpEg"]), (.videos, ["Filme.mp4"]), (.audio, ["Som.mp3"]),
            (.fileExtension("jpg"), [])
        ]
        for (type, expected) in cases {
            let matches = try Download.list(in: folder, requireComplete: true, filter: type)
            precondition(Set(matches.map(\.name)) == expected, "Filtro \(type) incorreto")
        }
        print("OPS-02: PDF, TXT, imagens, vídeo, áudio, última extensão, pasta, link, oculto e subpasta OK.")

        let newFile = folder.appendingPathComponent("Novo.txt")
        try Data().write(to: newFile)
        let refreshed = try Download.list(in: folder)
        precondition(refreshed.contains { $0.name == "Novo.txt" })

        do {
            _ = try Download.list(in: folder.appendingPathComponent("Ausente"))
            preconditionFailure("A pasta ausente deve produzir um erro.")
        } catch {
            precondition(!Download.isAccessDenied(error))
        }
        precondition(Download.isAccessDenied(CocoaError(.fileReadNoPermission)))
        precondition(Download.isAccessDenied(POSIXError(.EPERM)))
        try checkAuthorization(in: folder)
        print("Listagem, ordenação, filtro, atualização e erros OK")
    }

    private static func checkAuthorization(in root: URL) throws {
        let files = FileManager.default
        let folder = root.appending(path: "Downloads")
        let other = root.appending(path: "Outra/Downloads")
        let storage = root.appending(path: "Grants")
        for url in [folder, other] { try files.createDirectory(at: url, withIntermediateDirectories: true) }
        let store = FolderBookmarkStore(directory: storage)
        let access = DownloadsAccess(directory: folder, bookmarks: store)
        func requireUnavailable() {
            do {
                let url = try access.openScope()
                url.stopAccessingSecurityScopedResource()
                preconditionFailure("Acesso sem autorização válida")
            } catch DownloadsAccess.Failure.unavailable {} catch { preconditionFailure("Erro inesperado") }
        }
        requireUnavailable()
        do {
            try access.authorize(other)
            preconditionFailure("Aceitou uma pasta homônima")
        } catch DownloadsAccess.Failure.wrongDirectory {}
        requireUnavailable()
        try access.authorize(folder)
        let records = try store.savedFolders()
        precondition(records.count == 1)
        let id = records[0].id
        let record = storage.appending(path: id.uuidString + ".plist")
        let reopened = DownloadsAccess(directory: folder, bookmarks: FolderBookmarkStore(directory: storage))
        for _ in 1...3 {
            let url = try reopened.openScope()
            defer { url.stopAccessingSecurityScopedResource() }
            precondition(url.path == folder.path)
        }
        // Simulate outdated path metadata while preserving the actual bookmark and identity.
        var metadata = try PropertyListSerialization.propertyList(from: Data(contentsOf: record), format: nil) as! [String: Any]
        metadata["path"] = other.path
        try PropertyListSerialization.data(fromPropertyList: metadata, format: .binary, options: 0).write(to: record)
        let renewed = try reopened.openScope()
        renewed.stopAccessingSecurityScopedResource()
        let refreshed = try store.savedFolders()
        precondition(refreshed.first?.path == folder.path)
        try Data("corrompido".utf8).write(to: record)
        requireUnavailable()
        try access.authorize(folder)
        let moved = root.appending(path: "Movida")
        try files.moveItem(at: folder, to: moved)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        requireUnavailable()
        try access.authorize(folder)
        try store.remove(id)
        requireUnavailable()
        print("Downloads: autorização, reabertura, homônimo, registro inválido, troca da pasta e revogação OK")
    }
}
