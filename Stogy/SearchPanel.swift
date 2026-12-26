import AppKit
import Carbon.HIToolbox
import StogyCore
import SwiftUI

final class SearchPanel: NSPanel, NSTextFieldDelegate {
    static let shared = SearchPanel(folderPicker: FolderPicker(history: .shared))
    let picker = DownloadPicker()
    let suggestions = CommandSuggestions()
    let fileSearch = AuthorizedFileSearch()
    let folderPicker: FolderPicker

    private let searchField = NSTextField(string: "")
    private var forwardingComposedInput = false
    private var cursorBeforeDetails: NSRange?

    private var hasMarkedText: Bool {
        (searchField.currentEditor() as? NSTextView)?.hasMarkedText() == true
    }
    private let revealFile: @Sendable (URL) -> Void
    private var screenBeforeSettings: FolderPicker.Screen = .downloads
    private var openedSettingsDirectly = false
    private var folderDialog: NSOpenPanel?
    private var conflictAlert: NSAlert?
    struct PendingReplacement {
        let backup: DownloadConflict.Backup
        let folder: DestinationFolder
        let base: FolderBase
        let target: URL
    }
    private var pendingReplacement: PendingReplacement?
    private var confirmation: NSPanel?
    private var confirmationTask: Task<Void, Never>?

    // A borderless panel must opt in to receiving keyboard input.
    override var canBecomeKey: Bool { true }

    init(
        folderPicker: FolderPicker = FolderPicker(),
        revealFile: @escaping @Sendable (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
    ) {
        self.folderPicker = folderPicker
        self.revealFile = revealFile
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 416),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        title = "Stogy"
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        searchField.font = .systemFont(ofSize: 19)
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.delegate = self
        let hostingView = NSHostingView(rootView: SearchContent(
            field: searchField, picker: picker, folderPicker: folderPicker, fileSearch: fileSearch,
            suggestions: suggestions, complete: { [weak self] in self?.complete($0) },
            openFileSearch: { [weak self] in self?.showAuthorizedFileSearch() },
            configure: { [weak self] in self?.showFolderSettings() },
            selectFolder: { [weak self] in self?.chooseFolder(replacing: $0) },
            authorizeDownloads: { [weak self] in self?.chooseDownloads() },
            authorizeMissingFolder: { [weak self] in self?.chooseMissingFolder() },
            showPaths: { [weak self] in self?.showPaths() },
            restoreEditor: { [weak self] in self?.restoreEditor() },
            goBack: { [weak self] in self?.goBack() },
            newAction: { [weak self] in self?.startNewAction() },
            advance: { [weak self] in self?.advanceSelection() },
            interpret: { [weak self] in self?.interpretSelection() },
            confirmTransfer: { [weak self] in self?.folderPicker.confirmReview() },
            confirmTrash: { [weak self] in self?.folderPicker.confirmReview(destructive: true) },
            useExample: { [weak self] in self?.useExample($0) }
        ))
        // The panel sets the viewport. Lists and previews scroll within it.
        hostingView.sizingOptions = []
        contentView = hostingView
        initialFirstResponder = searchField
        NotificationCenter.default.addObserver(self, selector: #selector(cursorChanged),
                                               name: NSTextView.didChangeSelectionNotification, object: nil)
    }

    private func startNewAction() {
        guard !folderPicker.moving, !isVisible || folderPicker.hasResult else { return }
        picker.reload(using: folderPicker.downloadsAccess)
        setScreen(.downloads)
    }

    func show() {
        guard folderDialog == nil, conflictAlert == nil, folderPicker.pathDetails == nil else { return }
        if !isVisible, !folderPicker.moving {
            startNewAction()
            center()
        }
        contentView?.layoutSubtreeIfNeeded()
        makeKeyAndOrderFront(nil)
        if let pendingReplacement, !folderPicker.moving {
            showPendingReplacement(pendingReplacement)
        } else if folderPicker.screen != .settings, folderPicker.transferReview == nil {
            makeFirstResponder(searchField)
        }
    }

    func showFolderSettings() {
        guard conflictAlert == nil, pendingReplacement == nil, !folderPicker.moving, folderDialog == nil, folderPicker.pathDetails == nil
        else { return }
        guard !isVisible || folderPicker.screen != .settings else { return }

        openedSettingsDirectly = !isVisible
        screenBeforeSettings = openedSettingsDirectly || folderPicker.commandText != nil
            ? .downloads : folderPicker.screen
        setScreen(.settings)
        if openedSettingsDirectly {
            center()
            contentView?.layoutSubtreeIfNeeded()
            makeKeyAndOrderFront(nil)
        }
        folderPicker.reload()
    }

    private func showAuthorizedFileSearch() {
        guard folderPicker.screen == .downloads, folderPicker.transferReview == nil, !folderPicker.moving else { return }
        fileSearch.search(for: picker.query, in: folderPicker.bases)
        setScreen(.authorizedFiles)
    }

