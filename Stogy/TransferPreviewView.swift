import StogyCore
import SwiftUI

struct TransferPreviewView: View {
    let action: FileCommand.Action
    let source: URL
    let destination: URL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(action.confirmationTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                if action == .rename {
                    VStack(alignment: .leading, spacing: 8) {
                        location("Nome atual", url: source, nameOnly: true)
                        Image(systemName: "arrow.down").accessibilityHidden(true)
                        location("Novo nome", url: destination, nameOnly: true)
                    }
                    location("Pasta", url: source.deletingLastPathComponent())
                } else {
                    Label(source.lastPathComponent, systemImage: "doc")
                        .font(.system(size: 14, weight: .medium))
                    location("Origem", url: source)
                    location("Destino", url: destination)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }

    private func location(_ title: String, url: URL, nameOnly: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Text(nameOnly ? url.lastPathComponent : url.path)
                .font(.system(size: 14))
                .textSelection(.enabled)
                .help(url.path)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Prévia de cópia") {
    TransferPreviewView(
        action: .copy,
        source: URL(fileURLWithPath: "/Downloads/Receita.pdf"),
        destination: URL(fileURLWithPath: "/Receitas/Receita.pdf")
    )
    .frame(width: 640, height: 260)
}

#Preview("Prévia de renomeação") {
    TransferPreviewView(
        action: .rename,
        source: URL(fileURLWithPath: "/Downloads/Receita.pdf"),
        destination: URL(fileURLWithPath: "/Downloads/Receita de família.pdf")
    )
    .frame(width: 640, height: 260)
}

extension FileCommand.Action {
    var confirmationTitle: String {
        switch self {
        case .move: "Mover 1 arquivo"
        case .copy: "Copiar 1 arquivo"
        case .rename: "Renomear 1 arquivo"
        }
    }

    var progressTitle: String {
        switch self {
        case .move: "Movendo arquivo…"
        case .copy: "Copiando arquivo…"
        case .rename: "Renomeando arquivo…"
        }
    }

    var resultTitle: String {
        switch self {
        case .move: "1 arquivo movido"
        case .copy: "1 arquivo copiado"
        case .rename: "1 arquivo renomeado"
        }
    }
}
