import StogyCore
import SwiftUI

private struct LauncherPalette {
    let scheme: ColorScheme
    var dark: Bool { scheme == .dark }
    var panel: Color {
        dark ? Color(red: 0.095, green: 0.09, blue: 0.125) : Color(red: 0.97, green: 0.96, blue: 0.955)
    }
    var surface: Color { .white.opacity(dark ? 0.048 : 0.86) }
    var border: Color { .primary.opacity(dark ? 0.14 : 0.11) }
    var accent: Color {
        dark ? Color(red: 0.72, green: 0.64, blue: 1) : Color(red: 0.17, green: 0.32, blue: 0.69)
    }
    var primaryButton: Color {
        dark ? Color(red: 0.43, green: 0.30, blue: 0.79) : Color(red: 0.12, green: 0.31, blue: 0.73)
    }
    var destructiveButton: Color { Color(red: 0.66, green: 0.16, blue: 0.24) }
}

struct LauncherChrome: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let palette = LauncherPalette(scheme: scheme)
        let shape = RoundedRectangle(cornerRadius: 18)
        content
            .background {
                ZStack {
                    if !reduceTransparency { shape.fill(.regularMaterial) }
                    shape.fill(palette.panel.opacity(reduceTransparency ? 1 : 0.96))
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(palette.border).allowsHitTesting(false) }
            .tint(palette.accent)
    }
}

struct LauncherSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var selected = false

    func body(content: Content) -> some View {
        let palette = LauncherPalette(scheme: scheme)
        let shape = RoundedRectangle(cornerRadius: 10)
        content
            .background(selected ? palette.accent.opacity(0.15) : palette.surface, in: shape)
            .overlay { shape.strokeBorder(selected ? palette.accent : palette.border).allowsHitTesting(false) }
            .contentShape(shape)
    }
}

struct LauncherGlyph: View {
    enum Tone { case brand, neutral, accent, success, destructive, warning }

    @Environment(\.colorScheme) private var scheme
    let symbol: String
    var tone: Tone = .neutral
    var size: CGFloat = 32

    private var ink: Color {
        switch tone {
        case .brand: .white
        case .neutral: .primary
        case .accent: LauncherPalette(scheme: scheme).accent
        case .success: scheme == .dark ? Color(red: 0.52, green: 0.91, blue: 0.69)
                                      : Color(red: 0.09, green: 0.42, blue: 0.27)
        case .destructive: scheme == .dark ? Color(red: 1, green: 0.64, blue: 0.65)
                                          : Color(red: 0.70, green: 0.16, blue: 0.24)
        case .warning: scheme == .dark ? Color(red: 1, green: 0.77, blue: 0.43)
                                       : Color(red: 0.48, green: 0.27, blue: 0.04)
        }
    }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.47, weight: .medium))
            .foregroundStyle(ink)
            .frame(width: size, height: size)
            .background(tone == .brand ? LauncherPalette(scheme: scheme).primaryButton : ink.opacity(0.10),
                        in: RoundedRectangle(cornerRadius: size * 0.26))
            .accessibilityHidden(true)
    }
}

struct LauncherLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

// Display only. File operations always receive the original URLs.
enum PathSummary {
    static func folder(_ url: URL) -> String {
        let parts = url.pathComponents.dropFirst()
        guard !parts.isEmpty else { return "/" }
        if parts.first == "Volumes", let volume = parts.dropFirst().first {
            let tail = parts.dropFirst(2)
            return ([volume] + (tail.count > 2 ? ["…"] : []) + tail.suffix(2)).joined(separator: " › ")
        }
        // Avoid filling a row with a long parent. A collision below brings back the necessary context.
        if parts.count == 3 && parts.first == "Users" { return url.lastPathComponent }
        guard let parent = parts.dropLast().last, parent.count <= 24 else { return url.lastPathComponent }
        return parts.suffix(2).joined(separator: " › ")
    }

    // Extend a shared suffix only as far as the first distinguishing ancestor.
    static func folders(_ urls: [URL]) -> [URL: String] {
        let unique = Set(urls)
        if unique.count > 1, let first = unique.first, !first.path.hasPrefix("/Volumes/"),
           unique.allSatisfy({ $0.deletingLastPathComponent() == first.deletingLastPathComponent() }) {
            return Dictionary(uniqueKeysWithValues: unique.map { ($0, $0.lastPathComponent) })
        }
        let groups = Dictionary(grouping: unique, by: folder)
        var labels = [URL: String]()
        for (label, group) in groups {
            guard group.count > 1 else { labels[group[0]] = label; continue }
            let components = group.map(\.pathComponents)
            let maxDepth = components.map(\.count).max() ?? 0
            var depth = 2
            while depth < maxDepth,
                  Set(components.map { $0.suffix(depth) }).count < group.count {
                depth += 1
            }
            for (url, parts) in zip(group, components) {
                labels[url] = parts.suffix(depth).joined(separator: " › ")
            }
        }
        return labels
    }
}

