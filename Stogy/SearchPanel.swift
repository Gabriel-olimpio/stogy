import AppKit
import Carbon.HIToolbox
import StogyCore
import SwiftUI

final class SearchPanel: NSPanel, NSTextFieldDelegate {
    static let shared = SearchPanel()
    let picker = DownloadPicker()
    let folderPicker: FolderPicker

    private let searchField = NSTextField(string: "")
    private let downloadsDirectory: URL?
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

    init(downloadsDirectory: URL? = nil, folderPicker: FolderPicker = FolderPicker()) {
        self.downloadsDirectory = downloadsDirectory
        self.folderPicker = folderPicker
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 360),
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
        contentView = NSHostingView(rootView: SearchContent(
            field: searchField, picker: picker, folderPicker: folderPicker,
            configure: { [weak self] in self?.showFolderSettings() },
            selectFolder: { [weak self] in self?.chooseFolder(replacing: $0) },
            goBack: { [weak self] in self?.goBack() },
            advance: { [weak self] in self?.advanceSelection() },
            confirmTransfer: { [weak self] in self?.folderPicker.confirmReview() }
        ))
        initialFirstResponder = searchField
    }

    func show() {
        guard folderDialog == nil, conflictAlert == nil else { return }
        if !isVisible, !folderPicker.moving {
            picker.reload(from: downloadsDirectory)
            setScreen(.downloads)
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
        guard conflictAlert == nil, pendingReplacement == nil, !folderPicker.moving, folderDialog == nil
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

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            guard !folderPicker.moving else { return }
            let isReturn = [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(event.keyCode))
            if isReturn {
                guard !event.isARepeat else { return }
                let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
                if modifiers == .command {
                    folderPicker.confirmReview()
                    return
                }
                if case .choosingDestination = folderPicker.transferReview, modifiers.isEmpty {
                    advanceSelection()
                    return
                }
                if folderPicker.transferReview != nil { return }
            }
            if case .choosingDestination = folderPicker.transferReview,
               event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                switch Int(event.keyCode) {
                case kVK_UpArrow: folderPicker.moveSelection(by: -1); return
                case kVK_DownArrow: folderPicker.moveSelection(by: 1); return
                default: break
                }
            }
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
            folderPicker.cancelReview()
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
            advanceSelection()
        default:
            return false
        }
        return true
    }

    private func advanceSelection() {
        guard !folderPicker.moving else { return }
        if case .choosingDestination = folderPicker.transferReview {
            folderPicker.reviewCommandDestination(from: downloadsDirectory)
            return
        }
        guard folderPicker.transferReview == nil else { return }
        switch folderPicker.screen {
        case .downloads:
            let text = searchField.stringValue
            if FileCommand.action(in: text) != nil {
                picker.search(for: text)
                setScreen(.destinations)
                makeFirstResponder(nil)
                folderPicker.resolveCommand(text, from: downloadsDirectory)
                return
            }
            picker.confirmSelection()
            guard picker.chosen != nil else { return }
            folderPicker.search(for: "")
            setScreen(.destinations)
            folderPicker.reload()
        case .destinations:
            guard !folderPicker.loading, let download = picker.chosen else { return }
            folderPicker.confirmSelection()
            guard folderPicker.chosen != nil else { return }
            makeFirstResponder(nil)
            folderPicker.reviewMove(download, from: downloadsDirectory)
        case .settings:
            break
        }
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
        if case .completed = folderPicker.transferReview {
            folderPicker.cancelReview()
            orderOut(nil)
            return
        }
        switch folderPicker.screen {
        case .downloads:
            orderOut(nil)
        case .destinations:
            if folderPicker.commandText != nil {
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
            if openedSettingsDirectly {
                picker.reload(from: downloadsDirectory)
                openedSettingsDirectly = false
            }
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
        folderPicker.cancelReview()
        makeFirstResponder(nil)
        folderPicker.screen = screen
        guard screen != .settings else { return }
        if screen == .downloads { folderPicker.cancelScan() }
        let prompt = screen == .downloads ? "Digite um comando ou busque em Downloads" : "Buscar pasta de destino"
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
            if response == .OK, let url = dialog.url {
                defer { url.stopAccessingSecurityScopedResource() }
                self?.folderPicker.register(url, replacing: id)
            }
            self?.folderDialog = nil
        }
    }
}

