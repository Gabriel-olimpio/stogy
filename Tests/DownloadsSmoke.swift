import Foundation

@main
struct DownloadsSmoke {
    static func main() throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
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
        print("Listagem, ordenação, filtro, atualização e erros OK")
    }
}
