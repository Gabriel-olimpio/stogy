import AppKit
import Darwin
import SwiftUI

struct SandboxBookmarkProbe: View {
    let root: URL
    let id: UUID
    @State private var status = "Verificando o isolamento da pasta de teste…"
    @State private var canSelect = false

    private var restoring: Bool { CommandLine.arguments.contains("--restore-bookmark") }
    private var store: FolderBookmarkStore {
        FolderBookmarkStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("StogyBookmarkProbe-\(id.uuidString)", isDirectory: true))
    }
    private var source: URL { root.appendingPathComponent("Origem/amostra.txt") }
    private var control: URL { root.deletingLastPathComponent().appendingPathComponent("Controle/preservado.txt") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(status)
            if canSelect {
                Text(root.path).textSelection(.enabled)
                Button("Autorizar pasta de teste", action: selectFolder)
            }
        }
        .padding(16)
        .onAppear(perform: verify)
    }

    private func verify() {
        do {
            log("PID \(ProcessInfo.processInfo.processIdentifier)")
            try requireDenied(source)
            try requireDenied(control)
            if restoring {
                log("Acesso direto bloqueado antes de abrir o bookmark.")
                try store.withAccess(to: id) { folder in
                    guard folder.path == root.path else { throw ProbeError.wrongFolder }
                    try checkFixture(at: folder.appendingPathComponent("Origem/amostra.txt"))
                    try requireDenied(control)
                    log("Leitura e escrita concedidas pelo bookmark. Controle externo bloqueado.")
                }
                try requireDenied(source)
                log("PASS: acesso bloqueado após fechar o escopo.")
                NSApp.terminate(nil)
            } else {
                status = "Acesso bloqueado. Autorize a pasta temporária pelo seletor."
                canSelect = true
            }
        } catch {
            status = error.localizedDescription
            log("FAIL: \(status)")
            NSApp.terminate(nil)
        }
    }

    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.directoryURL = root
        panel.prompt = "Autorizar"
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        defer { folder.stopAccessingSecurityScopedResource() }

        do {
            guard folder.path == root.path else { throw ProbeError.wrongFolder }
            try checkFixture(at: source)
            try requireDenied(control)
            try store.save(folder, as: id)
            log("PASS: bookmark salvo após a seleção.")
            NSApp.terminate(nil)
        } catch {
            status = error.localizedDescription
            log("Falha ao registrar. \(status)")
        }
    }

    private func checkFixture(at file: URL) throws {
        let expected = Data("Dados fictícios do Stogy\n".utf8)
        guard try Data(contentsOf: file) == expected else { throw ProbeError.wrongContents }
        // Opening for writing verifies the permission without changing the fixture.
        let descriptor = open(file.path, O_WRONLY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw posixError(errno) }
        close(descriptor)
    }

    private func requireDenied(_ file: URL) throws {
        let descriptor = open(file.path, O_RDONLY)
        if descriptor >= 0 {
            close(descriptor)
            throw ProbeError.unexpectedAccess
        }
        let code = errno
        guard code == EPERM || code == EACCES else { throw posixError(code) }
    }

    private func log(_ message: String) {
        FileHandle.standardOutput.write(Data((message + "\n").utf8))
    }

    private enum ProbeError: LocalizedError {
        case wrongFolder, wrongContents, unexpectedAccess

        var errorDescription: String? {
            switch self {
            case .wrongFolder: "Selecione a pasta temporária Autorizada."
            case .wrongContents: "O arquivo fictício tem conteúdo inesperado."
            case .unexpectedAccess: "O sandbox permitiu acesso fora do escopo."
            }
        }
    }
}
