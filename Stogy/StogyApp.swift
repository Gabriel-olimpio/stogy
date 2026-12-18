import Carbon.HIToolbox
import SwiftUI

@main
struct StogyApp: App {
    @Environment(\.openWindow) private var openWindow
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Stogy", systemImage: "folder.fill") {
            Button("Abrir Stogy") { SearchPanel.shared.show() }
            if delegate.shortcutUnavailable {
                Text("Atalho ⌃⌥Espaço indisponível")
            }
            Button("Histórico…") {
                openWindow(id: "history")
                NSApp.activate()
            }
            Button("Configurar pastas…") { SearchPanel.shared.showFolderSettings() }
            Divider()
            Button("Encerrar Stogy") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }

        Window("Histórico de operações", id: "history") {
            OperationHistoryView(history: .shared)
        }
        .defaultSize(width: 580, height: 420)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    @Published private(set) var shortcutUnavailable = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let target = GetApplicationEventTarget()
        var event = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let installed = InstallEventHandler(target, { _, _, _ in
            MainActor.assumeIsolated { SearchPanel.shared.show() }
            return noErr
        }, 1, &event, nil, nil)

        guard installed == noErr else {
            shortcutUnavailable = true
            return
        }

        var hotKey: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(kVK_Space), UInt32(controlKey | optionKey),
            EventHotKeyID(signature: 0x53746F67, id: 1), target,
            OptionBits(kEventHotKeyExclusive), &hotKey
        )
        shortcutUnavailable = status != noErr
    }
}