    private func showPaths() {
        guard !folderPicker.moving, folderPicker.pathDetails == nil, attachedSheet == nil, !hasMarkedText else { return }
        let text: String?
        switch folderPicker.transferReview {
        case .ready(let plan, _):
            text = PathDetails.transfer(source: plan.paths.source, destination: plan.paths.destination)
        case .batchReady(let plans, _, _), .batchCompleted(let plans, _):
            text = plans.map { PathDetails.transfer(source: $0.paths.source, destination: $0.paths.destination) }
                .joined(separator: "\n\n")
        case .completed(let url, _):
            text = url?.path
        case .choosingSource(_, let files, _):
            text = folderPicker.highlighted ?? files.map(\.url.path).joined(separator: "\n\n")
        case .choosingOrigin, .choosingDestination:
            text = folderPicker.highlighted ?? folderPicker.matches.map(\.path).joined(separator: "\n\n")
        case nil:
            switch folderPicker.screen {
            case .downloads:
                text = FileCommand.action(in: picker.query) == nil ? picker.highlighted?.path : suggestions.selected?.path
            case .authorizedFiles:
                text = fileSearch.highlighted?.path
            case .destinations:
                text = [picker.chosen?.url.path, folderPicker.highlighted].compactMap { $0 }.joined(separator: "\n\n")
            case .settings:
                var paths = folderPicker.bases.map(\.path)
                if folderPicker.downloadsStatus == .available { paths.insert(folderPicker.downloadsAccess.directory.path, at: 0) }
                text = paths.joined(separator: "\n\n")
            }
        default: return
        }
        guard let text, !text.isEmpty else { return }
        cursorBeforeDetails = (searchField.currentEditor() as? NSTextView)?.selectedRange()
        folderPicker.pathDetails = PathDetails(text: text)
    }

    private func restoreEditor() {
        defer { cursorBeforeDetails = nil }
        guard folderPicker.transferReview == nil, folderPicker.screen != .settings else { return }
        makeFirstResponder(searchField)
        if let range = cursorBeforeDetails, let editor = searchField.currentEditor() as? NSTextView,
           NSMaxRange(range) <= editor.string.utf16.count {
            editor.setSelectedRange(range)
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            guard !folderPicker.moving, folderPicker.pathDetails == nil else { return }
            if hasMarkedText {
                // Let the system finish the input before routing launcher shortcuts.
                forwardingComposedInput = true
                defer { forwardingComposedInput = false }
                super.sendEvent(event)
                return
            }
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == UInt16(kVK_Tab), modifiers.isEmpty,
               let url = suggestions.selected, firstResponder === searchField.currentEditor() {
                if !event.isARepeat { complete(url) }
                return
            }
            if event.keyCode == UInt16(kVK_Escape), modifiers.isEmpty, folderDialog == nil, conflictAlert == nil {
                if !event.isARepeat { goBack() }
                return
            }
            if modifiers == .command {
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "i":
                    if !event.isARepeat { showPaths() }
                    return
                case "," where folderPicker.screen == .downloads:
                    if !event.isARepeat { showFolderSettings() }
                    return
                case "o" where folderPicker.screen == .settings:
                    if !event.isARepeat { chooseFolder(replacing: nil) }
                    return
                case "o" where folderPicker.missingFolderName != nil:
                    if !event.isARepeat { chooseMissingFolder() }
                    return
                case "f" where folderPicker.screen == .downloads:
                    if !event.isARepeat { showAuthorizedFileSearch() }
                    return
                default: break
                }
            }
            let isReturn = [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(event.keyCode))
            if isReturn {
                guard !event.isARepeat else { return }
                if modifiers == .command {
                    folderPicker.confirmReview()
                    return
                }
                if modifiers == .option {
                    interpretSelection()
                    return
                }
                if folderPicker.transferReview != nil {
                    guard modifiers.isEmpty else { return }
                    if folderPicker.hasResult { startNewAction() }
                    else if folderPicker.isChoosingCandidate { advanceSelection() }
                    // Consume the event even when the transition gives focus back to the editor.
                    return
                }
            }
            if folderPicker.isChoosingCandidate, modifiers.isEmpty {
                switch Int(event.keyCode) {
                case kVK_UpArrow: folderPicker.moveSelection(by: -1); return
                case kVK_DownArrow: folderPicker.moveSelection(by: 1); return
                default: break
                }
            }
        }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        if folderDialog == nil && conflictAlert == nil && folderPicker.pathDetails == nil && !folderPicker.moving && folderPicker.moveError == nil {
            suggestions.reset()
            folderPicker.cancelReview()
            folderPicker.cancelScan()
            fileSearch.cancel()
            orderOut(nil)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        guard !folderPicker.moving else { return }
        switch folderPicker.screen {
        case .downloads:
            picker.search(for: searchField.stringValue)
            updateSuggestions()
        case .authorizedFiles: fileSearch.search(for: searchField.stringValue, in: folderPicker.bases)
        case .destinations: folderPicker.search(for: searchField.stringValue)
        case .settings: break
        }
    }

    @objc private func cursorChanged(_ notification: Notification) {
        guard cursorBeforeDetails == nil, let editor = notification.object as? NSTextView,
              editor === searchField.currentEditor(),
              editor.string == picker.query else { return }
        updateSuggestions()
    }

