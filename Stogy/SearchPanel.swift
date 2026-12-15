import AppKit
import Carbon.HIToolbox
import SwiftUI

final class SearchPanel: NSPanel, NSTextFieldDelegate {
    static let shared = SearchPanel()
    let picker = DownloadPicker()
    let folderPicker: FolderPicker

    private let searchField = NSTextField(string: "")
    private let downloadsDirectory: URL?
    private var screenBeforeSettings: FolderPicker.Screen = .downloads
    private var folderDialog: NSOpenPanel?
    private var conflictAlert: NSAlert?
    private var confirmation: NSPanel?
    private var confirmationTask: Task<Void, Never>?

    // A borderless panel must opt in to receiving keyboard input.
    override var canBecomeKey: Bool { true }

    init(downloadsDirectory: URL? = nil, folderPicker: FolderPicker = FolderPicker()) {
        self.downloadsDirectory = downloadsDirectory
        self.folderPicker = folderPicker
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 340),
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

        searchField.font = .systemFont(ofSize: 21)
        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.delegate = self
        contentView = NSHostingView(rootView: SearchContent(
            field: searchField, picker: picker, folderPicker: folderPicker,
            configure: { [weak self] in self?.showFolderSettings() },
            selectFolder: { [weak self] in self?.chooseFolder(replacing: $0) },
            goBack: { [weak self] in self?.goBack() }
        ))
        initialFirstResponder = searchField
    }

    func show() {
        guard folderDialog == nil, conflictAlert == nil else { return }
        if !isVisible {
            picker.reload(from: downloadsDirectory)
            setScreen(.downloads)
            center()
        }
        contentView?.layoutSubtreeIfNeeded()
        makeKeyAndOrderFront(nil)
        if folderPicker.screen != .settings { makeFirstResponder(searchField) }
    }

    func showFolderSettings() {
        guard conflictAlert == nil else { return }
        show()
        guard !folderPicker.moving, folderDialog == nil, folderPicker.screen != .settings else { return }
        screenBeforeSettings = folderPicker.screen
        setScreen(.settings)
        folderPicker.reload()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            guard !folderPicker.moving else { return }
            if event.isARepeat && [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(event.keyCode)) { return }
        }
        if event.type == .keyDown && event.keyCode == UInt16(kVK_Escape) && folderDialog == nil && conflictAlert == nil {
            goBack()
            return
        }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        if folderDialog == nil && conflictAlert == nil && !folderPicker.moving && folderPicker.moveError == nil {
            folderPicker.cancelScan()
            orderOut(nil)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        guard !folderPicker.moving else { return }
        switch folderPicker.screen {
        case .downloads: picker.search(for: searchField.stringValue)
        case .destinations: folderPicker.search(for: searchField.stringValue)
        case .settings: break
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard !folderPicker.moving else { return true }
        switch command {
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(by: 1)
        case #selector(NSResponder.insertNewline(_:)):
            if folderPicker.screen == .downloads {
                picker.confirmSelection()
                if picker.chosen != nil {
                    folderPicker.search(for: "")
                    setScreen(.destinations)
                    folderPicker.reload()
                }
            } else if folderPicker.screen == .destinations, let download = picker.chosen {
                folderPicker.confirmSelection()
                folderPicker.moveSelected(download, onConflict: { [weak self] conflict in
                    self?.showConflict(conflict)
                }) { [weak self] target in
                    self?.showConfirmation(for: target)
                }
            }
        default:
            return false
        }
        return true
    }

    private func moveSelection(by step: Int) {
        switch folderPicker.screen {
        case .downloads: picker.moveSelection(by: step)
        case .destinations:
            if folderPicker.chosen == nil { folderPicker.moveSelection(by: step) }
        case .settings: break
        }
    }

    private func goBack() {
        guard !folderPicker.moving else { return }
        folderPicker.moveError = nil
        switch folderPicker.screen {
        case .downloads:
            orderOut(nil)
        case .destinations:
            if folderPicker.chosen != nil {
                folderPicker.chosen = nil
                makeFirstResponder(searchField)
            } else {
                picker.chosen = nil
                setScreen(.downloads)
            }
        case .settings:
            setScreen(screenBeforeSettings)
            if screenBeforeSettings == .destinations { folderPicker.reload() }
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
        }
        present(alert) { panel, response in
            if response == .alertSecondButtonReturn && conflict.canTrash {
                panel.confirmTrash(conflict)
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
        makeFirstResponder(nil)
        folderPicker.screen = screen
        guard screen != .settings else { return }
        if screen == .downloads { folderPicker.cancelScan() }
        let prompt = screen == .downloads ? "Buscar em Downloads" : "Buscar pasta de destino"
        searchField.placeholderString = prompt
        searchField.setAccessibilityLabel(prompt)
        searchField.stringValue = screen == .downloads ? picker.query : folderPicker.query
        if isVisible { makeFirstResponder(searchField) }
    }

    private func chooseFolder(replacing id: UUID?) {
        guard folderDialog == nil, conflictAlert == nil else { return }
        let dialog = NSOpenPanel()
        dialog.title = id == nil ? "Adicionar pasta-base" : "Recadastrar pasta-base"
        dialog.prompt = "Selecionar pasta"
        dialog.canChooseFiles = false
        dialog.canChooseDirectories = true
        dialog.canCreateDirectories = false
        dialog.allowsMultipleSelection = false

        folderDialog = dialog
        dialog.beginSheetModal(for: self) { [weak self] response in
            guard let self else { return }
            if response == .OK, let url = dialog.url {
                self.folderPicker.register(url, replacing: id)
            }
            self.folderDialog = nil
        }
    }
}

private struct SearchContent: View {
    let field: NSTextField
    @ObservedObject var picker: DownloadPicker
    @ObservedObject var folderPicker: FolderPicker
    let configure: () -> Void
    let selectFolder: (UUID?) -> Void
    let goBack: () -> Void

    var body: some View {
        let settingsOpen = folderPicker.screen == .settings
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                SearchTextField(field: field)
                    .frame(height: 26)
            }
            .font(.system(size: 21))
            .padding(.horizontal, 20)
            .frame(height: settingsOpen ? 0 : 62)
            .clipped()
            .opacity(settingsOpen ? 0 : 1)
            .accessibilityHidden(settingsOpen)
            .allowsHitTesting(!settingsOpen && !folderPicker.moving)

            switch folderPicker.screen {
            case .downloads:
                Divider()
                DownloadResults(picker: picker)
            case .destinations:
                if let file = picker.chosen {
                    HStack {
                        Label(file.name, systemImage: "doc").lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Voltar", action: goBack).disabled(folderPicker.moving)
                    }
                    .font(.caption)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
                }
                Divider()
                DestinationResults(picker: folderPicker, configure: configure).disabled(folderPicker.moving)
            case .settings:
                FolderSettings(picker: folderPicker, selectFolder: selectFolder, done: goBack)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct SearchTextField: NSViewRepresentable {
    let field: NSTextField

    func makeNSView(context: Context) -> NSTextField { field }

    func updateNSView(_ nsView: NSTextField, context: Context) {}
}
