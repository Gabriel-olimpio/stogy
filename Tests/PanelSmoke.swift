import AppKit
import StogyCore
import SwiftData
import Synchronization

@main
struct PanelSmoke {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                try await checkMoveSelection()
                if !CommandLine.arguments.contains("--move-only") {
                    try await checkCompletion()
                    try await checkExplicitOrigin()
                    try await checkFolderPermissions()
                    try await checkDownloadsAccess()
                    try await checkPanel()
                    try await checkCommandResolution()
                    try await checkDictatedCommand()
                    try await checkAuthorizedFileSearch()
                    try await checkNaturalTrash()
                    try await checkConflictPanel()
                    try await checkDismissedRecovery()
                }
                app.terminate(nil)
            } catch {
                fatalError("Falha ao preparar os arquivos do teste: \(error)")
            }
        }
        app.run()
    }

    private static func authorizedDownloads(_ directory: URL) throws -> DownloadsAccess {
        let access = DownloadsAccess(directory: directory,
            bookmarks: FolderBookmarkStore(directory: directory.appending(path: ".TestAccess")))
        try access.authorize(directory)
        return access
    }

    @MainActor
    static func waitForListing(in panel: SearchPanel) async throws {
        let deadline = ContinuousClock.now + .seconds(4)
        while !panel.picker.needsAuthorization && panel.picker.matches.isEmpty && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(panel.picker.needsAuthorization || !panel.picker.matches.isEmpty, "Listagem não terminou")
    }

    @MainActor
    static func checkPaths(in panel: SearchPanel, containing expected: [String]) async throws {
        let picker = panel.folderPicker
        let command = picker.commandText
        let selection = picker.highlighted
        let text = (panel.firstResponder as? NSTextView)?.string
        press("i", keyCode: 34, in: panel, modifiers: .command, repeating: true)
        precondition(picker.pathDetails == nil)
        press("i", keyCode: 34, in: panel, modifiers: .command)
        let sheet = try await waitForSheet(in: panel)
        let deadline = ContinuousClock.now + .seconds(3)
        while !(sheet.firstResponder is NSTextView) && .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        guard let reader = sheet.firstResponder as? NSTextView else { fatalError("Detalhes sem foco") }
        precondition(!reader.isEditable && reader.isSelectable && expected.allSatisfy { reader.string.contains($0) })
        precondition(reader.string == picker.pathDetails?.text)
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        picker.confirmReview()
        picker.confirmReview(destructive: true)
        precondition(!picker.moving)
        press("\u{1b}", keyCode: 53, in: sheet)
        let closeDeadline = ContinuousClock.now + .seconds(3)
        while (panel.attachedSheet != nil || !panel.isKeyWindow || picker.pathDetails != nil) && .now < closeDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(panel.attachedSheet == nil && panel.isKeyWindow && picker.pathDetails == nil, "Esc não voltou à revisão")
        precondition(picker.commandText == command && picker.highlighted == selection)
        if let text { precondition((panel.firstResponder as? NSTextView)?.string == text) }
    }

    @MainActor
    static func checkCompletion() async throws {
        let files = FileManager.default
        let root = files.homeDirectoryForCurrentUser.appending(path: "StogyTab-\(UUID())")
        let downloads = root.appending(path: "Downloads")
        let notes = root.appending(path: "Aulas")
        let output = root.appending(path: "Entregas")
        let left = root.appending(path: "A/Física")
        let right = root.appending(path: "B/Física")
        let denied = root.appending(path: "Privada")
        defer { try? files.removeItem(at: root) }
        for folder in [downloads, notes, output, left, right, denied] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for name in ["P2.jpeg", "P2 final.pdf", "cópia p2.png", "Orçamento \"A\".txt"] {
            try Data().write(to: downloads.appending(path: name))
        }
        for number in 1...12 {
            try Data().write(to: downloads.appending(path: "Amostra-\(number).txt"))
        }
        try Data().write(to: notes.appending(path: "P2 de Junho.pdf"))
        try Data().write(to: denied.appending(path: "P2 secreto.txt"))
        try files.createSymbolicLink(at: downloads.appending(path: "p2-link"), withDestinationURL: denied)
        let suite = "com.stogy.completion.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let folders = FolderPicker(defaults: defaults, bookmarks: FolderBookmarkStore(directory: root.appending(path: "Grants")),
                                   downloadsAccess: try authorizedDownloads(downloads))
        folders.register([notes, left, right, output])
        let panel = SearchPanel(folderPicker: folders)
        defer { panel.orderOut(nil) }
        panel.show()
        try await waitForListing(in: panel)
        precondition(panel.isKeyWindow && panel.firstResponder is NSTextView)
        precondition(panel.picker.matches.count == 16 && !panel.picker.needsAuthorization)
        let list = panel.suggestions
        func type(_ string: String, cursor: Int? = nil) {
            guard let editor = panel.firstResponder as? NSTextView else { fatalError("Entrada sem foco") }
            editor.insertText(string, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            if let cursor { editor.setSelectedRange(NSRange(location: cursor, length: 0)) }
        }
        func waitFor(_ count: Int) async throws {
            let deadline = ContinuousClock.now + .seconds(4)
            while list.items.count != count && .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            precondition(list.items.count == count, "\(panel.picker.query) recebeu \(list.items.count) sugestões")
        }
        func tab(_ expected: String) {
            press("\t", keyCode: 48, in: panel)
            precondition((panel.firstResponder as? NSTextView)?.string == expected, "Tab inesperado em \(panel.picker.query)")
            precondition(panel.picker.query == expected && list.items.isEmpty)
            precondition(folders.transferReview == nil && !folders.moving)
        }
        type("rename amos")
        try await waitFor(8)
        type("mova p2")
        try await waitFor(3)
        precondition(list.selected?.lastPathComponent == "P2.jpeg")
        precondition(Set(list.items.map(\.lastPathComponent)) == ["P2.jpeg", "P2 final.pdf", "cópia p2.png"])
        precondition(list.items.last?.lastPathComponent == "cópia p2.png")
        press("\t", keyCode: 48, in: panel, repeating: true)
        precondition(panel.picker.query == "mova p2")
        press("\u{F701}", keyCode: 125, in: panel)
        precondition(list.index == 1)
        press("\u{F700}", keyCode: 126, in: panel)
        precondition(list.index == 0)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(panel.isVisible && list.items.isEmpty && panel.picker.query == "mova p2")
        type("mova p")
        press("2", keyCode: 19, in: panel)
        try await waitFor(3)
        tab("mova P2.jpeg")
        type("copy orca")
        try await waitFor(1)
        tab("copy “Orçamento \"A\".txt”")
        type("copie p2 de Aulas para Entregas", cursor: "copie p2".utf16.count)
        try await waitFor(1)
        tab(#"copie "P2 de Junho.pdf" de Aulas para Entregas"#)
        type("move P2.jpeg from fi")
        try await waitFor(2)
        precondition(Set(list.items.map(\.path)) == [left.path, right.path])
        press("\u{F701}", keyCode: 125, in: panel)
        try await checkPaths(in: panel, containing: [right.path])
        precondition(list.selected?.path == right.path, "A consulta perdeu a sugestão")
        tab("move P2.jpeg from Física")
        type("mova p2 de Física para Entregas", cursor: "mova p2".utf16.count)
        try await Task.sleep(for: .milliseconds(250))
        precondition(list.items.isEmpty)
        type("move P2.jpeg to Pri")
        try await Task.sleep(for: .milliseconds(250))
        precondition(list.items.isEmpty)
        let missing = panel.picker.query
        press("\t", keyCode: 48, in: panel)
        precondition(panel.picker.query == missing && folders.transferReview == nil)
        panel.show()
        type("mova p2")
        type("copy P2.jpeg to en")
        try await waitFor(1)
        tab("copy P2.jpeg to Entregas")
        try await Task.sleep(for: .milliseconds(250))
        precondition(list.items.isEmpty)
        press("\r", keyCode: 36, in: panel)
        let deadline = ContinuousClock.now + .seconds(4)
        while .now < deadline {
            if case .ready = folders.transferReview { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .ready(.copy(let plan, _), _) = folders.transferReview else {
            fatalError("A inserção por Tab não preservou a prévia")
        }
        precondition(plan.source.path == downloads.appending(path: "P2.jpeg").path)
        precondition(plan.destination.path == output.appending(path: "P2.jpeg").path)
        precondition(!files.fileExists(atPath: plan.destination.path))
        press("\u{1b}", keyCode: 53, in: panel)
        panel.showFolderSettings()
        folders.revokeDownloads()
        guard let base = folders.bases.first(where: { $0.path == output.path }) else { fatalError("Destino ausente") }
        folders.remove(base)
        press("\u{1b}", keyCode: 53, in: panel)
        try await waitForListing(in: panel)
        precondition(panel.picker.needsAuthorization)
        type("mova p2")
        try await Task.sleep(for: .milliseconds(250))
        precondition(list.items.isEmpty)
        type("copy P2.jpeg to en")
        try await Task.sleep(for: .milliseconds(250))
        precondition(list.items.isEmpty)
        type("copie p2 de au")
        try await waitFor(1)
        tab("copie p2 de Aulas")
        print("T23: Tab, setas, Esc, origem, destino, aspas, permissões e prévia sem execução OK.")
    }

    @MainActor
    static func checkExplicitOrigin() async throws {
        // Synthetic volume paths exercise presentation only, without opening these locations.
        let drive = URL(filePath: "/Volumes/Disco A/Curso/2026/Aulas", directoryHint: .isDirectory)
        let other = URL(filePath: "/Volumes/Disco B/Curso/2026/Aulas", directoryHint: .isDirectory)
        let labels = PathSummary.folders([drive, other])
        precondition(labels[drive]?.contains("Disco A") == true && labels[other]?.contains("Disco B") == true)
        let paths = ["Turma A", "Turma B"].map {
            URL(filePath: "/Users/Teste/\($0)/Curso/2026/Aulas", directoryHint: .isDirectory)
        }
        let siblings = paths.map { $0.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
        precondition(Set(PathSummary.folders(siblings).values) == ["Turma A", "Turma B"])
        let names = PathSummary.folders(paths)
        precondition(names[paths[0]]?.contains("Turma A") == true && names[paths[1]]?.contains("Turma B") == true)
        precondition(!names.values.joined().contains("/Users"))

        let files = FileManager.default
        let root = files.homeDirectoryForCurrentUser.appending(path: "StogyOriginTest-\(UUID())")
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: root) }
        let downloads = root.appending(path: "Downloads")
        let a = root.appending(path: "A/Física")
        let b = root.appending(path: "B/Física")
        let output = root.appending(path: "Entregas")
        for folder in [downloads, a, b, output] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for folder in [downloads, a, b] {
            for file in ["Prova 1.pdf", "Prova 2.pdf"] {
                try Data(folder.path.utf8).write(to: folder.appending(path: file))
            }
        }
        let suite = "com.stogy.origin-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let access = DownloadsAccess(directory: downloads, bookmarks: FolderBookmarkStore(directory: root.appending(path: "Grant")))
        let picker = FolderPicker(defaults: defaults, bookmarks: FolderBookmarkStore(directory: root.appending(path: "Roots")),
                                  downloadsAccess: access)
        picker.register([a, b, output])
        let panel = SearchPanel(folderPicker: picker)
        defer { panel.orderOut(nil) }
        panel.show()
        try await waitForListing(in: panel)
        precondition(panel.picker.needsAuthorization)

        func submit(_ text: String, natural: Bool = false) {
            guard let field = panel.firstResponder as? NSTextView else { fatalError("Campo sem foco") }
            field.insertText(text, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
            press("\r", keyCode: 36, in: panel, modifiers: natural ? .option : [])
        }
        func wait(_ description: String, _ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(4)
            while !condition() && .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            precondition(condition(), "\(description): \(String(describing: picker.transferReview))")
        }
        submit("copie Prova de fisica para Entregas")
        try await wait("Escolha da origem") { if case .choosingOrigin = picker.transferReview { return true }; return false }
        precondition(Set(picker.matches.map(\.path)) == [a.path, b.path] && picker.highlighted == nil)
        press("\r", keyCode: 36, in: panel)
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        guard case .choosingOrigin = picker.transferReview else { fatalError("Origem ambígua confirmada") }
        press("\u{F700}", keyCode: 126, in: panel)
        let selected = picker.matches.last!
        try await checkPaths(in: panel, containing: [selected.path])
        press("\r", keyCode: 36, in: panel, repeating: true)
        guard case .choosingOrigin = picker.transferReview else { fatalError("Repetição escolheu a origem") }
        press("\r", keyCode: 36, in: panel)
        try await wait("Escolha de arquivo") { if case .choosingSource = picker.transferReview { return true }; return false }
        guard case .choosingSource(_, let candidates, _) = picker.transferReview else { fatalError("Faltou seleção") }
        precondition(picker.highlighted == nil && candidates.count == 2)
        precondition(candidates.allSatisfy { $0.url.deletingLastPathComponent().path == selected.path })
        press("\u{F701}", keyCode: 125, in: panel)
        press("\r", keyCode: 36, in: panel)
        try await wait("Prévia da cópia") { if case .ready = picker.transferReview { return true }; return false }
        guard case .ready(.copy(let copy, _), let id) = picker.transferReview else { fatalError("Faltou prévia") }
        precondition(id == selected.baseID && copy.source == candidates[0].url)
        precondition(copy.destination.deletingLastPathComponent().path == output.path)
        try await checkPaths(in: panel, containing: [copy.source.path, copy.destination.path])
        press("\r", keyCode: 36, in: panel)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(!files.fileExists(atPath: copy.destination.path))
        submit("Please move Prova 1.pdf from Física to Entregas.", natural: true)
        try await wait("Origem em inglês") { if case .choosingOrigin = picker.transferReview { return true }; return false }
        press("\u{1b}", keyCode: 53, in: panel)
        try access.authorize(downloads)
        submit("mova Prova 1.pdf de Inexistente para Entregas")
        try await wait("Origem ausente") { if case .missingOrigin = picker.transferReview { return true }; return false }
        picker.confirmReview()
        precondition(!picker.moving && files.fileExists(atPath: downloads.appending(path: "Prova 1.pdf").path))
        press("\u{1b}", keyCode: 53, in: panel)
        submit("copy Prova 1.pdf from Física to Downloads")
        try await wait("Origem para Downloads") { if case .choosingOrigin = picker.transferReview { return true }; return false }
        press("\u{F701}", keyCode: 125, in: panel)
        press("\r", keyCode: 36, in: panel)
        try await wait("Colisão em Downloads") { if case .failed = picker.transferReview { return true }; return false }
        guard case .failed(let reason) = picker.transferReview, reason.contains("Já existe") else { fatalError("Colisão ignorada") }
        let data = try Data(contentsOf: downloads.appending(path: "Prova 1.pdf"))
        precondition(data == Data(downloads.path.utf8))
        press("\u{1b}", keyCode: 53, in: panel)
        let newFolder = root.appending(path: "Originais")
        try files.createDirectory(at: newFolder, withIntermediateDirectories: false)
        let newFile = newFolder.appending(path: "Nota.txt")
        try Data("teste".utf8).write(to: newFile)
        let request = "mova Nota.txt de Originais para Entregas"
        submit(request)
        try await wait("Origem para autorizar") { if case .missingOrigin = picker.transferReview { return true }; return false }
        panel.acceptMissingFolder(newFolder)
        try await wait("Edição após autorizar origem") { !picker.loading && picker.screen == .downloads }
        precondition(picker.transferReview == nil && (panel.firstResponder as? NSTextView)?.string == request)
        precondition(files.fileExists(atPath: newFile.path) && !files.fileExists(atPath: output.appending(path: "Nota.txt").path))
        press("\r", keyCode: 36, in: panel)
        try await wait("Prévia após autorizar origem") { if case .ready = picker.transferReview { return true }; return false }
        guard case .ready(let plan, _) = picker.transferReview else { fatalError("Sem prévia") }
        precondition(plan.paths.source.path == newFile.path)
        press("\u{1b}", keyCode: 53, in: panel)
        submit("mova todos os arquivos da pasta Física para Entregas")
        try await wait("Origem de todos os arquivos") { if case .choosingOrigin = picker.transferReview { return true }; return false }
        precondition(picker.highlighted == nil && picker.matches.count == 2)
        let firstOrigin = picker.matches[0]
        press("\u{F701}", keyCode: 125, in: panel)
        press("\r", keyCode: 36, in: panel)
        try await wait("Prévia da origem escolhida") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let all, let base, .directFiles(nil)) = picker.transferReview else { fatalError("Faltou a origem") }
        precondition(base == firstOrigin.baseID && all.count == 2)
        precondition(all.allSatisfy { $0.paths.source.deletingLastPathComponent().path == firstOrigin.path })
        press("\r", keyCode: 36, in: panel)
        guard case .batchReady = picker.transferReview else { fatalError("Enter confirmou todos") }
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(all.allSatisfy { files.fileExists(atPath: $0.paths.source.path) && !files.fileExists(atPath: $0.paths.destination!.path) })

        submit("Please copy all files from Originais to Física.", natural: true)
        try await wait("Destino de todos os arquivos") { if case .choosingDestination = picker.transferReview { return true }; return false }
        precondition(picker.highlighted == nil)
        press("\u{F701}", keyCode: 125, in: panel)
        press("\r", keyCode: 36, in: panel)
        try await wait("Prévia com um arquivo direto") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let one, _, .directFiles(nil)) = picker.transferReview else { fatalError("Escopo perdido") }
        precondition(one.count == 1 && one[0].paths.source.path == newFile.path && one[0].action.batchTitle(1) == "Copiar 1 arquivo")
        press("\u{1b}", keyCode: 53, in: panel)
        submit("copie todos os arquivos para Entregas")
        try await wait("Todos de Downloads") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let implicit, _, .directFiles(nil)) = picker.transferReview else { fatalError("Sem Downloads") }
        precondition(implicit.count == 2 && implicit.allSatisfy { $0.paths.source.deletingLastPathComponent().path == downloads.path })
        press("\u{1b}", keyCode: 53, in: panel)
        print("OPS-02: todos os arquivos, origem e destino homônimos, Downloads, singular, Enter e Esc OK.")
        submit("copie todos os PDFs de Originais para Entregas")
        try await wait("Sem PDFs") { if case .failed = picker.transferReview { return true }; return false }
        guard case .failed(let empty) = picker.transferReview, empty.contains(".pdf"), empty.contains("Originais")
        else { fatalError("Faltou indicar tipo e origem") }
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        precondition(!picker.moving)
        press("\u{1b}", keyCode: 53, in: panel)

        submit("Please copy all TXT files from Originais to Física.", natural: true)
        try await wait("Destino dos TXT") { if case .choosingDestination = picker.transferReview { return true }; return false }
        precondition(picker.highlighted == nil)
        press("\u{F701}", keyCode: 125, in: panel)
        press("\r", keyCode: 36, in: panel)
        try await wait("Filtro por tipo após escolha") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let filtered, _, .directFiles(.fileExtension("txt"))) = picker.transferReview
        else { fatalError("Filtro perdido") }
        precondition(filtered.count == 1 && filtered[0].paths.source.path == newFile.path)
        press("\r", keyCode: 36, in: panel)
        guard case .batchReady = picker.transferReview else { fatalError("Enter confirmou o filtro") }
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(!files.fileExists(atPath: filtered[0].paths.destination!.path))
        print("OPS-02: filtro vazio, destino homônimo, arquivo único, Enter protegido e Esc OK.")
        for invalid in ["mova os últimos 0 arquivos para Entregas", "move the last downloads to Recipes"] {
            submit(invalid)
            try await wait("Quantidade inválida") { if case .failed = picker.transferReview { return true }; return false }
            guard case .failed(let message) = picker.transferReview, message.contains("maior que zero") else {
                fatalError("Faltou informar como corrigir a quantidade")
            }
            press("\u{1b}", keyCode: 53, in: panel)
        }
        submit("copie os últimos 4 arquivos de Originais para Entregas")
        try await wait("Quantidade menor que a pedida") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let fewer, _, .recent(let details)) = picker.transferReview else { fatalError("Faltou a contagem") }
        precondition(fewer.count == 1 && details.requested == 4 && details.files.map(\.name) == ["Nota.txt"])
        precondition(fewer[0].action.batchTitle(fewer.count) == "Copiar 1 arquivo")
        press("\r", keyCode: 36, in: panel)
        guard case .batchReady = picker.transferReview else { fatalError("Enter confirmou a quantidade menor") }
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(!files.fileExists(atPath: output.appending(path: "Nota.txt").path))
        submit("Please move the latest 1 file from Originais to Física.", natural: true)
        try await wait("Destino homônimo dos recentes") { if case .choosingDestination = picker.transferReview { return true }; return false }
        precondition(picker.highlighted == nil)
        press("\u{F701}", keyCode: 125, in: panel)
        press("\r", keyCode: 36, in: panel)
        try await wait("Prévia de arquivo recente após escolha") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let single, _, .recent(let choice)) = picker.transferReview else { fatalError("Origem perdida") }
        precondition(choice.requested == 1 && single[0].paths.source.path == newFile.path)
        press("\u{1b}", keyCode: 53, in: panel)
        submit("mova os últimos 4 arquivos baixados para Entregas")
        try await wait("Downloads recentes") { if case .batchReady = picker.transferReview { return true }; return false }
        guard case .batchReady(let received, _, .recent(let recent)) = picker.transferReview else { fatalError("Sem prévia de Downloads") }
        precondition(recent.requested == 4 && received.count == 2)
        precondition(received.allSatisfy { $0.paths.source.deletingLastPathComponent().path == downloads.path })
        press("\u{1b}", keyCode: 53, in: panel)
        print("OPS-02: recentes em Downloads, quantidade menor, singular, destino ambíguo, Enter e Esc OK.")
        submit("copie Nota.txt e Prova de Originais para Entregas")
        try await wait("Arquivo ausente no lote") { if case .failed = picker.transferReview { return true }; return false }
        press("\u{1b}", keyCode: 53, in: panel)
        for name in ["Prova 1.pdf", "Prova 2.pdf"] {
            try Data("prova".utf8).write(to: newFolder.appending(path: name))
        }
        for natural in [false, true] {
            submit(natural ? "Please copy Nota.txt and Prova from Originais to Entregas."
                           : "copie Nota.txt e Prova de Originais para Entregas", natural: natural)
            try await wait("Escolha do segundo arquivo") { picker.isChoosingCandidate }
            guard case .choosingSource(_, let options, let prior) = picker.transferReview else { fatalError("Faltou escolha") }
            precondition(prior.map(\.url.path) == [newFile.path] && options.count == 2 && picker.highlighted == nil)
            press("\u{F701}", keyCode: 125, in: panel)
            press("\r", keyCode: 36, in: panel)
            try await wait("Revisão do lote") { if case .batchReady = picker.transferReview { return true }; return false }
            guard case .batchReady(let plans, _, _) = picker.transferReview else { fatalError("Sem prévia") }
            precondition(plans.map { $0.paths.source.path } == [newFile.path, options[0].url.path])
            if natural {
                try await checkPaths(in: panel, containing: plans.flatMap { [$0.paths.source.path, $0.paths.destination!.path] })
            }
            press("\r", keyCode: 36, in: panel)
            guard case .batchReady = picker.transferReview else { fatalError("Enter confirmou o lote") }
            if !natural {
                press("\u{1b}", keyCode: 53, in: panel)
                precondition(!files.fileExists(atPath: output.appending(path: "Nota.txt").path))
            } else {
                press("\r", keyCode: 36, in: panel, modifiers: .command)
                try await wait("Resultado do lote") { picker.hasResult }
                guard case .batchCompleted(_, let errors) = picker.transferReview else { fatalError("Lote sem resultado") }
                precondition(errors.isEmpty && plans.allSatisfy { files.fileExists(atPath: $0.paths.destination!.path) })
                precondition(!files.fileExists(atPath: output.appending(path: options[1].name).path))
            }
        }
        print("OPS-02: seleção parcial por teclado, lista da prévia, Esc, Enter protegido e ⌘Enter OK.")
        print("OPS-01: origem homônima, arquivo parcial, teclado sem Downloads, Esc, origem ausente e colisão OK.")
        try await newAction(in: panel, keyCode: 36)
        try await waitForListing(in: panel)
        precondition(!panel.picker.needsAuthorization && panel.picker.matches.count == 2)
        for natural in [false, true] {
            submit(natural ? "Please rename all PDFs from Física to Aula-##."
                           : "renomeie todos os PDFs de Física para Aula-01, Aula-02...", natural: natural)
            try await wait("Origem de renomeação") { if case .choosingOrigin = picker.transferReview { return true }; return false }
            precondition(picker.highlighted == nil)
            let chosen = picker.matches[0]
            press("\u{F701}", keyCode: 125, in: panel)
            press("\r", keyCode: 36, in: panel)
            try await wait("Pares de renomeação") { if case .batchReady = picker.transferReview { return true }; return false }
            guard case .batchReady(let plans, let id, .directFiles(.fileExtension("pdf"))) = picker.transferReview
            else { fatalError("Filtro perdido na renomeação") }
            precondition(plans.count == 2 && id == chosen.baseID && plans[0].action.batchTitle(2) == "Renomear 2 arquivos")
            precondition(plans.allSatisfy { $0.action == .rename && $0.paths.source.deletingLastPathComponent().path == chosen.path })
            precondition(plans.compactMap { $0.paths.destination?.lastPathComponent } == ["Aula-01.pdf", "Aula-02.pdf"])
            press("\r", keyCode: 36, in: panel)
            guard case .batchReady = picker.transferReview else { fatalError("Enter renomeou o lote") }
            if !natural {
                press("\u{1b}", keyCode: 53, in: panel)
                precondition(plans.allSatisfy { files.fileExists(atPath: $0.paths.source.path) && !files.fileExists(atPath: $0.paths.destination!.path) })
            } else {
                press("\r", keyCode: 36, in: panel, modifiers: .command)
                try await wait("Renomeação confirmada") { picker.hasResult }
                guard case .batchCompleted(_, let errors) = picker.transferReview else { fatalError("Sem resultado") }
                precondition(errors.isEmpty && plans.allSatisfy { files.fileExists(atPath: $0.paths.destination!.path) })
            }
        }
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(!panel.isVisible && picker.transferReview == nil)
        print("OPS-02: renomeação por filtro, escolha de pasta, prévia dos pares, Enter, Esc e ⌘Enter OK.")
    }

    @MainActor
    static func checkFolderPermissions() async throws {
        let files = FileManager.default
        let root = files.homeDirectoryForCurrentUser.appending(path: "StogyPermissionsTest-\(UUID())")
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: root) }
        let downloads = root.appending(path: "Downloads")
        let personal = root.appending(path: "Pessoal/Aulas")
        let work = root.appending(path: "Trabalho/Aulas")
        let other = root.appending(path: "Revisão")
        for folder in [downloads, personal, work, other] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let source = downloads.appending(path: "Prova.txt")
        let contents = Data("arquivo fictício".utf8)
        try contents.write(to: source)
        let suite = "com.stogy.permissions-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FolderBookmarkStore(directory: root.appending(path: "Bookmarks"))
        let access = try authorizedDownloads(downloads)
        func reopen() -> FolderPicker {
            FolderPicker(defaults: defaults, bookmarks: store, downloadsAccess: access)
        }
        func wait(line: UInt = #line, _ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(4)
            while !condition() && .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
            precondition(condition(), "Estado de autorização não atingido na linha \(line)")
        }
        let first = reopen()
        first.register([personal, work, personal])
        try await wait { !first.loading }
        precondition(first.settingsError != nil && first.bases.count == 2)
        let picker = reopen()
        precondition(picker.bases == first.bases)
        let panel = SearchPanel(folderPicker: picker)
        defer { panel.orderOut(nil) }
        func cancelSelector(multiple: Bool) async throws {
            press("o", keyCode: 31, in: panel, modifiers: .command)
            guard let dialog = try await waitForSheet(in: panel) as? NSOpenPanel else {
                fatalError("Faltou o seletor de pastas")
            }
            precondition(dialog.canChooseDirectories && !dialog.canChooseFiles && dialog.allowsMultipleSelection == multiple)
            dialog.cancel(nil)
            try await wait { panel.attachedSheet == nil }
        }
        panel.showFolderSettings()
        try await wait { !picker.loading }
        precondition(picker.downloadsStatus == .available && picker.unavailable.isEmpty)
        try await checkPaths(in: panel, containing: [personal.path, work.path, downloads.path])
        try await cancelSelector(multiple: true)
        precondition(picker.bases == first.bases)
        let base = picker.bases.first { $0.path == personal.path }!
        picker.register(other, replacing: base.id)
        try await wait { !picker.loading }
        precondition(picker.settingsError != nil && reopen().bases == first.bases)
        picker.revokeDownloads()
        precondition(access.status() == .notAuthorized && reopen().bases == first.bases)
        picker.authorizeDownloads(other)
        precondition(picker.settingsError != nil && access.status() == .notAuthorized)
        picker.authorizeDownloads(downloads)
        precondition(access.status() == .available)
        press("\u{1b}", keyCode: 53, in: panel)
        try await waitForListing(in: panel)
        // The file list can finish before the native sheet has returned keyboard focus.
        try await wait { panel.firstResponder is NSTextView }
        guard let editor = panel.firstResponder as? NSTextView else { fatalError("Campo sem foco") }
        let request = "copie Prova.txt para Revisao"
        editor.insertText(request, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        press("\r", keyCode: 36, in: panel)
        try await wait { if case .missingDestination = picker.transferReview { return true }; return false }
        try await cancelSelector(multiple: false)
        precondition(picker.commandText == request && picker.bases == first.bases)
        panel.acceptMissingFolder(root)
        guard case .failed = picker.transferReview else { fatalError("Pasta superior indevidamente aceita") }
        precondition(reopen().bases == first.bases)
        press("\u{1b}", keyCode: 53, in: panel)
        press("\r", keyCode: 36, in: panel)
        try await wait { if case .missingDestination = picker.transferReview { return true }; return false }
        panel.acceptMissingFolder(other)
        try await wait { !picker.loading }
        precondition(reopen().bases.count == 3 && picker.transferReview == nil)
        precondition(picker.screen == .downloads && (panel.firstResponder as? NSTextView)?.string == request)
        picker.confirmReview()
        precondition(!picker.moving && !files.fileExists(atPath: other.appending(path: "Prova.txt").path))

        guard let field = panel.firstResponder as? NSTextView else { fatalError("Campo sem foco após autorizar") }
        field.insertText("mova Prova.txt para Aulas", replacementRange: NSRange(location: 0, length: field.string.utf16.count))
        press("\r", keyCode: 36, in: panel)
        try await wait { if case .choosingDestination = picker.transferReview { return true }; return false }
        precondition(picker.highlighted == nil && Set(picker.matches.map(\.path)) == [personal.path, work.path])
        picker.highlighted = personal.path
        picker.reviewCandidate()
        try await wait { if case .ready = picker.transferReview { return true }; return false }
        guard case .ready(let preview, _) = picker.transferReview else { fatalError("Prévia ausente") }
        precondition(preview.paths.destination?.path == personal.appending(path: "Prova.txt").path)
        // Simulate revocation after preview by another instance of the settings screen.
        let settings = reopen()
        settings.remove(base)
        picker.confirmReview()
        try await wait { if case .failed = picker.transferReview { return true }; return false }
        guard case .failed(let reason) = picker.transferReview, reason.contains("Configurar pastas") else {
            fatalError("Sem orientação para reautorizar o destino")
        }
        let remaining = reopen()
        precondition(Set(remaining.bases.map(\.path)) == [work.path, other.path])
        precondition(access.status() == .available)
        for folder in remaining.bases {
            try folder.withAccess { precondition($0.path == folder.path) }
        }
        for folder in [work, personal, other] {
            precondition(!files.fileExists(atPath: folder.appending(path: "Prova.txt").path))
        }
        let preserved = try Data(contentsOf: source)
        precondition(preserved == contents)

        // An inaccessible record remains independently revocable, even with unreadable metadata.
        let invalidID = UUID()
        let record = root.appending(path: "Bookmarks/\(invalidID.uuidString).plist")
        try Data("registro inválido".utf8).write(to: record)
        let damaged = reopen()
        damaged.screen = .settings
        damaged.reload()
        try await wait { !damaged.loading }
        precondition(damaged.unavailable == [invalidID])
        damaged.remove(damaged.bases.first { $0.id == invalidID }!)
        try await wait { !damaged.loading }
        precondition(damaged.unavailable.isEmpty && reopen().bases == remaining.bases)
        print("Permissões: seletor múltiplo, cancelamento, homônimos, reabertura, destino contextual e revogação após prévia OK.")
    }

    @MainActor
    static func checkDownloadsAccess() async throws {
        let files = FileManager.default
        let root = files.homeDirectoryForCurrentUser.appending(path: "StogyAccessTest-\(UUID())")
        let downloads = root.appending(path: "Downloads")
        try files.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let note = downloads.appending(path: "Nota.txt")
        try Data("teste".utf8).write(to: note)
        let store = FolderBookmarkStore(directory: root.appending(path: "Grants"))
        let access = DownloadsAccess(directory: downloads, bookmarks: store)
        let panel = SearchPanel(folderPicker: FolderPicker(
            bookmarks: FolderBookmarkStore(directory: root.appending(path: "Destinations")), downloadsAccess: access
        ))
        defer { panel.orderOut(nil) }

        panel.show()
        try await waitForListing(in: panel)
        precondition(panel.picker.needsAuthorization && panel.attachedSheet == nil)
        press("n", keyCode: 45, in: panel)
        let filterDeadline = ContinuousClock.now + .seconds(2)
        while panel.picker.query != "n" && ContinuousClock.now < filterDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(panel.picker.query == "n", "O campo não recebeu o filtro")
        press("\r", keyCode: 36, in: panel)
        let sheet = try await waitForSheet(in: panel)
        guard let dialog = sheet as? NSOpenPanel else { fatalError("Faltou o seletor nativo") }
        dialog.cancel(nil)
        let deadline = ContinuousClock.now + .seconds(3)
        while panel.attachedSheet != nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        let saved = try store.savedFolders()
        precondition(saved.isEmpty && panel.picker.needsAuthorization && panel.picker.query == "n")
        panel.picker.authorize(root, using: access)
        precondition(panel.picker.needsAuthorization && panel.picker.message.contains("Selecione"))
        panel.picker.authorize(downloads, using: access)
        try await waitForListing(in: panel)
        precondition(panel.picker.query == "n", "Filtro perdido após autorização")
        precondition(panel.picker.matches.map(\.name) == ["Nota.txt"], "Falha na listagem: \(panel.picker.message)")
        panel.orderOut(nil)
        panel.show()
        try await waitForListing(in: panel)
        precondition(panel.picker.matches.map(\.name) == ["Nota.txt"] && panel.attachedSheet == nil)
        let records = try store.savedFolders()
        try store.remove(records[0].id)
        panel.orderOut(nil)
        panel.show()
        try await waitForListing(in: panel)
        precondition(panel.picker.needsAuthorization && panel.picker.matches.isEmpty && panel.attachedSheet == nil)
        print("Downloads: seletor, cancelamento, autorização, filtro preservado, reabertura e revogação OK")
    }

    @MainActor
    static func checkPanel() async throws {
        let files = FileManager.default
        let folder = files.homeDirectoryForCurrentUser.appending(path: "StogyAccessTest-\(UUID())")
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: folder) }
        try Data().write(to: folder.appendingPathComponent("Relatório.pdf"))
        try Data().write(to: folder.appendingPathComponent("Notas.txt"))
        let suite = "com.stogy.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let bookmarks = FolderBookmarkStore(directory: folder.appendingPathComponent("Bookmarks"))
        let folderPicker = FolderPicker(defaults: defaults, bookmarks: bookmarks,
                                        downloadsAccess: try authorizedDownloads(folder), interpretTransfer: { text in
            if text == "Modelo indisponível" { throw NaturalTransferError.unavailable }
            // Simulate an interpreter that returns a result even after being canceled.
            try? await Task.sleep(for: .milliseconds(100))
            return try FileCommand(action: .rename, filename: "Relatório.pdf", targetName: "Relatório final.pdf")
        })
        let panel = SearchPanel(folderPicker: folderPicker)

        for cycle in 1...2 {
            if cycle == 2 {
                try Data().write(to: folder.appendingPathComponent("Novo.txt"))
            }
            panel.show()
            panel.show()
            precondition(NSApp.windows.filter { $0 is SearchPanel && $0.isVisible }.count == 1)
            precondition(NSApp.keyWindow === panel)
            guard let editor = panel.firstResponder as? NSTextView else {
                fatalError("Campo sem foco no ciclo \(cycle)")
            }
            precondition(editor.string.isEmpty)
            let expectedCount = cycle + 1
            try await waitForListing(in: panel)
            let matches = panel.picker.matches
            precondition(matches.count == expectedCount)
            precondition(panel.picker.highlighted == matches[0].id)
            press("\u{F701}", keyCode: 125, in: panel)
            precondition(panel.picker.highlighted == matches[1].id)
            press("\u{F700}", keyCode: 126, in: panel)
            precondition(panel.picker.highlighted == matches[0].id)

            press("e", keyCode: 14, in: panel)
            precondition(editor.string == "e")
            precondition(panel.picker.matches.map(\.name) == ["Relatório.pdf"])
            if cycle == 1 { try await checkPaths(in: panel, containing: [panel.picker.matches[0].url.path]) }
            press("\r", keyCode: 36, in: panel)
            precondition(panel.picker.chosen?.name == "Relatório.pdf")
            precondition(folderPicker.screen == .destinations && folderPicker.query.isEmpty)
            guard let destinationEditor = panel.firstResponder as? NSTextView else {
                fatalError("Campo de destino sem foco")
            }
            precondition(destinationEditor.string.isEmpty)
            press("p", keyCode: 35, in: panel)
            precondition(folderPicker.query == "p")
            panel.showFolderSettings()
            precondition(folderPicker.screen == .settings)
            press("\u{1b}", keyCode: 53, in: panel)
            precondition(panel.isVisible && folderPicker.screen == .destinations && folderPicker.query == "p")
            press("\u{1b}", keyCode: 53, in: panel)
            precondition(panel.isVisible && folderPicker.screen == .downloads && panel.picker.chosen == nil)
            precondition((panel.firstResponder as? NSTextView)?.string == "e")
            press("\u{1b}", keyCode: 53, in: panel, repeating: true)
            press("\r", keyCode: 36, in: panel, repeating: true)
            precondition(panel.isVisible && folderPicker.screen == .downloads)
            if cycle == 2 {
                precondition(panel.makeFirstResponder(nil))
            }
            press("\u{1b}", keyCode: 53, in: panel)
            precondition(!panel.isVisible, "Esc não fechou o painel")
            print("Ciclo \(cycle): foco, filtro, setas, Enter e Esc OK")
        }
        panel.show()
        try await waitForListing(in: panel)
        let initialSize = panel.frame.size
        guard let editor = panel.firstResponder as? NSTextView else {
            fatalError("Campo sem foco antes da revisão")
        }
        editor.insertText(#"renomeie "Relatório.pdf" para "Relatório final.pdf""#,
                          replacementRange: NSRange(location: 0, length: 0))
        press("\r", keyCode: 36, in: panel)
        let reviewDeadline = Date().addingTimeInterval(2)
        while Date() < reviewDeadline {
            if case .ready = folderPicker.transferReview { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .ready(.rename(let paths), _) = folderPicker.transferReview else {
            fatalError("Prévia de renomeação indisponível: \(String(describing: folderPicker.transferReview))")
        }
        try await checkPaths(in: panel, containing: [paths.source.path, paths.destination.path])
        panel.contentView?.layoutSubtreeIfNeeded()
        precondition(panel.frame.size == initialSize, "A prévia redimensionou o painel")
        press("\u{1b}", keyCode: 53, in: panel)
        press("\u{1b}", keyCode: 53, in: panel)
        print("Prévia de renomeação preservou o tamanho do painel")

        panel.show()
        press(",", keyCode: 43, in: panel, modifiers: .command, repeating: true)
        precondition(folderPicker.screen == .downloads)
        press(",", keyCode: 43, in: panel, modifiers: .command)
        precondition(folderPicker.screen == .settings)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(folderPicker.screen == .downloads && panel.firstResponder is NSTextView)
        press("\u{1b}", keyCode: 53, in: panel)

        panel.show()
        try await waitForListing(in: panel)
        guard let requestEditor = panel.firstResponder as? NSTextView else {
            fatalError("Campo sem foco antes da interpretação")
        }
        let request = "Quero mudar o nome de Relatório.pdf para Relatório final.pdf."
        requestEditor.insertText(request, replacementRange: NSRange(location: 0, length: 0))
        press("\r", keyCode: 36, in: panel, modifiers: .option)
        // Let AppKit process the screen change before the next simulated keystroke.
        await Task.yield()
        panel.contentView?.layoutSubtreeIfNeeded()
        guard case .interpreting = folderPicker.transferReview else { fatalError("Interpretação não iniciada") }
        precondition(panel.picker.query == request)
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        press("\u{1b}", keyCode: 53, in: panel)
        try await Task.sleep(for: .milliseconds(150))
        precondition(folderPicker.transferReview == nil && folderPicker.screen == .downloads)
        guard let editedRequest = panel.firstResponder as? NSTextView else {
            fatalError("Campo sem foco ao cancelar a interpretação")
        }
        precondition(editedRequest.string == request, "Pedido mudou durante o cancelamento")
        press("\r", keyCode: 36, in: panel, modifiers: .option)
        let renameDeadline = Date().addingTimeInterval(2)
        while Date() < renameDeadline {
            if case .ready = folderPicker.transferReview { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .ready(let rename, _) = folderPicker.transferReview else {
            fatalError("Prévia da renomeação em linguagem natural indisponível")
        }
        precondition(rename.action == .rename && rename.paths.source.lastPathComponent == "Relatório.pdf")
        let finalName = folder.appendingPathComponent("Relatório final.pdf")
        precondition(rename.paths.destination?.path == finalName.path)
        press("\r", keyCode: 36, in: panel)
        precondition(!files.fileExists(atPath: finalName.path))
        press("\u{1b}", keyCode: 53, in: panel)
        guard let fallbackEditor = panel.firstResponder as? NSTextView else {
            fatalError("Campo sem foco ao sair da prévia")
        }
        fallbackEditor.insertText("Modelo indisponível", replacementRange: NSRange(location: 0, length: request.utf16.count))
        press("\r", keyCode: 36, in: panel, modifiers: .option)
        let fallbackDeadline = Date().addingTimeInterval(2)
        while Date() < fallbackDeadline {
            if case .interpretationFailed = folderPicker.transferReview { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .interpretationFailed(let message) = folderPicker.transferReview else {
            fatalError("O painel não sinalizou a indisponibilidade do modelo")
        }
        precondition(message.contains("comandos dos exemplos"))
        press("\u{1b}", keyCode: 53, in: panel)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(files.fileExists(atPath: folder.appendingPathComponent("Relatório.pdf").path))
        print("Prévia de renomeação em linguagem natural, cancelamento e fallback OK")
    }

    @MainActor
    static func checkCommandResolution() async throws {
        let files = FileManager.default
        // Use a temporary directory under the home folder so the bookmark and inventory share the same path spelling.
        let fixture = files.homeDirectoryForCurrentUser.appending(path: "StogyNameTest-\(UUID())")
        let downloads = fixture.appending(path: "Downloads")
        let base = fixture.appending(path: "Destinos", directoryHint: .isDirectory)
        let physics = base.appending(path: "Físico Química")
        let variant = base.appending(path: "Fisico Quimica")
        let compilers = base.appending(path: "Compiladores")
        try files.createDirectory(at: fixture, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: fixture) }
        for folder in [downloads, physics, compilers] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let original = downloads.appending(path: "p2.jpeg")
        let contents = Data("arquivo fictício".utf8)
        try contents.write(to: original)
        for name in ["Relatorio.pdf", "Relatório.pdf", "Prova final.jpeg"] {
            try contents.write(to: downloads.appending(path: name), options: .withoutOverwriting)
        }

        let suite = "com.stogy.name-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let bookmarks = FolderBookmarkStore(directory: fixture.appending(path: "Bookmarks"))
        let picker = FolderPicker(defaults: defaults, bookmarks: bookmarks,
                                  downloadsAccess: try authorizedDownloads(downloads),
                                  sendToTrash: { _, _ in fatalError("O teclado confirmou o Lixo") })
        picker.register(base, replacing: nil)
        precondition(picker.bases.count == 1)
        let panel = SearchPanel(folderPicker: picker)
        defer { panel.orderOut(nil) }

        // Edit in place after Esc. Reopening for each input can cancel a newer review on resignKey.
        panel.show()
        try await waitForListing(in: panel)
        func submit(_ text: String, modifiers: NSEvent.ModifierFlags = []) {
            guard let editor = panel.firstResponder as? NSTextView else {
                fatalError("Campo de comando sem foco")
            }
            editor.insertText(text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            precondition(editor.string == text, "Texto incorreto ao enviar \(text)")
            press("\r", keyCode: 36, in: panel, modifiers: modifiers)
            precondition(picker.commandText == text, "Pedido não recebido: \(text)")
        }

        func waitForReview() async throws {
            let deadline = ContinuousClock.now + .seconds(4)
            while ContinuousClock.now < deadline {
                switch picker.transferReview {
                case .ready, .choosingSource, .choosingDestination, .failed:
                    return
                case .interpretationFailed(let message):
                    fatalError(message)
                default:
                    try await Task.sleep(for: .milliseconds(10))
                }
            }
            fatalError("Resolução pendente para \(picker.commandText ?? "sem pedido"): \(String(describing: picker.transferReview))")
        }

        func expectMovePreview(to folder: URL, source: URL = original) async throws {
            try await waitForReview()
            guard case .ready(let plan, _) = picker.transferReview else {
                fatalError("Prévia de movimentação indisponível: \(String(describing: picker.transferReview))")
            }
            precondition(plan.action == .move && plan.paths.source.path == source.path)
            precondition(plan.paths.destination?.path == folder.appending(path: source.lastPathComponent).path)
            press("\r", keyCode: 36, in: panel)
            guard case .ready = picker.transferReview else { fatalError("Enter simples alterou a prévia") }
            press("\u{1b}", keyCode: 53, in: panel)
            precondition(picker.transferReview == nil)
        }

        for text in [
            #"mova "P2.JPEG" para "Físico Quimica""#,
            "mova P2.JPEG para fisico química",
            "move P2.JPEG to fisico química",
            #"mova "p2.jpeg" para Físico Química"#,
            "mova p2.jpeg para “Físico Química”"
        ] {
            submit(text)
            try await expectMovePreview(to: physics)
        }
        let spacedFile = downloads.appending(path: "Prova final.jpeg")
        let reviews: [(String, FileCommand.Action, URL?)] = [
            (#"copie Prova final.jpeg para "Físico Química""#, .copy, physics.appending(path: "Prova final.jpeg")),
            ("renomeie “Prova final.jpeg” para Prova revisada.jpeg", .rename, downloads.appending(path: "Prova revisada.jpeg")),
            ("renomeie Prova final para Revisada", .rename, downloads.appending(path: "Revisada")),
            ("envie Prova final.jpeg ao Lixo", .trash, nil),
            ("copy Prova final.jpeg from Downloads to Físico Química", .copy, physics.appending(path: "Prova final.jpeg")),
            ("rename “Prova final.jpeg” to Prova revisada.jpeg", .rename, downloads.appending(path: "Prova revisada.jpeg")),
            ("send Prova final.jpeg to Trash", .trash, nil),
            ("move Prova final.jpeg to the Trash", .trash, nil),
            ("delete Prova final.jpeg", .trash, nil)
        ]
        for (text, action, destination) in reviews {
            submit(text)
            try await waitForReview()
            guard case .ready(let plan, _) = picker.transferReview else { fatalError("Prévia ausente para \(text)") }
            precondition(plan.action == action && plan.paths.source.path == spacedFile.path)
            precondition(plan.paths.destination?.path == destination?.path)
            press("\r", keyCode: 36, in: panel)
            if action == .trash { press("\r", keyCode: 36, in: panel, modifiers: .command) }
            guard case .ready = picker.transferReview else { fatalError("Confirmação indevida") }
            press("\u{1b}", keyCode: 53, in: panel)
        }
        let spacedContents = try Data(contentsOf: spacedFile)
        precondition(spacedContents == contents)

        for text in ["mova p2.jpeg para “Físico Química", "mova p2.jpeg para Físico para Química",
                     "move p2.jpeg to A to B", "copy all PDFs or images from Downloads to Documents",
                     "move p2.jpeg from Desktop from Docs to Compiladores"] {
            submit(text)
            try await waitForReview()
            guard case .failed(let message) = picker.transferReview, message.contains("aspas") else {
                fatalError("Faltou orientação para delimitar os nomes")
            }
            press("\u{1b}", keyCode: 53, in: panel)
            precondition((panel.firstResponder as? NSTextView)?.string == text)
        }
        print("Enter com aspas opcionais ou mistas, nomes com espaços e edição de comandos ambíguos OK.")
        submit("Move p2.jpeg to Compiladores", modifiers: .option)
        try await expectMovePreview(to: compilers)
        submit("de o nome Avaliação final.jpeg ao arquivo p2.jpeg.", modifiers: .option)
        try await waitForReview()
        guard case .ready(.rename(let preview), _) = picker.transferReview else { fatalError("Faltou a prévia híbrida") }
        precondition(preview.source.path == original.path && preview.destination.lastPathComponent == "Avaliação final.jpeg")
        press("\r", keyCode: 36, in: panel)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(files.fileExists(atPath: original.path) && !files.fileExists(atPath: preview.destination.path))
        submit("Guarde p2 na pasta compiladores.", modifiers: .option)
        try await expectMovePreview(to: compilers)
        submit("Please move p2 to compiladores.", modifiers: .option)
        try await expectMovePreview(to: compilers)
        for text in ["mova p2 para Compiladores", "move p2.jpeg to Compiladores", "move p2 to Compiladores"] {
            submit(text)
            try await expectMovePreview(to: compilers)
        }
        print("PT-BR/EN: prévias de quatro ações, Enter e confirmação destrutiva protegida OK.")

        try files.createDirectory(at: variant, withIntermediateDirectories: false)
        submit(#"mova "p2.jpeg" para "Físico Química""#)
        try await expectMovePreview(to: physics)
        submit(#"mova "p2.jpeg" para "FISICO QUIMICA""#)
        try await waitForReview()
        let choices = picker.matches
        precondition(Set(choices.map(\.url.path)) == Set([physics.path, variant.path]))
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        press("\r", keyCode: 36, in: panel)
        guard case .choosingDestination = picker.transferReview, picker.highlighted == nil else {
            fatalError("Destino ambíguo foi escolhido automaticamente")
        }
        press("\u{F701}", keyCode: 125, in: panel)
        guard let selected = choices.first(where: { $0.id == picker.highlighted }) else {
            fatalError("Seta não selecionou um destino")
        }
        press("\r", keyCode: 36, in: panel)
        try await expectMovePreview(to: selected.url)

        func chooseSource(from expected: Set<String>) async throws -> URL {
            try await waitForReview()
            guard case .choosingSource(_, let candidates, _) = picker.transferReview else {
                fatalError("Faltou a escolha do arquivo para \(expected)")
            }
            precondition(Set(candidates.map(\.name)) == expected && picker.highlighted == nil)
            press("\r", keyCode: 36, in: panel, modifiers: .command)
            press("\r", keyCode: 36, in: panel)
            guard case .choosingSource = picker.transferReview else { fatalError("Escolha automática de origem") }
            press("\u{F701}", keyCode: 125, in: panel)
            precondition(picker.highlighted == candidates[0].url.path)
            if candidates.count > 1 {
                press("\u{F701}", keyCode: 125, in: panel)
                precondition(picker.highlighted == candidates[1].url.path)
                press("\u{F700}", keyCode: 126, in: panel)
                precondition(picker.highlighted == candidates[0].url.path)
                press("\u{F701}", keyCode: 125, in: panel)
            }
            let chosen = candidates.first { $0.url.path == picker.highlighted }!
            press("\r", keyCode: 36, in: panel)
            return chosen.url
        }

        submit("renomeie RELATORIO.PDF para Novo nome.pdf")
        let report = try await chooseSource(from: ["Relatorio.pdf", "Relatório.pdf"])
        try await waitForReview()
        guard case .ready(.rename(let rename), _) = picker.transferReview else { fatalError("Faltou a renomeação") }
        precondition(rename.source.path == report.path && rename.destination.lastPathComponent == "Novo nome.pdf")
        press("\u{1b}", keyCode: 53, in: panel)

        submit("mova inexistente para Compiladores")
        try await waitForReview()
        guard case .failed(let missing) = picker.transferReview, missing.contains("Arquivo não encontrado") else {
            fatalError("Faltou o aviso de arquivo ausente")
        }
        press("\u{1b}", keyCode: 53, in: panel)

        let preserved = try Data(contentsOf: original)
        precondition(preserved == contents)
        for folder in [physics, variant, compilers] {
            let entries = try files.contentsOfDirectory(atPath: folder.path)
            precondition(entries.isEmpty)
        }
        print("Nomes completos: acentos, caixa, prioridade literal, ambiguidades e Esc sem mutação OK.")

        let pdf = downloads.appending(path: "p2.pdf")
        try contents.write(to: pdf)
        submit("mova p2 para Compiladores")
        let selectedFile = try await chooseSource(from: ["p2.jpeg", "p2.pdf"])
        try await expectMovePreview(to: compilers, source: selectedFile)

        let photos: Set<String> = ["p2_25.jpeg", "p2_2027.jpeg"]
        try files.moveItem(at: original, to: downloads.appending(path: "p2_25.jpeg"))
        try files.moveItem(at: pdf, to: downloads.appending(path: "arquivo.pdf"))
        try contents.write(to: downloads.appending(path: "p2_2027.jpeg"))
        let request = "mova p2 para fisico química"
        submit(request)
        try await waitForReview()
        guard case .choosingSource = picker.transferReview else { fatalError("Faltou a escolha de origem") }
        press("\u{F701}", keyCode: 125, in: panel)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(picker.transferReview == nil && (panel.firstResponder as? NSTextView)?.string == request)
        precondition(picker.highlighted == nil)

        submit("Could you move p2 to fisico química?", modifiers: .option)
        let photo = try await chooseSource(from: photos)
        try await waitForReview()
        guard case .choosingDestination = picker.transferReview, picker.highlighted == nil else {
            fatalError("Escolher o arquivo também selecionou uma pasta")
        }
        press("\u{F700}", keyCode: 126, in: panel)
        let destination = picker.matches.last!.url
        press("\r", keyCode: 36, in: panel)
        try await expectMovePreview(to: destination, source: photo)

        submit("envie 2027 ao Lixo")
        let onlyPhoto = try await chooseSource(from: ["p2_2027.jpeg"])
        try await waitForReview()
        guard case .ready(.trash(let trash), _) = picker.transferReview else { fatalError("Faltou a prévia do Lixo") }
        precondition(trash.source.path == onlyPhoto.path)
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(files.fileExists(atPath: onlyPhoto.path))

        submit("Please make a copy of P2.JPEG in Compiladores.", modifiers: .option)
        let copySource = try await chooseSource(from: photos)
        try await waitForReview()
        guard case .ready(.copy(let copy, _), _) = picker.transferReview else { fatalError("Faltou a prévia de cópia") }
        precondition(copy.source.path == copySource.path && copy.destination.lastPathComponent == copySource.lastPathComponent)
        let beforeApproval = try files.contentsOfDirectory(atPath: compilers.path)
        precondition(beforeApproval.isEmpty)
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        try await waitForMove(picker)
        let copiedNames = try files.contentsOfDirectory(atPath: compilers.path)
        precondition(copiedNames == [copySource.lastPathComponent])
        precondition(photos.allSatisfy { files.fileExists(atPath: downloads.appending(path: $0).path) })
        print("Nome sem extensão, sugestão parcial, setas, origem e destino, cancelamento e cópia aprovada OK.")
    }

    @MainActor
    static func checkDictatedCommand() async throws {
        let files = FileManager.default
        let temporary = files.homeDirectoryForCurrentUser.appending(path: "StogyAccessTest-\(UUID())", directoryHint: .isDirectory)
        try files.createDirectory(at: temporary, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: temporary) }
        guard let canonicalPath = realpath(temporary.path, nil) else { throw POSIXError(.ENOENT) }
        defer { free(canonicalPath) }
        let folder = URL(fileURLWithPath: String(cString: canonicalPath), isDirectory: true)
        let original = folder.appending(path: "Rascunho.txt")
        let destination = folder.appending(path: "Revisado.txt")
        let contents = Data("arquivo fictício".utf8)
        try contents.write(to: original)
        let command = try FileCommand(action: .rename, filename: "Rascunho.txt", targetName: "Revisado.txt")
        let transcript = "Renomeie Rascunho.txt para Revisado.txt."
        let suite = "com.stogy.dictation-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let picker = FolderPicker(defaults: defaults, bookmarks: FolderBookmarkStore(directory: folder),
                                  downloadsAccess: try authorizedDownloads(folder),
                                  interpretTransfer: { text in
            precondition(text == transcript)
            return command
        })
        let panel = SearchPanel(folderPicker: picker)
        defer { panel.orderOut(nil) }
        panel.show()
        guard let editor = panel.firstResponder as? NSTextView else {
            fatalError("Campo sem foco para a entrada de texto do macOS")
        }
        precondition(editor.inputContext != nil)

        // Exercise the native text input interface with a simulated transcript and no audio.
        let partial = "Renomeie Rascunho"
        editor.setMarkedText(partial, selectedRange: NSRange(location: partial.utf16.count, length: 0),
                             replacementRange: NSRange(location: 0, length: 0))
        precondition(editor.hasMarkedText())
        press("\r", keyCode: 36, in: panel, modifiers: .option)
        precondition(picker.screen == .downloads && picker.transferReview == nil)
        editor.insertText(transcript, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        precondition(!editor.hasMarkedText() && editor.string == transcript)
        precondition(panel.picker.query == transcript && picker.transferReview == nil)
        precondition(files.fileExists(atPath: original.path) && !files.fileExists(atPath: destination.path))

        press("\r", keyCode: 36, in: panel, modifiers: .option)
        guard case .interpreting = picker.transferReview else {
            fatalError("Interpretação da transcrição não iniciada: \(String(describing: picker.transferReview))")
        }
        let deadline = ContinuousClock.now + .seconds(3)
        while .now < deadline {
            if case .ready = picker.transferReview { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .ready(let plan, _) = picker.transferReview else {
            fatalError("Prévia do texto ditado indisponível: \(String(describing: picker.transferReview))")
        }
        precondition(plan.action == .rename && plan.paths.destination?.path == destination.path)
        press("\r", keyCode: 36, in: panel)
        precondition(files.fileExists(atPath: original.path) && !files.fileExists(atPath: destination.path))
        press("\r", keyCode: 36, in: panel, modifiers: .command, repeating: true)
        guard case .ready = picker.transferReview else { fatalError("Repetição confirmou o plano") }
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        precondition(picker.moving)
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        press("\r", keyCode: 36, in: panel)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(picker.moving && panel.isVisible)
        let executionDeadline = ContinuousClock.now + .seconds(3)
        while .now < executionDeadline {
            if case .completed = picker.transferReview { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .completed = picker.transferReview else { fatalError("Renomeação fictícia não concluída") }
        let renamed = try Data(contentsOf: destination)
        precondition(renamed == contents && !files.fileExists(atPath: original.path))
        print("Entrada de texto do macOS: composição, transcrição editável, prévia e confirmação validadas.")

        try await newAction(in: panel, keyCode: 36)
        try await waitForListing(in: panel)
        press("\r", keyCode: 36, in: panel, repeating: true)
        precondition(picker.screen == .downloads && panel.picker.chosen == nil)
        guard let next = panel.firstResponder as? NSTextView else { fatalError("Sem foco após Enter") }
        let secondCommand = "renomeie \(destination.lastPathComponent) para \(original.lastPathComponent)"
        next.insertText(secondCommand, replacementRange: NSRange(location: 0, length: 0))
        press("\r", keyCode: 36, in: panel, modifiers: .option, repeating: true)
        precondition(picker.transferReview == nil)
        press("\r", keyCode: 36, in: panel)
        let reviewDeadline = ContinuousClock.now + .seconds(3)
        while .now < reviewDeadline {
            if case .ready = picker.transferReview { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .ready(.rename(let second), _) = picker.transferReview else { fatalError("Sem segunda prévia") }
        precondition(second.source.path == destination.path && second.destination.path == original.path)
        press("\r", keyCode: 36, in: panel)
        precondition(!picker.moving && !files.fileExists(atPath: original.path))
        press("\u{3}", keyCode: 76, in: panel, modifiers: .command)
        try await waitForMove(picker)
        precondition(picker.hasResult && files.fileExists(atPath: original.path))
        try await newAction(in: panel, keyCode: 76)
        print("T19–T22: dois comandos sem mouse, confirmação distinta, bloqueio de repetição, Enter e teclado numérico OK.")
    }

    @MainActor
    static func checkAuthorizedFileSearch() async throws {
        let files = FileManager.default
        let temporary = files.homeDirectoryForCurrentUser.appending(path: "StogyAccessTest-\(UUID())")
        try files.createDirectory(at: temporary, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: temporary) }
        guard let canonicalPath = realpath(temporary.path, nil) else { throw POSIXError(.ENOENT) }
        defer { free(canonicalPath) }
        let fixture = URL(fileURLWithPath: String(cString: canonicalPath), isDirectory: true)
        let authorized = fixture.appending(path: "Autorizada", directoryHint: .isDirectory)
        let deep = String(repeating: "Semestre de engenharia ", count: 6)
        let nested = authorized.appending(path: deep).appending(path: "Subpasta", directoryHint: .isDirectory)
        let outside = fixture.appending(path: "Fora", directoryHint: .isDirectory)
        let downloads = fixture.appending(path: "Downloads", directoryHint: .isDirectory)
        for directory in [nested, outside, downloads] {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let original = authorized.appending(path: "Relatório.txt")
        let duplicateName = nested.appending(path: "Relatório.txt")
        for file in [original, duplicateName, outside.appending(path: "Relatório.txt")] {
            try Data("arquivo fictício".utf8).write(to: file)
        }
        try files.createSymbolicLink(at: authorized.appending(path: "Atalho"), withDestinationURL: outside)

        let suite = "com.stogy.file-search-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let bookmarks = FolderBookmarkStore(directory: fixture.appending(path: "Bookmarks"))
        let picker = FolderPicker(defaults: defaults, bookmarks: bookmarks,
                                  downloadsAccess: try authorizedDownloads(downloads))
        picker.register(authorized, replacing: nil)
        picker.register(nested, replacing: nil)
        precondition(picker.bases.count == 2)
        let revealed = Mutex<[URL]>([])
        let panel = SearchPanel(folderPicker: picker) { url in
            revealed.withLock { $0.append(url) }
        }
        defer { panel.orderOut(nil) }

        panel.show()
        press("f", keyCode: 3, in: panel, modifiers: .command, repeating: true)
        precondition(picker.screen == .downloads)
        press("f", keyCode: 3, in: panel, modifiers: .command)
        precondition(picker.screen == .authorizedFiles)
        guard let editor = panel.firstResponder as? NSTextView else { fatalError("Busca sem foco") }
        editor.insertText("privado", replacementRange: NSRange(location: 0, length: 0))
        editor.insertText("relatorio", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        let deadline = ContinuousClock.now + .seconds(4)
        while panel.fileSearch.loading, .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        precondition(!panel.fileSearch.loading && !panel.fileSearch.incomplete)
        precondition(Set(panel.fileSearch.matches.map { $0.id.path }) == [original.path, duplicateName.path])
        precondition(panel.fileSearch.matches.count == 2)

        panel.fileSearch.highlighted = panel.fileSearch.matches.first { $0.id.path == duplicateName.path }?.id
        try await checkPaths(in: panel, containing: [duplicateName.path])
        panel.fileSearch.highlighted = panel.fileSearch.matches.first { $0.id.path == original.path }?.id
        try await checkPaths(in: panel, containing: [original.path])
        precondition(revealed.withLock { $0.isEmpty })
        press("\r", keyCode: 36, in: panel)
        let revealDeadline = ContinuousClock.now + .seconds(3)
        while revealed.withLock({ $0.isEmpty }), .now < revealDeadline { try await Task.sleep(for: .milliseconds(10)) }
        precondition(revealed.withLock { $0.map(\.path) } == [original.path])

        // Removing the persisted authorization must also invalidate an already displayed result.
        guard let base = picker.bases.first(where: { $0.path == authorized.path }) else {
            fatalError("Pasta-base ausente")
        }
        try bookmarks.remove(base.id)
        press("\r", keyCode: 36, in: panel)
        let revokedDeadline = ContinuousClock.now + .seconds(3)
        while !panel.fileSearch.revealFailed, .now < revokedDeadline { try await Task.sleep(for: .milliseconds(10)) }
        precondition(panel.fileSearch.revealFailed && revealed.withLock { $0.count } == 1)
        editor.insertText("relatorio.txt", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        let retryDeadline = ContinuousClock.now + .seconds(4)
        while panel.fileSearch.loading, .now < retryDeadline { try await Task.sleep(for: .milliseconds(10)) }
        precondition(panel.fileSearch.incomplete && panel.fileSearch.matches.map { $0.id.path } == [duplicateName.path])
        precondition(picker.transferReview == nil)
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(panel.isVisible && picker.screen == .downloads && panel.fileSearch.matches.isEmpty)
        print("Busca autorizada: filtro por nome, subpastas, homônimos, sobreposição e revogação OK.")
    }

    @MainActor
    static func clickFooter(in panel: SearchPanel, fromRight offset: CGFloat) {
        panel.contentView?.layoutSubtreeIfNeeded()
        let buttonCenter = NSPoint(x: panel.frame.width - offset, y: 28)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: buttonCenter, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                pressure: type == .leftMouseDown ? 1 : 0
            )!
            NSApp.postEvent(event, atStart: false)
        }
    }

    @MainActor
    static func newAction(in panel: SearchPanel, keyCode: UInt16? = nil) async throws {
        let picker = panel.folderPicker
        press("\r", keyCode: 36, in: panel, repeating: true)
        press("\u{3}", keyCode: 76, in: panel, repeating: true)
        press("\r", keyCode: 36, in: panel, modifiers: .option)
        press("\r", keyCode: 36, in: panel, modifiers: .shift)
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        precondition(picker.hasResult && !picker.moving)
        let frame = panel.frame
        let bases = picker.bases
        if let keyCode {
            press(keyCode == 76 ? "\u{3}" : "\r", keyCode: keyCode, in: panel)
        } else {
            clickFooter(in: panel, fromRight: 64)
        }
        let deadline = ContinuousClock.now + .seconds(3)
        while picker.hasResult && .now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        precondition(panel.isVisible && panel.isKeyWindow && panel.frame == frame)
        precondition(picker.screen == .downloads && picker.commandText == nil && picker.transferReview == nil)
        precondition(picker.matches.isEmpty && picker.highlighted == nil && picker.chosen == nil)
        precondition(picker.query.isEmpty && picker.moveError == nil && picker.bases == bases)
        precondition(panel.picker.query.isEmpty && panel.picker.chosen == nil)
        precondition((panel.firstResponder as? NSTextView)?.string == "")
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        precondition(!picker.moving && picker.transferReview == nil)
    }

    @MainActor
    static func checkNaturalTrash() async throws {
        let files = FileManager.default
        let root = files.homeDirectoryForCurrentUser.appending(path: "StogyAccessTest-\(UUID())")
        defer { try? files.removeItem(at: root) }
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let mockTrash = root.appendingPathComponent("Lixo simulado", isDirectory: true)
        try files.createDirectory(at: downloads, withIntermediateDirectories: true)
        try files.createDirectory(at: mockTrash, withIntermediateDirectories: true)
        guard let canonicalPath = realpath(downloads.path, nil) else { throw POSIXError(.ENOENT) }
        defer { free(canonicalPath) }
        let canonicalDownloads = URL(fileURLWithPath: String(cString: canonicalPath), isDirectory: true)
        let source = canonicalDownloads.appendingPathComponent("Rascunho.txt")
        let trashed = mockTrash.appendingPathComponent(source.lastPathComponent)
        let contents = Data("arquivo fictício".utf8)
        try contents.write(to: source)
        let suite = "com.stogy.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let access = try authorizedDownloads(canonicalDownloads)
        let bookmarks = FolderBookmarkStore(directory: root)
        let history = OperationHistory(fileURL: root.appending(path: "History.store"), bookmarks: bookmarks,
                                       defaults: defaults, downloadsAccess: access,
                                       sendToTrash: { _, _ in fatalError("Lixo real indisponível no teste") })
        let picker = FolderPicker(defaults: defaults, bookmarks: bookmarks,
                                  downloadsAccess: access, history: history,
                                  sendToTrash: { plan, approved in
            precondition(approved && plan.source.deletingLastPathComponent().path == canonicalDownloads.path)
            return try trashFileRecordingReceipt(plan, approved: approved) { staged in
                let target = mockTrash.appending(path: staged.lastPathComponent)
                try FileManager.default.moveItem(at: staged, to: target)
                return target
            }
        })
        let panel = SearchPanel(folderPicker: picker)
        defer { panel.orderOut(nil) }
        panel.show()
        guard let editor = panel.firstResponder as? NSTextView else { fatalError("Campo sem foco") }
        editor.insertText("Quero mandar Rascunho.txt para o Lixo.", replacementRange: NSRange(location: 0, length: 0))

        func preview() async throws {
            press("\r", keyCode: 36, in: panel, modifiers: .option)
            let deadline = Date().addingTimeInterval(2)
            while Date() < deadline {
                if case .ready = picker.transferReview { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            guard case .ready(let plan, _) = picker.transferReview else { fatalError("Prévia do Lixo indisponível") }
            precondition(plan.action == .trash && plan.paths.source == source && plan.paths.destination == nil)
        }

        try await preview()
        try await checkPaths(in: panel, containing: [source.path, "Lixo do macOS"])
        print("T26: volumes simulados, homônimos, busca, prévias, lote, foco, ⌘I e Esc OK.")
        press("\r", keyCode: 36, in: panel)
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        precondition(files.fileExists(atPath: source.path) && !files.fileExists(atPath: trashed.path))
        press("\u{1b}", keyCode: 53, in: panel)
        precondition(picker.transferReview == nil)

        try await preview()
        clickFooter(in: panel, fromRight: 85)
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            if case .completed = picker.transferReview { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .completed(let result, .trash) = picker.transferReview else {
            fatalError("O botão destrutivo não concluiu o envio simulado")
        }
        precondition(result == trashed && !files.fileExists(atPath: source.path))
        let preserved = try Data(contentsOf: trashed)
        precondition(preserved == contents)
        print("Enter e ⌘Enter bloqueados. Envio ao Lixo simulado confirmado pelo botão destrutivo.")

        let names = ["Prova.PDF", "Lista 2.pdf"]
        for name in names + ["Manter.txt"] {
            try contents.write(to: canonicalDownloads.appending(path: name))
        }
        try await newAction(in: panel)
        try await waitForListing(in: panel)
        precondition(Set(panel.picker.matches.map(\.name)) == Set(names + ["Manter.txt"]))
        for (text, count, natural) in [
            ("envie os últimos 5 arquivos ao Lixo", 3, false),
            ("apague todos os arquivos .txt", 1, false),
            ("Please send all PDFs to Trash.", 2, true)
        ] {
            guard let field = panel.firstResponder as? NSTextView else { fatalError("Campo sem foco") }
            field.insertText(text, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
            press("\r", keyCode: 36, in: panel, modifiers: natural ? .option : [])
            let limit = Date().addingTimeInterval(3)
            while Date() < limit {
                if case .batchReady = picker.transferReview { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            guard case .batchReady(let plans, _, let scope) = picker.transferReview else {
                fatalError("Faltou a prévia do Lixo em lote para \(text): \(String(describing: picker.transferReview))")
            }
            precondition(plans.count == count && plans.allSatisfy { $0.action == .trash && $0.paths.destination == nil })
            precondition(plans[0].action.batchTitle(count) == (count == 1 ? "Enviar 1 arquivo ao Lixo" : "Enviar \(count) arquivos ao Lixo"))
            if count == 3 {
                guard case .recent(let recent) = scope, recent.requested == 5 else { fatalError("Faltou a quantidade pedida") }
            }
            press("\r", keyCode: 36, in: panel)
            press("\r", keyCode: 36, in: panel, modifiers: .command)
            guard case .batchReady = picker.transferReview, !picker.moving else { fatalError("Atalho confirmou o envio") }
            if !natural {
                press("\u{1b}", keyCode: 53, in: panel)
                precondition(picker.transferReview == nil && plans.allSatisfy { files.fileExists(atPath: $0.paths.source.path) })
            } else {
                precondition(Set(plans.map { $0.paths.source.lastPathComponent }) == Set(names))
                clickFooter(in: panel, fromRight: 85)
                let limit = Date().addingTimeInterval(3)
                while !picker.hasResult && Date() < limit { try await Task.sleep(for: .milliseconds(10)) }
                guard case .batchCompleted(let sent, let failures) = picker.transferReview else { fatalError("Sem resultado do lote") }
                precondition(sent.count == 2 && failures.isEmpty)
                precondition(names.allSatisfy { files.fileExists(atPath: mockTrash.appending(path: $0).path) })
                precondition(files.fileExists(atPath: canonicalDownloads.appending(path: "Manter.txt").path))
            }
        }
        print("T28: prévia de 3/5, filtro singular, Esc, Enter e ⌘Enter protegidos, envio de 2 PDFs só pelo botão OK.")

        // The simulated Trash refuses one name so that the result is partial.
        let extra = canonicalDownloads.appending(path: "Extra.txt")
        let kept = canonicalDownloads.appending(path: "Manter.txt")
        let renamed = canonicalDownloads.appending(path: "Revisado.txt")
        try contents.write(to: extra)
        try contents.write(to: mockTrash.appending(path: "Manter.txt"))
        func submitNext(_ command: String) async throws {
            try await newAction(in: panel, keyCode: 36)
            guard let field = panel.firstResponder as? NSTextView else { fatalError("Campo sem foco") }
            field.insertText(command, replacementRange: NSRange(location: 0, length: 0))
            press("\r", keyCode: 36, in: panel)
            let deadline = ContinuousClock.now + .seconds(3)
            while .now < deadline {
                switch picker.transferReview {
                case .ready, .batchReady: return
                default: try await Task.sleep(for: .milliseconds(10))
                }
            }
            fatalError("Sem prévia para \(command)")
        }
        try await submitNext("envie Extra.txt e Manter.txt ao Lixo")
        clickFooter(in: panel, fromRight: 85)
        let limit = ContinuousClock.now + .seconds(3)
        while !picker.hasResult && .now < limit { try await Task.sleep(for: .milliseconds(10)) }
        guard case .batchCompleted(_, let failures) = picker.transferReview else { fatalError("Sem resultado parcial") }
        precondition(failures.count == 1 && failures[kept] != nil)
        try await submitNext("renomeie Manter.txt para Revisado.txt")
        guard case .ready(.rename(let plan), _) = picker.transferReview else { fatalError("Plano incorreto") }
        precondition(plan.source == kept && plan.destination == renamed && !files.fileExists(atPath: renamed.path))
        press("\r", keyCode: 36, in: panel, modifiers: .command)
        try await waitForMove(picker)
        precondition(picker.hasResult && files.fileExists(atPath: renamed.path))
        let records = try history.open().mainContext.fetch(FetchDescriptor<OperationHistoryEntry>())
        precondition(records.count == 5 && records.allSatisfy(\.canUndo))
        for record in records {
            let preview = try await history.prepareUndo(for: record)
            switch preview.operation {
            case .trash(let undo): precondition(undo.destination.path == record.sourcePath)
            case .rename(let undo): precondition(undo.source == renamed && undo.destination == kept)
            default: fatalError("Histórico associado à operação errada")
            }
        }
        clickFooter(in: panel, fromRight: 160)
        let closeDeadline = ContinuousClock.now + .seconds(3)
        while panel.isVisible && .now < closeDeadline { try await Task.sleep(for: .milliseconds(10)) }
        precondition(!panel.isVisible)
        print("T22: Nova ação após sucesso e falha parcial, foco, nova prévia, histórico, desfazer e Concluir OK.")
    }

    @MainActor
    static func checkMoveSelection() async throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let targetFolder = root.appendingPathComponent("Destination")
        try files.createDirectory(at: targetFolder, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("download.txt")
        let target = targetFolder.appendingPathComponent(source.lastPathComponent)
        let original = Data("download".utf8)
        let existing = Data("destination".utf8)
        try original.write(to: source)
        try existing.write(to: target)

        let suite = "com.stogy.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let id = UUID()
        let base = FolderBase(id: id, path: root.path, bookmark: Data(), writable: true)
        try FolderBase.save([base], in: defaults)
        let bookmarks = FolderBookmarkStore(directory: root.appendingPathComponent("Bookmarks"))
        let picker = FolderPicker(defaults: defaults, bookmarks: bookmarks)
        let chosen = DestinationFolder(url: targetFolder, baseID: id)
        picker.chosen = chosen
        let download = Download(url: source, addedAt: nil, modifiedAt: nil)
        let operation: @Sendable (Download, DestinationFolder, FolderBase) throws -> URL = {
            try DownloadMove.move($0.url, into: $1.url, within: URL(fileURLWithPath: $2.path))
        }

        picker.moveSelected(download, using: operation) { _ in fatalError("Collision moved a file") }
        try await waitForMove(picker)
        let preservedSource = try Data(contentsOf: source)
        let preservedTarget = try Data(contentsOf: target)
        precondition(picker.chosen?.id == chosen.id && picker.moveError != nil)
        precondition(preservedSource == original && preservedTarget == existing)

        try files.removeItem(at: target)
        var confirmed: URL?
        picker.moveSelected(download, using: operation) { confirmed = $0 }
        picker.moveSelected(download, using: { _, _, _ in fatalError("Second move entered") }) { _ in
            fatalError("Second move completed")
        }
        try await waitForMove(picker)
        precondition(confirmed?.path == target.path && picker.moveError == nil)
        print("Collision preserved selection and both files, and repeated Enter was gated")
    }

    @MainActor
    static func checkConflictPanel() async throws {
        let files = FileManager.default
        let root = files.homeDirectoryForCurrentUser.appending(path: "StogyAccessTest-\(UUID())")
        let folder = root.appendingPathComponent("Destination")
        defer { try? files.removeItem(at: root) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let download = root.appendingPathComponent("report.txt")
        let destination = folder.appendingPathComponent("report.txt")
        try Data("download".utf8).write(to: download)
        try Data("existing".utf8).write(to: destination)
        let panel = SearchPanel(folderPicker: FolderPicker(downloadsAccess: try authorizedDownloads(root)))
        panel.show()
        let deadline = Date().addingTimeInterval(2)
        while panel.picker.matches.isEmpty && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        guard let editor = panel.firstResponder as? NSTextView else { fatalError("Search field not focused") }
        precondition(panel.control(NSTextField(), textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        precondition(panel.picker.chosen?.name == download.lastPathComponent)
        panel.folderPicker.chosen = DestinationFolder(url: folder, baseID: UUID())
        panel.showConflict(try DownloadConflict.read(source: download, target: destination))

        let conflict = try await waitForSheet(in: panel)
        precondition(conflict.defaultButtonCell?.title == "Escolher outra pasta")
        panel.endSheet(conflict, returnCode: .alertSecondButtonReturn)
        let confirmation = try await waitForSheet(in: panel, replacing: conflict)
        precondition(confirmation.defaultButtonCell?.title == "Cancelar")
        panel.endSheet(confirmation, returnCode: .alertFirstButtonReturn)
        let refreshed = try await waitForSheet(in: panel, replacing: confirmation)
        precondition(files.fileExists(atPath: download.path) && files.fileExists(atPath: destination.path))
        precondition(panel.picker.chosen?.name == download.lastPathComponent && panel.folderPicker.chosen?.url == folder)
        panel.endSheet(refreshed, returnCode: .alertThirdButtonReturn)
        let replacement = try await waitForSheet(in: panel, replacing: refreshed)
        precondition(replacement.defaultButtonCell?.title == "Cancelar")
        panel.endSheet(replacement, returnCode: .alertFirstButtonReturn)
        let afterCancel = try await waitForSheet(in: panel, replacing: replacement)
        precondition(files.fileExists(atPath: download.path) && files.fileExists(atPath: destination.path))
        panel.endSheet(afterCancel, returnCode: .alertFirstButtonReturn)
        let completionDeadline = Date().addingTimeInterval(2)
        while panel.folderPicker.chosen != nil && Date() < completionDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(panel.folderPicker.chosen == nil && panel.folderPicker.screen == .destinations)
        precondition(panel.picker.chosen?.name == download.lastPathComponent)
        panel.orderOut(nil)
        print("Conflict default, cancel, and alternate destination preserved the download")
    }

    @MainActor
    static func checkDismissedRecovery() async throws {
        let files = FileManager.default
        let root = files.homeDirectoryForCurrentUser.appending(path: "StogyAccessTest-\(UUID())")
        defer { try? files.removeItem(at: root) }
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let backupURL = root.appendingPathComponent("backup.txt")
        let recoveredURL = root.appendingPathComponent("recovered.txt")
        let contents = Data("previous version".utf8)
        try contents.write(to: backupURL)
        let base = FolderBase(id: UUID(), path: root.path, bookmark: Data(), writable: true)
        let folder = DestinationFolder(url: root, baseID: base.id)
        let backup = DownloadConflict.Backup(item: try DownloadConflict.Item(backupURL))
        let panel = SearchPanel(folderPicker: FolderPicker(downloadsAccess: try authorizedDownloads(root)))
        panel.show()
        panel.beginPendingReplacement(.init(backup: backup, folder: folder, base: base, target: root.appendingPathComponent("target.txt")))
        let pending = try await waitForSheet(in: panel)
        panel.endSheet(pending, returnCode: .alertFirstButtonReturn)
        try await Task.sleep(for: .milliseconds(100))
        try files.moveItem(at: backupURL, to: recoveredURL)
        panel.show()
        let reopened = try await waitForSheet(in: panel, replacing: pending)
        panel.endSheet(reopened, returnCode: .alertThirdButtonReturn)
        try await Task.sleep(for: .milliseconds(100))
        panel.orderOut(nil)
        panel.show()
        let recovered = try Data(contentsOf: recoveredURL)
        precondition(panel.attachedSheet == nil && panel.folderPicker.screen == .downloads && recovered == contents)
        panel.orderOut(nil)
        print("Manual recovery and dismissal restored normal panel use")
    }

    @MainActor
    static func waitForSheet(in panel: SearchPanel, replacing previous: NSWindow? = nil) async throws -> NSWindow {
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            if let sheet = panel.attachedSheet, sheet !== previous { return sheet }
            try await Task.sleep(for: .milliseconds(10))
        }
        fatalError("Expected a sheet")
    }

    @MainActor
    static func waitForMove(_ picker: FolderPicker) async throws {
        let deadline = Date().addingTimeInterval(2)
        while picker.moving && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(!picker.moving)
    }

    @MainActor
    static func press(_ characters: String, keyCode: UInt16, in panel: NSWindow,
                      modifiers: NSEvent.ModifierFlags = [], repeating: Bool = false) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: panel.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: repeating, keyCode: keyCode
        )!
        panel.sendEvent(event)
    }
}