    private func updateSuggestions() {
        guard folderPicker.screen == .downloads, folderPicker.transferReview == nil,
              folderPicker.pathDetails == nil, let editor = searchField.currentEditor() as? NSTextView,
              !editor.hasMarkedText(), editor.selectedRange().length == 0 else {
            suggestions.dismiss()
            return
        }
        suggestions.search(editor.string, cursor: editor.selectedRange().location, picker: picker, folders: folderPicker)
    }

    private func complete(_ url: URL) {
        guard let editor = searchField.currentEditor() as? NSTextView, !editor.hasMarkedText(),
              suggestions.items.contains(url), let request = suggestions.request,
              editor.string == picker.query, editor.selectedRange().length == 0,
              FileCommand.Completion(editor.string, cursor: editor.selectedRange().location) == request,
              let name = request.replacement(for: url.lastPathComponent) else { return }
        editor.insertText(name, replacementRange: request.range)
        suggestions.dismiss()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard !folderPicker.moving else { return true }
        guard !forwardingComposedInput, !textView.hasMarkedText() else { return false }
        switch command {
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(by: 1)
        case #selector(NSResponder.insertNewline(_:)):
            advanceSelection()
        default:
            return false
        }
        return true
    }

    private func useExample(_ action: FileCommand.Action) {
        guard folderPicker.screen == .downloads, folderPicker.transferReview == nil else { return }
        let example = action.example
        searchField.stringValue = example
        picker.search(for: example)
        makeFirstResponder(searchField)

        guard let editor = searchField.currentEditor() as? NSTextView else { return }
        editor.string = example
        guard let openingQuote = example.firstIndex(of: "\"") else { return }
        let start = example.index(after: openingQuote)
        if let closingQuote = example[start...].firstIndex(of: "\"") {
            editor.setSelectedRange(NSRange(start..<closingQuote, in: example))
        }
    }

    private func interpretSelection() {
        guard folderPicker.screen == .downloads, folderPicker.transferReview == nil, !folderPicker.moving,
              !hasMarkedText else { return }
        let text = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        picker.search(for: text)
        setScreen(.destinations)
        makeFirstResponder(nil)
        folderPicker.interpretCommand(text)
    }

    private func advanceSelection() {
        guard !folderPicker.moving else { return }
        if folderPicker.isChoosingCandidate {
            folderPicker.reviewCandidate()
            return
        }
        guard folderPicker.transferReview == nil else { return }
        switch folderPicker.screen {
        case .downloads:
            guard !hasMarkedText else { return }
            let text = searchField.stringValue
            if picker.needsAuthorization, FileCommand.action(in: text) == nil {
                chooseDownloads()
                return
            }
            if FileCommand.action(in: text) != nil {
                picker.search(for: text)
                setScreen(.destinations)
                makeFirstResponder(nil)
                folderPicker.resolveCommand(text)
                return
            }
            picker.confirmSelection()
            guard picker.chosen != nil else { return }
            folderPicker.search(for: "")
            setScreen(.destinations)
            folderPicker.reload()
        case .authorizedFiles:
            guard !hasMarkedText else { return }
            fileSearch.reveal(in: folderPicker.bases, using: revealFile)
        case .destinations:
            guard !folderPicker.loading, let download = picker.chosen else { return }
            folderPicker.confirmSelection()
            guard folderPicker.chosen != nil else { return }
            makeFirstResponder(nil)
            folderPicker.reviewMove(download)
        case .settings:
            break
        }
    }

    private func moveSelection(by step: Int) {
        switch folderPicker.screen {
        case .downloads:
            if suggestions.selected != nil { suggestions.move(by: step) }
            else { picker.moveSelection(by: step) }
        case .authorizedFiles: fileSearch.moveSelection(by: step)
        case .destinations:
            if folderPicker.chosen == nil { folderPicker.moveSelection(by: step) }
        case .settings: break
        }
    }

    private func goBack() {
        guard !folderPicker.moving else { return }
        folderPicker.moveError = nil
        if folderPicker.hasResult {
            folderPicker.cancelReview()
            orderOut(nil)
            return
        }
        switch folderPicker.screen {
        case .downloads:
            if suggestions.selected != nil { suggestions.dismiss() }
            else { orderOut(nil) }
        case .authorizedFiles:
            setScreen(.downloads)
        case .destinations:
            if folderPicker.commandText != nil {
                if case .failed = folderPicker.transferReview {
                    picker.reload(using: folderPicker.downloadsAccess, preservingQuery: true)
                }
                setScreen(.downloads)
            } else if folderPicker.chosen != nil {
                folderPicker.cancelReview()
                folderPicker.chosen = nil
                makeFirstResponder(searchField)
            } else {
                picker.chosen = nil
                setScreen(.downloads)
            }
        case .settings:
            if screenBeforeSettings == .destinations, let status = folderPicker.downloadsStatus, status != .available {
                screenBeforeSettings = .downloads
            }
            if screenBeforeSettings != .destinations {
                picker.reload(using: folderPicker.downloadsAccess, preservingQuery: !openedSettingsDirectly)
            }
            openedSettingsDirectly = false
            setScreen(screenBeforeSettings)
            if screenBeforeSettings == .destinations { folderPicker.reload() }
            if screenBeforeSettings == .authorizedFiles {
                fileSearch.search(for: fileSearch.query, in: folderPicker.bases)
            }
        }
    }

