import AppKit
import Darwin
import SwiftUI

@main
struct SandboxMoveApp: App {
    var body: some Scene {
        Window("Stogy · Prova de permissões", id: "sandbox-move") {
            if let path = Bundle.main.object(forInfoDictionaryKey: "StogyFixtureRoot") as? String {
                let root = URL(fileURLWithPath: path, isDirectory: true)
                if let value = Bundle.main.object(forInfoDictionaryKey: "StogyBookmarkID") as? String,
                   let id = UUID(uuidString: value) {
                    SandboxBookmarkProbe(root: root, id: id)
                } else {
                    SandboxMoveView(root: root)
                }
            } else {
                Text("Inicie a prova com bash PoC/SandboxMove/run.sh.")
                    .padding(24)
            }
        }
        .defaultSize(width: 640, height: 320)
    }
}

private struct SandboxMoveView: View {
    private struct Preview {
        let selectedFolder: URL
        let plan: MovePlan
    }

    let root: URL
    @State private var preview: Preview?
    @State private var status = "Verificando o isolamento da pasta de teste…"
    @State private var canSelect = false

    private let fixtureBytes = Data("Dados fictícios do Stogy\n".utf8)
    private var source: URL { root.appendingPathComponent("Origem/amostra.txt") }
    private var destinationDirectory: URL { root.appendingPathComponent("Destino", isDirectory: true) }
    private var control: URL { root.deletingLastPathComponent().appendingPathComponent("Controle/preservado.txt") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mover um arquivo de teste").font(.headline)
            Text(status)
            if let preview {
                path("Origem", preview.plan.source)
                path("Destino", preview.plan.destination)
                HStack {
                    Button("Cancelar", role: .cancel, action: cancelPreview)
                    Spacer()
                    Button("Confirmar movimento", action: confirmMove)
                        .buttonStyle(.borderedProminent)
                }
            } else if canSelect {
                path("Pasta de teste", root)
                Button("Selecionar pasta de teste", action: selectFolder)
            }
        }
        .padding(16)
        .frame(minWidth: 560, alignment: .leading)
        .onAppear(perform: checkInitialAccess)
        .onDisappear(perform: releaseSelection)
    }

    private func path(_ label: String, _ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).foregroundStyle(.secondary)
            Text(url.path).textSelection(.enabled)
        }
    }

    private func checkInitialAccess() {
        do {
            try requireDenied(source)
            try requireDenied(control)
            setStatus("Acesso bloqueado antes da seleção. Autorize a pasta de teste.")
            canSelect = true
        } catch {
            setStatus("A prova foi interrompida. \(error.localizedDescription)")
        }
    }

    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.directoryURL = root.deletingLastPathComponent()
        panel.prompt = "Autorizar pasta"
        guard panel.runModal() == .OK, let selectedFolder = panel.url else {
            setStatus("Seleção cancelada.")
            return
        }

        // NSOpenPanel already opened access. Keep that URL until confirmation or cancellation.
        var keepAccess = false
        defer {
            if !keepAccess { selectedFolder.stopAccessingSecurityScopedResource() }
        }
        do {
            guard selectedFolder.path == root.path else { throw ProbeError.unexpectedFolder }
            try requireDenied(control)
            guard try Data(contentsOf: source) == fixtureBytes else { throw ProbeError.unexpectedContents }
            let plan = try prepareMove(from: source, into: destinationDirectory, within: root)
            preview = Preview(selectedFolder: selectedFolder, plan: plan)
            keepAccess = true
            setStatus("Pasta autorizada. O arquivo de controle permanece bloqueado. Confira a prévia.")
        } catch {
            setStatus("Prévia indisponível. \(error.localizedDescription)")
        }
    }

    private func cancelPreview() {
        releaseSelection()
        setStatus("Prévia cancelada. O arquivo não foi movido.")
    }

    private func confirmMove() {
        guard let preview else { return }
        defer { releaseSelection() }

        let moved: URL
        do {
            moved = try moveFile(preview.plan, approved: true)
        } catch {
            setStatus("Movimento recusado. \(error.localizedDescription)")
            return
        }

        canSelect = false
        do {
            guard try Data(contentsOf: moved) == fixtureBytes else { throw ProbeError.unexpectedContents }
            try requireMissing(source)
            try requireDenied(control)
            setStatus("Movimento verificado. Origem ausente, destino íntegro, controle bloqueado.\n\(moved.path)")
        } catch {
            setStatus("Arquivo movido para \(moved.path). Verificação incompleta. \(error.localizedDescription)")
        }
    }

    private func releaseSelection() {
        preview?.selectedFolder.stopAccessingSecurityScopedResource()
        preview = nil
    }

    private func requireDenied(_ url: URL) throws {
        let descriptor = open(url.path, O_RDONLY)
        if descriptor >= 0 {
            close(descriptor)
            throw ProbeError.unexpectedAccess
        }
        let code = errno
        guard code == EPERM || code == EACCES else { throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO) }
    }

    private func requireMissing(_ url: URL) throws {
        var info = stat()
        guard lstat(url.path, &info) == -1, errno == ENOENT else { throw ProbeError.sourceStillPresent }
    }

    private func setStatus(_ message: String) {
        status = message
        FileHandle.standardOutput.write(Data((message + "\n").utf8))
    }
}

private enum ProbeError: LocalizedError {
    case unexpectedFolder, unexpectedAccess, unexpectedContents, sourceStillPresent

    var errorDescription: String? {
        switch self {
        case .unexpectedFolder: "Selecione a pasta Autorizada criada pelo script."
        case .unexpectedAccess: "O arquivo fora do escopo estava acessível."
        case .unexpectedContents: "O conteúdo diverge do arquivo fictício esperado."
        case .sourceStillPresent: "A origem continua presente ou sua ausência não pôde ser verificada."
        }
    }
}
