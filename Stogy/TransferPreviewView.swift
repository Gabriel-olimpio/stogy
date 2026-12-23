import StogyCore
import SwiftUI

struct TransferPreviewView: View {
    let action: FileCommand.Action
    let source: URL
    let destination: URL?
    var title: String? = nil
    var preservedOriginal: URL? = nil
    var restoresOriginalName = false

    private var restoresFromTrash: Bool { action == .trash && destination != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    LauncherGlyph(symbol: action.launcherSymbol, tone: action == .trash && !restoresFromTrash ? .destructive : .accent,
                                  size: 38)
                    Text(title ?? (action == .trash ? "Enviar 1 arquivo ao Lixo?" : action.confirmationTitle))
                        .font(.system(size: 18, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                }
                if action == .rename, let destination {
                    HStack(alignment: .top, spacing: 10) {
                        location("Nome atual", title: source.lastPathComponent, icon: "doc")
                        Image(systemName: "arrow.right")
                            .foregroundStyle(.secondary)
                            .padding(.top, 34)
                            .accessibilityHidden(true)
                        location(restoresOriginalName ? "Nome original" : "Novo nome", title: destination.lastPathComponent, icon: "pencil")
                    }
                    let folder = source.deletingLastPathComponent()
                    location("Pasta", title: folder.lastPathComponent, icon: "folder.fill", detail: folder.path)
                } else {
                    location(restoresFromTrash ? "Arquivo no Lixo" : sourceLabel,
                             title: source.lastPathComponent, icon: "doc", detail: source.path)
                    if let preservedOriginal {
                        location("Original preservado", title: preservedOriginal.lastPathComponent,
                                 icon: "doc", detail: preservedOriginal.path)
                    }
                    if let destination, restoresFromTrash {
                        location("Caminho original", title: destination.lastPathComponent,
                                 icon: "folder.fill", detail: destination.path)
                    } else if let destination {
                        location("Destino", title: destination.deletingLastPathComponent().lastPathComponent,
                                 icon: "folder.fill", detail: destination.path)
                    } else if action == .trash {
                        HStack(spacing: 10) {
                            LauncherGlyph(symbol: "exclamationmark.circle", tone: .warning)
                            Text("Somente este arquivo irá ao Lixo do macOS, sem exclusão permanente.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .modifier(LauncherSurface())
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
    }

    private var sourceLabel: String {
        preservedOriginal == nil ? "Origem" : "Cópia a enviar ao Lixo"
    }

    private func location(_ label: String, title: String, icon: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            LauncherLabel(text: label)
            LauncherRow(icon: icon, title: title, detail: detail, wrapsText: true)
                .textSelection(.enabled)
                .help(detail ?? title)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

#Preview("Prévia de envio ao Lixo") {
    TransferPreviewView(
        action: .trash,
        source: URL(fileURLWithPath: "/Downloads/Receita.pdf"),
        destination: nil
    )
    .frame(width: 640, height: 260)
}

extension FileCommand.Action {
    func batchTitle(_ count: Int) -> String {
        if count == 1 { return confirmationTitle }
        switch self {
        case .move: return "Mover \(count) arquivos"
        case .copy: return "Copiar \(count) arquivos"
        case .rename: return "Renomear \(count) arquivos"
        case .trash: return "Enviar \(count) arquivos ao Lixo"
        }
    }

    var batchProgressTitle: String {
        switch self {
        case .move: "Movendo arquivos…"
        case .copy: "Copiando arquivos…"
        case .rename: "Renomeando arquivos…"
        case .trash: "Enviando arquivos ao Lixo…"
        }
    }

    var batchResult: String {
        switch self {
        case .move: "arquivos movidos"
        case .copy: "arquivos copiados"
        case .rename: "arquivos renomeados"
        case .trash: "arquivos enviados ao Lixo"
        }
    }

    var confirmationTitle: String {
        switch self {
        case .move: "Mover 1 arquivo"
        case .copy: "Copiar 1 arquivo"
        case .rename: "Renomear 1 arquivo"
        case .trash: "Enviar 1 arquivo ao Lixo"
        }
    }

    var progressTitle: String {
        switch self {
        case .move: "Movendo arquivo…"
        case .copy: "Copiando arquivo…"
        case .rename: "Renomeando arquivo…"
        case .trash: "Enviando arquivo ao Lixo…"
        }
    }

    var resultTitle: String {
        switch self {
        case .move: "1 arquivo movido"
        case .copy: "1 arquivo copiado"
        case .rename: "1 arquivo renomeado"
        case .trash: "1 arquivo enviado ao Lixo"
        }
    }
}

struct BatchTransferView: View {
    let plans: [FolderPicker.ReviewedTransfer]
    var failures: [URL: String]? = nil
    var selection: FolderPicker.BatchSelection = .named

    private func recencyDetail(_ index: Int) -> String? {
        guard case .recent(let recent) = selection else { return nil }
        let file = recent.files[index]
        let label = file.usesModificationDate ? "Modificação" : "Adição à pasta"
        return label + " · " + file.date.formatted(date: .abbreviated, time: .standard)
    }

    var body: some View {
        if let first = plans.first {
            let source = first.paths.source.deletingLastPathComponent().path
            let target = first.paths.destination?.deletingLastPathComponent().path ?? "Lixo do macOS"
            let trash = first.action == .trash
            let previewTitle = first.action.batchTitle(plans.count) + (trash ? "?" : "")
            let failed = failures?.count ?? 0
            let completed = plans.count - failed
            let result = first.action.batchResult
            let total = failed == 0 ? "\(completed)" : "\(completed) de \(plans.count)"
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    LauncherGlyph(symbol: failures == nil ? first.action.launcherSymbol :
                                    (failed == 0 ? "checkmark" : "exclamationmark.triangle"),
                                  tone: failures == nil ? (trash ? .destructive : .accent) : (failed == 0 ? .success : .warning))
                    Text(failures == nil ? previewTitle : "\(total) \(result)")
                        .font(.system(size: 18, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                }
                if trash, failures == nil {
                    Label("Só os arquivos listados, sem subpastas. O envio ao Lixo não é uma exclusão permanente.",
                          systemImage: "exclamationmark.triangle")
                        .font(.callout.weight(.medium))
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if case .directFiles(let filter) = selection, !trash {
                    let scope = filter.map { "\($0.filterLabel) · " } ?? ""
                    Label(scope + "Só arquivos visíveis desta pasta. Sem subpastas ou links simbólicos.", systemImage: "folder")
                        .font(.callout)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if case .recent(let recent) = selection, recent.requested > plans.count {
                    Label("Só \(plans.count) de \(recent.requested) com data disponível. Confira a seleção.",
                          systemImage: "exclamationmark.triangle")
                        .font(.callout.weight(.medium))
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if trash {
                    Text("Origem · \(source)").help(source)
                    if case .directFiles(let filter?) = selection {
                        Text(filter.filterLabel).font(.callout)
                    }
                } else if first.action == .rename {
                    Text("Pasta · \(source)").help(source)
                    if failures == nil {
                        let order = if case .named = selection { "Ordem do pedido" } else { "Mais recentes primeiro" }
                        Text("\(order) · Extensões preservadas")
                            .font(.callout)
                    }
                } else {
                    Text("Origem · \(source)").help(source)
                    Text("Destino · \(target)").help(target)
                }
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(plans.indices, id: \.self) { index in
                            let paths = plans[index].paths
                            let oldName = paths.source.lastPathComponent
                            let title = if first.action == .rename, let destination = paths.destination {
                                "\(oldName) → \(destination.lastPathComponent)"
                            } else { oldName }
                            let reason = failures?[paths.source]
                            let detail = reason ?? (failures == nil ? recencyDetail(index) : "Concluído")
                            let fullPath = "\(paths.source.path) → \(paths.destination?.path ?? target)"
                            LauncherRow(icon: failures == nil ? "doc" : (reason == nil ? "checkmark.circle" : "exclamationmark.triangle"),
                                        title: title, detail: detail, height: 40, wrapsText: true)
                                .help(fullPath)
                                .accessibilityValue(fullPath)
                        }
                    }
                }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
    }
}
