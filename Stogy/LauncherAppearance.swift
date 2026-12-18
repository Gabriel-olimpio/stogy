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
