import Foundation

@main
struct DestinationsSmoke {
    static func main() throws {
        let files = FileManager.default
        let fixture = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: fixture) }

        let work = fixture.appendingPathComponent("Trabalho")
        let personal = fixture.appendingPathComponent("Pessoal")
        let outside = fixture.appendingPathComponent("Fora")
        for folder in [work, personal, outside] {
            try files.createDirectory(
                at: folder.appendingPathComponent("Relatórios"), withIntermediateDirectories: true
            )
        }
        try files.createSymbolicLink(at: work.appendingPathComponent("Atalho"), withDestinationURL: outside)
        try Data().write(to: work.appendingPathComponent("arquivo.txt"))
        let workID = UUID()
        let personalID = UUID()
        let folders = try DestinationFolder.list(in: work, baseID: workID)
            + DestinationFolder.list(in: personal, baseID: personalID)
        precondition(folders.count == 4)
        let matches = folders.filter { $0.matches("  RELATORIOS ") }
        precondition(matches.count == 2 && Set(matches.map(\.baseID)) == [workID, personalID])
        precondition(Set(matches.map(\.path)).count == 2)
        precondition(!folders.contains { $0.matches("Atalho") || $0.matches("Fora") || $0.matches("arquivo") })
        precondition(folders.contains { $0.matches("trabalho") && $0.baseID == workID })

        let suite = "com.stogy.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let base = FolderBase(id: workID, path: work.path, bookmark: Data())
        try FolderBase.save([base], in: defaults)
        let reopened = FolderBase.load(from: UserDefaults(suiteName: suite)!)
        precondition(reopened == [base])
        let scan = try DestinationInventory.load(bases: reopened, includeSubfolders: true)
        precondition(scan.unavailable.contains(workID) && scan.folders.isEmpty)
        let child = work.appendingPathComponent("Relatórios")
        let writable = FolderBase(id: UUID(), path: child.path, bookmark: Data(), writable: true)
        try FolderBase.save([base, writable], in: defaults)
        let overlapping = try DestinationInventory.load(
            bases: FolderBase.load(from: defaults), includeSubfolders: true
        ) { base, _ in
            try DestinationFolder.list(in: URL(fileURLWithPath: base.path), baseID: base.id)
        }
        let childMatches = overlapping.folders.filter { $0.path == child.resolvingSymlinksInPath().path }
        guard childMatches.count == 1, childMatches[0].baseID == writable.id else {
            throw CocoaError(.fileWriteNoPermission)
        }

        precondition(overlapping.folders.contains { $0.baseID == base.id && $0.name == "Trabalho" })
        try FolderBase.save([], in: defaults)
        precondition(FolderBase.load(from: defaults).isEmpty)
        print("Destinos homônimos, filtro, restrição de caminho, persistência e base indisponível OK")
    }
}