private struct SearchContent: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let field: NSTextField
    @ObservedObject var picker: DownloadPicker
    @ObservedObject var folderPicker: FolderPicker
    let configure: () -> Void
    let selectFolder: (UUID?) -> Void
    let goBack: () -> Void
    let advance: () -> Void
    let confirmTransfer: () -> Void

    var body: some View {
        let settingsOpen = folderPicker.screen == .settings
        let reviewing = folderPicker.transferReview != nil
        let fieldHidden = settingsOpen || reviewing

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                SearchTextField(field: field).frame(height: 26)
            }
            .padding(.horizontal, 16)
            .frame(height: settingsOpen ? 0 : 56)
            .clipped()
            .opacity(fieldHidden ? 0 : 1)
            .accessibilityHidden(fieldHidden)
            .allowsHitTesting(!fieldHidden && !folderPicker.moving)
            .overlay(alignment: .leading) {
                if reviewing {
                    Label(folderPicker.commandText ?? "Movimentação de arquivo", systemImage: "folder")
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .accessibilityAddTraits(.isHeader)
                        .help(folderPicker.commandText ?? "Movimentação de arquivo")
                        .padding(.horizontal, 16)
                }
            }

            if settingsOpen {
                FolderSettings(picker: folderPicker, selectFolder: selectFolder, done: goBack)
            } else {
                Divider()
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                footer
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .windowBackgroundColor))
            } else {
                RoundedRectangle(cornerRadius: 16).fill(.regularMaterial)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch folderPicker.transferReview {
        case .resolvingCommand(let action):
            ProgressView(action == .rename ? "Localizando arquivo…" : "Localizando arquivo e pasta…")
                .controlSize(.small)
        case .choosingDestination(let name, _, _):
            VStack(alignment: .leading, spacing: 0) {
                Text("Qual pasta “\(name)” você quer usar?")
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                    .padding(16)
                DestinationResults(picker: folderPicker, configure: configure)
            }
        case .preparing:
            ProgressView("Preparando a prévia…").controlSize(.small)
        case .ready(let plan):
            TransferPreviewView(action: plan.action, source: plan.paths.source, destination: plan.paths.destination)
        case .executing(let action):
            ProgressView(action.progressTitle).controlSize(.small)
        case .completed(let destination, let action):
            VStack(alignment: .leading, spacing: 8) {
                Label(action.resultTitle, systemImage: "checkmark.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(destination.path)
                    .textSelection(.enabled)
                    .help(destination.path)
            }
            .padding(16)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
                .padding(16)
        case nil:
            if folderPicker.screen == .downloads {
                if let action = FileCommand.action(in: picker.query) {
                    Text(action.example)
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .padding(16)
                } else {
                    VStack(spacing: 0) {
                        if picker.query.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(FileCommand.Action.move.example)
                                Text(FileCommand.Action.copy.example)
                                Text(FileCommand.Action.rename.example)
                            }
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                        }
                        DownloadResults(picker: picker)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    if let file = picker.chosen {
                        Label(file.name, systemImage: "doc")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                    }
                    DestinationResults(picker: folderPicker, configure: configure).disabled(folderPicker.moving)
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            if folderPicker.screen == .downloads {
                Button("Configurar pastas…", action: configure)
                    .keyboardShortcut(",", modifiers: .command)
                Spacer()
                let isCommand = FileCommand.action(in: picker.query) != nil
                Button(isCommand ? "Revisar comando" : "Selecionar arquivo", action: advance)
                    .disabled(!isCommand && picker.highlighted == nil)
            } else if case .completed = folderPicker.transferReview {
                Spacer()
                Button("Concluir", action: goBack)
            } else {
                Button(action: goBack) {
                    HStack(spacing: 8) {
                        Text(folderPicker.commandText == nil ? "Voltar" : "Editar comando")
                        Text("Esc").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel(folderPicker.commandText == nil ? "Voltar" : "Editar comando")
                .accessibilityHint("Pressione Escape")
                .disabled(folderPicker.moving)
                Spacer()
                if case .ready(let plan) = folderPicker.transferReview {
                    Button(action: confirmTransfer) {
                        HStack(spacing: 8) {
                            Text(plan.action.confirmationTitle)
                            Text("⌘↵").font(.system(size: 12))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel(plan.action.confirmationTitle)
                    .accessibilityHint("Pressione Comando e Enter para confirmar")
                } else if case .choosingDestination = folderPicker.transferReview {
                    Button("Revisar pasta", action: advance).disabled(folderPicker.highlighted == nil)
                } else if folderPicker.transferReview == nil {
                    Button("Revisar movimentação", action: advance)
                        .disabled(folderPicker.loading || folderPicker.highlighted == nil || folderPicker.moving)
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
    }
}

private struct SearchTextField: NSViewRepresentable {
    let field: NSTextField

    func makeNSView(context: Context) -> NSTextField { field }

    func updateNSView(_ nsView: NSTextField, context: Context) {}
}