    func showConflict(_ conflict: DownloadConflict, notice: String? = nil) {
        let alert = NSAlert()
        alert.messageText = "Já existe um item com esse nome no destino"
        let details = [
            notice,
            "Download\n\(describe(conflict.source))",
            "Destino\n\(describe(conflict.target))"
        ].compactMap { $0 }
        alert.informativeText = details.joined(separator: "\n\n")
        alert.addButton(withTitle: "Escolher outra pasta")
        if conflict.canTrash {
            alert.addButton(withTitle: "Excluir download").hasDestructiveAction = true
            alert.addButton(withTitle: "Substituir no destino").hasDestructiveAction = true
        }
        present(alert) { panel, response in
            if response == .alertSecondButtonReturn && conflict.canTrash {
                panel.confirmTrash(conflict)
            } else if response == .alertThirdButtonReturn && conflict.canTrash {
                panel.confirmReplacement(conflict)
            } else {
                panel.folderPicker.chooseAnotherDestination()
                panel.show()
            }
        }
    }

    private func describe(_ item: DownloadConflict.Item) -> String {
        let size = ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file)
        let date = item.modified.formatted(date: .abbreviated, time: .standard)
        return "\(item.url.path)\n\(size) · \(date)"
    }

    private func confirmTrash(_ conflict: DownloadConflict) {
        let alert = NSAlert()
        alert.messageText = "Enviar o download ao Lixo?"
        alert.informativeText = conflict.source.url.path
        alert.addButton(withTitle: "Cancelar").keyEquivalent = "\r"
        let trash = alert.addButton(withTitle: "Enviar ao Lixo")
        trash.keyEquivalent = ""
        trash.hasDestructiveAction = true
        present(alert) { panel, response in
            guard response == .alertSecondButtonReturn else {
                panel.showConflict(conflict)
                return
            }
            panel.folderPicker.trashDownload(conflict) { [weak panel] result in
                guard let panel else { return }
                switch result {
                case .success(.trashed):
                    panel.picker.chosen = nil
                    panel.showConfirmation(for: conflict.source.url, title: "Download enviado ao Lixo")
                case .success(.changed(let latest)):
                    panel.showConflict(latest, notice: "Os arquivos mudaram. Confira os detalhes antes de decidir.")
                case .failure(let error as DownloadMove.Failure) where error == .conflictUnavailable:
                    panel.folderPicker.moveError = error.localizedDescription
                    panel.show()
                case .failure(let error):
                    panel.showConflict(conflict, notice: error.localizedDescription)
                }
            }
        }
    }

    private func confirmReplacement(_ conflict: DownloadConflict) {
        let alert = NSAlert()
        alert.messageText = "Substituir o arquivo no destino?"
        alert.informativeText = "Download\n\(conflict.source.url.path)\n\nDestino\n\(conflict.target.url.path)"
        alert.addButton(withTitle: "Cancelar").keyEquivalent = "\r"
        let replace = alert.addButton(withTitle: "Substituir")
        replace.keyEquivalent = ""
        replace.hasDestructiveAction = true
        present(alert) { panel, response in
            guard response == .alertSecondButtonReturn else {
                panel.showConflict(conflict)
                return
            }
            guard let folder = panel.folderPicker.chosen,
                  let base = panel.folderPicker.bases.first(where: { $0.id == folder.baseID }) else {
                panel.showConflict(conflict, notice: DownloadMove.Failure.destinationUnavailable.localizedDescription)
                return
            }
            panel.folderPicker.runFileOperation({
                try DownloadMove.replace(conflict, in: folder, base: base)
            }) { [weak panel] result in
                guard let panel else { return }
                switch result {
                case .success(.replaced(let target)):
                    panel.showConfirmation(for: target, title: "Arquivo substituído")
                case .success(.changed(let latest)):
                    panel.showConflict(latest, notice: "Os arquivos mudaram. Confira os detalhes antes de decidir.")
                case .success(.pending(let backup)):
                    let pending = PendingReplacement(backup: backup, folder: folder, base: base, target: conflict.target.url)
                    panel.beginPendingReplacement(pending)
                case .failure(let error):
                    panel.showConflict(conflict, notice: error.localizedDescription)
                }
            }
        }
    }

    func beginPendingReplacement(_ pending: PendingReplacement) {
        pendingReplacement = pending
        showPendingReplacement(pending)
    }

    private func showPendingReplacement(_ pending: PendingReplacement, error: Error? = nil) {
        let alert = NSAlert()
        alert.messageText = "A versão anterior ainda está disponível"
        alert.informativeText = [
            "A substituição foi feita. A versão anterior está em:",
            pending.backup.url.path,
            "Dispensar o aviso mantém a versão anterior disponível nesse caminho.",
            error?.localizedDescription
        ].compactMap { $0 }.joined(separator: "\n")
        alert.addButton(withTitle: "Fechar").keyEquivalent = "\r"
        alert.addButton(withTitle: "Tentar enviar ao Lixo").keyEquivalent = ""
        alert.addButton(withTitle: "Dispensar aviso").keyEquivalent = ""
        present(alert) { panel, response in
            if response == .alertThirdButtonReturn {
                panel.pendingReplacement = nil
                panel.orderOut(nil)
                panel.show()
                return
            }
            guard response == .alertSecondButtonReturn else {
                panel.orderOut(nil)
                return
            }
            panel.folderPicker.runFileOperation({
                try DownloadMove.finishReplacement(pending.backup, in: pending.folder, base: pending.base)
            }) { [weak panel] result in
                guard let panel else { return }
                switch result {
                case .success:
                    panel.pendingReplacement = nil
                    panel.showConfirmation(for: pending.target, title: "Arquivo substituído")
                case .failure(let error):
                    panel.showPendingReplacement(pending, error: error)
                }
            }
        }
    }

    private func present(_ alert: NSAlert, answer: @escaping (SearchPanel, NSApplication.ModalResponse) -> Void) {
        conflictAlert = alert
        alert.beginSheetModal(for: self) { [weak self] response in
            Task { @MainActor in
                guard let self else { return }
                self.conflictAlert = nil
                answer(self, response)
            }
        }
    }

    private func showConfirmation(for target: URL, title: String = "Arquivo movido") {
        orderOut(nil)
        confirmationTask?.cancel()
        confirmation?.orderOut(nil)

        let toast = NSPanel(contentRect: NSRect(x: frame.minX, y: frame.midY, width: frame.width, height: 94),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        toast.level = .floating
        toast.collectionBehavior = collectionBehavior
        toast.backgroundColor = .clear
        toast.isOpaque = false
        toast.hasShadow = true
        toast.ignoresMouseEvents = true
        toast.contentView = NSHostingView(rootView:
            VStack(alignment: .leading, spacing: 5) {
                Label(title, systemImage: "checkmark.circle").font(.headline)
                Text(target.path).font(.caption).lineLimit(2).truncationMode(.middle)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        )
        confirmation = toast
        toast.orderFrontRegardless()
        NSAccessibility.post(element: toast, notification: .announcementRequested, userInfo: [
            .announcement: "\(title): \(target.path)",
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
        confirmationTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            self?.confirmation?.orderOut(nil)
            self?.confirmation = nil
        }
    }

    private func setScreen(_ screen: FolderPicker.Screen) {
        suggestions.reset()
        folderPicker.cancelReview()
        makeFirstResponder(nil)
        folderPicker.screen = screen
        if screen != .authorizedFiles { fileSearch.cancel() }
        let (prompt, query): (String, String)
        switch screen {
        case .downloads:
            folderPicker.clearDestinations()
            (prompt, query) = ("Comando ou busca em Downloads", picker.query)
        case .authorizedFiles:
            folderPicker.cancelScan()
            (prompt, query) = ("Buscar arquivo por nome nas pastas autorizadas", fileSearch.query)
        case .destinations:
            (prompt, query) = ("Buscar pasta de destino", folderPicker.query)
        case .settings:
            return
        }
        searchField.placeholderString = prompt
        searchField.setAccessibilityLabel(prompt)
        searchField.stringValue = query
        if isVisible { makeFirstResponder(searchField) }
    }

    private func chooseDownloads() {
        let access = folderPicker.downloadsAccess
        chooseDirectories(title: "Autorizar Downloads", initial: access.directory) { [weak self] urls in
            guard let self, let url = urls.first else { return }
            if folderPicker.screen == .settings {
                folderPicker.authorizeDownloads(url)
            } else {
                picker.authorize(url, using: access)
            }
        }
    }

    private func chooseFolder(replacing id: UUID?) {
        let title = id == nil ? "Autorizar pastas e subpastas" : "Autorizar novamente a mesma pasta"
        chooseDirectories(title: title, multiple: id == nil) { [weak self] urls in
            self?.folderPicker.register(urls, replacing: id)
        }
    }

    private func chooseMissingFolder() {
        guard let name = folderPicker.missingFolderName else { return }
        chooseDirectories(title: "Autorizar “\(name)” e suas subpastas") { [weak self] urls in
            guard let self, let url = urls.first else { return }
            acceptMissingFolder(url)
        }
    }

    func acceptMissingFolder(_ url: URL) {
        guard folderPicker.missingFolderName != nil else { return }
        folderPicker.authorizeMissingFolder(url)
        guard folderPicker.transferReview == nil else { return }
        // Adding access invalidates the lookup. Return to editing for a fresh review.
        setScreen(.downloads)
        if folderPicker.settingsError != nil { showFolderSettings() }
    }

    private func chooseDirectories(
        title: String, initial: URL? = nil, multiple: Bool = false, onSelect: @escaping ([URL]) -> Void
    ) {
        guard folderDialog == nil, conflictAlert == nil else { return }
        let dialog = NSOpenPanel()
        dialog.title = title
        dialog.directoryURL = initial
        dialog.prompt = "Autorizar"
        dialog.canChooseFiles = false
        dialog.canChooseDirectories = true
        dialog.canCreateDirectories = false
        dialog.allowsMultipleSelection = multiple

        folderDialog = dialog
        dialog.beginSheetModal(for: self) { [weak self] response in
            self?.folderDialog = nil
            if response == .OK {
                let urls = dialog.urls
                defer { for url in urls { url.stopAccessingSecurityScopedResource() } }
                onSelect(urls)
            }
            if let self, self.folderPicker.screen == .downloads { self.makeFirstResponder(self.searchField) }
        }
    }
}

private struct SearchContent: View {
    let field: NSTextField
    @ObservedObject var picker: DownloadPicker
    @ObservedObject var folderPicker: FolderPicker
    @ObservedObject var fileSearch: AuthorizedFileSearch
    @ObservedObject var suggestions: CommandSuggestions
    let complete: (URL) -> Void
    let openFileSearch: () -> Void
    let configure: () -> Void
    let selectFolder: (UUID?) -> Void
    let authorizeDownloads: () -> Void
    let authorizeMissingFolder: () -> Void
    let showPaths: () -> Void
    let restoreEditor: () -> Void
    let goBack: () -> Void
    let newAction: () -> Void
    let advance: () -> Void
    let interpret: () -> Void
    let confirmTransfer: () -> Void
    let confirmTrash: () -> Void
    let useExample: (FileCommand.Action) -> Void

    private var settingsOpen: Bool { folderPicker.screen == .settings }
    private var reviewing: Bool { folderPicker.transferReview != nil }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 18)
                .padding(.vertical, settingsOpen ? 0 : 12)
                .frame(height: settingsOpen ? 0 : nil)
                .clipped()
                .opacity(settingsOpen ? 0 : 1)
                .accessibilityHidden(settingsOpen)

            if settingsOpen {
                FolderSettings(picker: folderPicker, selectFolder: selectFolder, authorizeDownloads: authorizeDownloads, done: goBack, showPaths: showPaths)
            } else {
                Divider().opacity(0.6)
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
                if !folderPicker.moving {
                    Divider().opacity(0.6)
                    footer
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(LauncherChrome())
        .sheet(item: $folderPicker.pathDetails, onDismiss: restoreEditor) { details in
            PathDetailsView(details: details)
        }
        .onChange(of: folderPicker.bases) { _, bases in
            if folderPicker.screen == .authorizedFiles {
                fileSearch.search(for: fileSearch.query, in: bases)
            }
        }
    }

    private var canInspectPaths: Bool {
        switch folderPicker.transferReview {
        case .ready, .batchReady, .batchCompleted, .completed(.some, _): true
        case nil: folderPicker.screen == .authorizedFiles ? fileSearch.highlighted != nil : picker.chosen != nil
        default: folderPicker.isChoosingCandidate
        }
    }

    private var header: some View {
        let title = folderPicker.commandText ?? "Movimentação de arquivo"
        return HStack(spacing: 11) {
            LauncherGlyph(symbol: "folder", tone: .brand, size: 36)
            Divider().frame(height: 22).opacity(0.6)
            ZStack(alignment: .leading) {
                VStack(alignment: .leading, spacing: 1) {
                    SearchTextField(field: field)
                        .frame(height: 26)
                    if folderPicker.screen == .downloads {
                        Text("Dite com a tecla Microfone ou o atalho de Ditado do macOS")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("Ative o Ditado em Ajustes do Sistema → Teclado.")
                    }
                }
                .opacity(reviewing ? 0 : 1)
                .accessibilityHidden(reviewing)
                .allowsHitTesting(!settingsOpen && !reviewing && !folderPicker.moving)
                if reviewing {
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .accessibilityAddTraits(.isHeader)
                        .help(title)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if folderPicker.screen == .downloads && !reviewing {
                LauncherShortcutButton(title: "Pastas autorizadas", key: .find, action: openFileSearch)
                    .help("Buscar por nome nas pastas autorizadas (⌘F)")
            } else if canInspectPaths {
                LauncherShortcutButton(title: "Ver caminhos", key: .paths, action: showPaths)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 56)
        .modifier(LauncherSurface())
    }

    private func clarification(_ question: String) -> some View {
        HStack(spacing: 10) {
            LauncherGlyph(symbol: "questionmark", tone: .accent, size: 38)
            Text(question)
                .font(.system(size: 18, weight: .semibold))
                .lineLimit(2)
                .truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
    }

    @ViewBuilder private var content: some View {
        switch folderPicker.transferReview {
        case .interpreting:
            LauncherStatus(title: "Interpretando pedido…", symbol: "sparkles", busy: true)
        case .interpretationFailed(let message):
            LauncherStatus(title: "Não foi possível interpretar", detail: message,
                           symbol: "exclamationmark.circle", tone: .warning)
        case .resolvingCommand(let action):
            let title = action == .trash ? "Revisando arquivos para o Lixo…" : "Localizando arquivos…"
            LauncherStatus(title: title, symbol: "magnifyingglass", busy: true)
        case .choosingSource(let command, let files, let selected):
            VStack(alignment: .leading, spacing: 0) {
                if command.filenames.count > 1 {
                    clarification("Arquivo \(selected.count + 1) de \(command.filenames.count) · Qual é “\(command.filenames[selected.count])”?")
                } else {
                    clarification(files.count == 1 ? "É este o arquivo?" : "Qual arquivo você quer usar?")
                }
                SourceResults(picker: folderPicker, files: files)
            }
        case .choosingOrigin(let command):
            VStack(alignment: .leading, spacing: 0) {
                clarification("Qual é a pasta de origem “\(command.sourceName ?? "")”?")
                DestinationResults(picker: folderPicker, configure: configure)
            }
        case .choosingDestination(let command, _):
            VStack(alignment: .leading, spacing: 0) {
                clarification("Qual pasta “\(command.targetName)” você quer usar?")
                DestinationResults(picker: folderPicker, configure: configure)
            }
        case .missingOrigin(let name):
            LauncherStatus(title: "Origem não encontrada",
                           detail: "Confira o nome ou autorize “\(name)” e suas subpastas. Depois, revise o comando novamente.",
                           symbol: "folder.badge.questionmark", tone: .warning)
        case .missingDestination(let name):
            LauncherStatus(title: "Destino não encontrado",
                           detail: "Confira o nome ou autorize “\(name)” e suas subpastas. Depois, revise o comando novamente.",
                           symbol: "folder.badge.questionmark", tone: .warning)
        case .preparing:
            LauncherStatus(title: "Preparando a prévia…", symbol: "doc.text.magnifyingglass", busy: true)
        case .ready(let plan, _):
            TransferPreviewView(action: plan.action, source: plan.paths.source, destination: plan.paths.destination)
        case .batchReady(let plans, _, let selection):
            BatchTransferView(plans: plans, selection: selection)
        case .checkingBatch:
            LauncherStatus(title: "Revalidando a seleção…", symbol: "doc.text.magnifyingglass", busy: true)
        case .batchProgress(let action, let processed, let total):
            VStack(spacing: 12) {
                Text(action.batchProgressTitle).font(.headline)
                ProgressView(value: Double(processed), total: Double(total)).frame(width: 220)
                Text("\(processed) de \(total) processados").monospacedDigit()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .batchCompleted(let plans, let failures):
            BatchTransferView(plans: plans, failures: failures)
        case .executing(let action):
            LauncherStatus(title: action.progressTitle, symbol: action.launcherSymbol, busy: true)
        case .completed(let destination, let action):
            let detail = destination.map { "\($0.lastPathComponent)\n\(PathSummary.folder($0.deletingLastPathComponent()))" }
            LauncherStatus(title: action.resultTitle, detail: detail, symbol: "checkmark", tone: .success)
                .help(destination?.path ?? action.resultTitle)
                .accessibilityElement(children: .combine)
                .accessibilityValue(destination?.path ?? "")
        case .failed(let message):
            LauncherStatus(title: "Operação interrompida", detail: message,
                           symbol: "exclamationmark.triangle", tone: .destructive)
        case nil:
            if folderPicker.screen == .downloads, suggestions.selected != nil {
                CommandSuggestionList(suggestions: suggestions, complete: complete)
            } else if folderPicker.screen == .downloads, let action = FileCommand.action(in: picker.query) {
                let example = FileCommand.example(for: picker.query) ?? action.example
                let english = example.hasPrefix("move ") || example.hasPrefix("copy ")
                let groups = english ? "“the last 4 files”, “all files” ou “all PDFs”"
                                     : "“os últimos 4 arquivos”, “todos os arquivos” ou “todos os PDFs”"
                let listHint: String = switch action {
                case .rename: example.hasPrefix("rename ") ? "\nEm lote, use “rename all PDFs to Lesson-##”." : "\nEm lote, use “renomeie todos os PDFs para Aula-##”."
                case .move, .copy: "\nUse uma lista ou peça \(groups)."
                case .trash: example.hasPrefix("send ") ? "\nEm lote, use “send all PDFs from Notes to Trash”." : "\nEm lote, use “envie todos os PDFs de Aulas ao Lixo”."
                }
                LauncherStatus(title: "Formato do comando", detail: "\(example)\(listHint)\nSem origem indicada, a busca usa Downloads.",
                               symbol: action.launcherSymbol)
            } else if folderPicker.screen == .downloads, picker.needsAuthorization {
                LauncherStatus(title: "Downloads sem acesso", detail: "Autorize Downloads ou indique outra origem no comando.\n\(picker.message)", symbol: "folder.badge.plus")
            } else if folderPicker.screen == .downloads {
                DownloadResults(picker: picker, useExample: useExample, showPaths: showPaths)
            } else if folderPicker.screen == .authorizedFiles {
                AuthorizedFileResults(search: fileSearch, hasBases: !folderPicker.bases.isEmpty)
            } else {
                VStack(spacing: 0) {
                    if let file = picker.chosen {
                        LauncherRow(icon: "doc", title: file.name, detail: PathSummary.folder(file.url.deletingLastPathComponent()))
                            .accessibilityValue(file.url.path)
                            .help(file.url.path)
                            .padding(.horizontal, 18)
                            .padding(.top, 12)
                    }
                    DestinationResults(picker: folderPicker, configure: configure).disabled(folderPicker.moving)
                }
            }
        }
    }

    @ViewBuilder
    private func reviewButton(_ action: FileCommand.Action, count: Int) -> some View {
        let title = action.batchTitle(count)
        if action == .trash {
            Button(title, role: .destructive, action: confirmTrash)
                .buttonStyle(LauncherButtonStyle(kind: .destructive))
                .accessibilityHint("Envia somente os arquivos da prévia ao Lixo do macOS")
        } else {
            LauncherShortcutButton(title: title, key: .confirm, primary: true, action: confirmTransfer)
        }
    }

    private var selectionHint: some View {
        Text("↑↓ Selecionar")
            .font(.callout)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Use as setas para cima e para baixo para selecionar")
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if folderPicker.screen == .downloads, let url = suggestions.selected {
                LauncherShortcutButton(title: "Fechar sugestões", key: .escape, action: goBack)
                Spacer()
                if suggestions.items.count > 1 { selectionHint }
                LauncherShortcutButton(title: "Completar", key: .tab) { complete(url) }
                LauncherShortcutButton(title: "Revisar", key: .enter, primary: true, action: advance)
            } else if folderPicker.screen == .downloads {
                let isCommand = FileCommand.action(in: picker.query) != nil
                let authorize = picker.needsAuthorization && !isCommand
                LauncherShortcutButton(title: "Configurar pastas", key: .settings, action: configure)
                Spacer(minLength: 0)
                if !isCommand && picker.matches.count > 1 {
                    Text("↑↓ Navegar").font(.caption).foregroundStyle(.secondary)
                        .accessibilityLabel("Use as setas para cima e para baixo para navegar")
                }
                Text("Esc Fechar").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Pressione Escape para fechar")
                Spacer(minLength: 0)
                if !authorize || !picker.query.isEmpty {
                    LauncherShortcutButton(title: "Interpretar", key: .interpret, action: interpret)
                        .help("Interpretar pedido em linguagem natural (⌥Enter)")
                        .disabled(picker.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if authorize {
                    LauncherShortcutButton(title: "Autorizar Downloads", key: .enter, primary: true, action: advance)
                } else {
                    LauncherShortcutButton(title: isCommand ? "Revisar comando" : "Selecionar",
                                           key: .enter, primary: true, action: advance)
                        .disabled(!isCommand && picker.highlighted == nil)
                }
            } else if folderPicker.screen == .authorizedFiles {
                LauncherShortcutButton(title: "Voltar", key: .escape, action: goBack)
                Button("Configurar pastas", action: configure)
                    .buttonStyle(LauncherButtonStyle())
                Spacer()
                if fileSearch.matches.count > 1 { selectionHint }
                LauncherShortcutButton(title: "Mostrar no Finder", key: .enter, primary: true, action: advance)
                    .disabled(fileSearch.highlighted == nil)
            } else if folderPicker.hasResult {
                Spacer()
                LauncherShortcutButton(title: "Concluir", key: .escape, action: goBack)
                LauncherShortcutButton(title: "Nova ação", key: .enter, primary: true, action: newAction)
            } else {
                let backTitle = folderPicker.commandText == nil ? "Voltar" : "Editar comando"
                LauncherShortcutButton(title: backTitle, key: .escape, action: goBack)
                Spacer()
                if folderPicker.missingFolderName != nil {
                    Button("Configurar pastas", action: configure).buttonStyle(LauncherButtonStyle())
                    let title = if case .missingOrigin = folderPicker.transferReview { "Autorizar origem…" } else { "Autorizar destino…" }
                    LauncherShortcutButton(title: title, key: .open, primary: true, action: authorizeMissingFolder)
                } else if case .failed = folderPicker.transferReview {
                    Button("Configurar pastas", action: configure).buttonStyle(LauncherButtonStyle())
                } else if case .batchReady(let plans, _, _) = folderPicker.transferReview, let first = plans.first {
                    reviewButton(first.action, count: plans.count)
                } else if case .ready(let plan, _) = folderPicker.transferReview {
                    reviewButton(plan.action, count: 1)
                } else if folderPicker.isChoosingCandidate {
                    let title = if case .choosingSource = folderPicker.transferReview { "Revisar arquivo" } else { "Revisar pasta" }
                    selectionHint
                    LauncherShortcutButton(title: title, key: .enter, primary: true, action: advance)
                        .disabled(folderPicker.highlighted == nil)
                } else if folderPicker.transferReview == nil {
                    if !folderPicker.bases.isEmpty && folderPicker.unavailable.isEmpty && !folderPicker.needsWriteAccess {
                        Button("Configurar pastas", action: configure)
                            .buttonStyle(LauncherButtonStyle())
                    }
                    if folderPicker.matches.count > 1 { selectionHint }
                    LauncherShortcutButton(title: "Revisar movimentação", key: .enter, primary: true, action: advance)
                        .disabled(folderPicker.loading || folderPicker.highlighted == nil)
                }
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 56)
    }
}

private struct SearchTextField: NSViewRepresentable {
    let field: NSTextField

    func makeNSView(context: Context) -> NSTextField { field }

    func updateNSView(_ nsView: NSTextField, context: Context) {}
}