struct PathDetails: Identifiable {
    let id = UUID()
    let text: String

    static func transfer(source: URL, destination: URL?, original: URL? = nil) -> String {
        var lines = ["Origem\n\(source.path)", "Destino\n\(destination?.path ?? "Lixo do macOS")"]
        if let original { lines.append("Original preservado\n\(original.path)") }
        return lines.joined(separator: "\n\n")
    }
}

struct PathDetailsView: View {
    @Environment(\.dismiss) private var dismiss
    let details: PathDetails

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Caminhos completos", systemImage: "folder")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            PathText(text: details.text)
            HStack {
                Text("Use as setas para navegar").foregroundStyle(.secondary)
                Spacer()
                LauncherShortcutButton(title: "Voltar", key: .escape) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 480, height: 288)
    }

    // Native read-only text supports keyboard scrolling and selection even with long paths.
    private struct PathText: NSViewRepresentable {
        let text: String

        func makeNSView(context: Context) -> NSScrollView {
            let scroll = NSTextView.scrollableTextView()
            guard let view = scroll.documentView as? NSTextView else { return scroll }
            view.isEditable = false
            view.isSelectable = true
            view.isRichText = false
            view.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            view.textColor = .labelColor
            view.textContainerInset = NSSize(width: 8, height: 8)
            view.string = text
            view.setAccessibilityLabel("Caminhos completos")
            DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
            return scroll
        }

        func updateNSView(_ scroll: NSScrollView, context: Context) {}
    }
}

struct LauncherRow: View {
    @Environment(\.colorScheme) private var scheme
    let icon: String
    let title: String
    var detail: String? = nil
    var selected = false
    var height: CGFloat = 48
    var wrapsText = false

    var body: some View {
        HStack(spacing: 10) {
            LauncherGlyph(symbol: icon, tone: selected ? .accent : .neutral, size: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail {
                    Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .lineLimit(wrapsText ? nil : 1)
            .truncationMode(.middle)
            .fixedSize(horizontal: false, vertical: wrapsText)
            Spacer(minLength: 4)
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(LauncherPalette(scheme: scheme).accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, wrapsText ? 6 : 0)
        .frame(minHeight: height)
        .modifier(LauncherSurface(selected: selected))
        .accessibilityElement(children: .combine)
    }
}

struct LauncherButtonStyle: ButtonStyle {
    enum Kind { case secondary, primary, destructive }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    var kind: Kind = .secondary

    func makeBody(configuration: Configuration) -> some View {
        let palette = LauncherPalette(scheme: scheme)
        let shape = RoundedRectangle(cornerRadius: 8)
        let fill: Color = switch kind {
        case .secondary: palette.surface
        case .primary: palette.primaryButton
        case .destructive: palette.destructiveButton
        }
        return configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(kind == .secondary ? Color.primary : .white)
            .padding(.horizontal, 13)
            .frame(minHeight: 34)
            .background(fill, in: shape)
            .overlay { shape.strokeBorder(palette.border).allowsHitTesting(false) }
            .opacity(enabled ? (configuration.isPressed ? 0.80 : 1) : 0.44)
            .contentShape(shape)
    }
}

// The panel routes the keystrokes. These labels must not register a second handler.
struct LauncherShortcutButton: View {
    enum Key: String {
        case tab = "Tab", enter = "↵", escape = "Esc", interpret = "⌥↵", confirm = "⌘↵"
        case open = "⌘O", settings = "⌘,", find = "⌘F", paths = "⌘I"

        var spoken: String {
            switch self {
            case .tab: "Tab"
            case .enter: "Enter"
            case .escape: "Escape"
            case .interpret: "Option e Enter"
            case .confirm: "Comando e Enter"
            case .open: "Comando e O"
            case .settings: "Comando e vírgula"
            case .find: "Comando e F"
            case .paths: "Comando e I"
            }
        }
    }

    let title: String
    let key: Key
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).lineLimit(1)
                Text(key.rawValue)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 4)
                    .frame(minHeight: 18)
                    .background(.foreground.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .buttonStyle(LauncherButtonStyle(kind: primary ? .primary : .secondary))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(title)
        .accessibilityHint("Pressione \(key.spoken)")
    }
}

struct LauncherStatus: View {
    let title: String
    var detail: String? = nil
    let symbol: String
    var tone: LauncherGlyph.Tone = .accent
    var busy = false

    var body: some View {
        VStack(spacing: 12) {
            LauncherGlyph(symbol: symbol, tone: tone, size: 50)
            Text(title)
                .font(.system(size: 19, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if busy {
                ProgressView()
                    .progressViewStyle(.linear)
                    .frame(width: 174)
                    .accessibilityLabel(title)
            }
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension FileCommand.Action {
    var launcherSymbol: String {
        switch self {
        case .move: "arrow.right"
        case .copy: "doc.on.doc"
        case .rename: "pencil"
        case .trash: "trash"
        }
    }
}
