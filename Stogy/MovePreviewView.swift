import SwiftUI

struct MovePreviewView: View {
    let source: URL
    let destination: URL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Mover 1 arquivo")
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Label(source.lastPathComponent, systemImage: "doc")
                    .font(.system(size: 14, weight: .medium))
                location("Origem", url: source)
                location("Destino", url: destination)
                Label("Prévia. Nenhum arquivo foi movido.", systemImage: "eye")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }

    private func location(_ title: String, url: URL) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Text(url.path)
                .font(.system(size: 14))
                .textSelection(.enabled)
                .help(url.path)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Prévia de movimentação") {
    MovePreviewView(
        source: URL(fileURLWithPath: "/Downloads/Receita.pdf"),
        destination: URL(fileURLWithPath: "/Receitas/Receita.pdf")
    )
    .frame(width: 640, height: 260)
}
