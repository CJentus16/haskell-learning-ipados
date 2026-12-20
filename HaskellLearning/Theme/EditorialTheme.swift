import SwiftUI

// MARK: - Reader Theme

public enum ReaderTheme: String, CaseIterable, Codable, Sendable, Identifiable {
    case paper
    case ink

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .paper: return "暖纸 Paper"
        case .ink: return "深墨 Ink"
        }
    }

    public var shortName: String {
        switch self {
        case .paper: return "暖纸"
        case .ink: return "深墨"
        }
    }

    public var iconName: String {
        switch self {
        case .paper: return "sun.max"
        case .ink: return "moon.stars"
        }
    }

    public var preferredColorScheme: ColorScheme {
        switch self {
        case .paper: return .light
        case .ink: return .dark
        }
    }

    public var isDark: Bool {
        self == .ink
    }

    public mutating func toggle() {
        self = (self == .paper) ? .ink : .paper
    }
}

// MARK: - Editorial Palette

public struct EditorialPalette: Sendable, Equatable {
    public let theme: ReaderTheme
    public let isHighContrast: Bool

    // Surfaces
    public let canvas: Color
    public let folio: Color
    public let linen: Color

    // Typography inks
    public let ink: Color
    public let secondaryInk: Color
    public let mutedInk: Color

    // Singular primary editorial accent
    public let accent: Color
    public let accentDeep: Color
    public let accentTint: Color

    // Code well
    public let codeWell: Color
    public let codeInk: Color
    public let codeMuted: Color
    public let codeAccent: Color

    // Semantic pedagogical signals
    public let warn: Color
    public let warnTint: Color
    public let fault: Color
    public let faultTint: Color
    public let verified: Color
    public let verifiedTint: Color

    // Hairlines & structural rules
    public let hairline: Color
    public let structuralRule: Color

    public var isDark: Bool {
        theme == .ink
    }

    // Precomputed static palettes (avoids repeated hex parsing in SwiftUI body passes)
    public static let paper = EditorialPalette.build(.paper, highContrast: false)
    public static let paperHighContrast = EditorialPalette.build(.paper, highContrast: true)
    public static let ink = EditorialPalette.build(.ink, highContrast: false)
    public static let inkHighContrast = EditorialPalette.build(.ink, highContrast: true)

    public static func forTheme(_ theme: ReaderTheme, highContrast: Bool = false) -> EditorialPalette {
        switch (theme, highContrast) {
        case (.paper, false): return .paper
        case (.paper, true): return .paperHighContrast
        case (.ink, false): return .ink
        case (.ink, true): return .inkHighContrast
        }
    }

    private static func build(_ theme: ReaderTheme, highContrast: Bool) -> EditorialPalette {
        switch theme {
        case .paper:
            return EditorialPalette(
                theme: .paper,
                isHighContrast: highContrast,
                canvas: Color(hex: 0xF6F3EC),
                folio: Color(hex: 0xFCFBF8),
                linen: Color(hex: 0xEDE8DD),
                ink: Color(hex: 0x1A1B1E),
                secondaryInk: highContrast ? Color(hex: 0x31353E) : Color(hex: 0x4E535E),
                mutedInk: highContrast ? Color(hex: 0x4E535E) : Color(hex: 0x767B86),
                accent: highContrast ? Color(hex: 0x15433B) : Color(hex: 0x1E5A50),
                accentDeep: Color(hex: 0x15433B),
                accentTint: Color(hex: 0x1E5A50, alpha: highContrast ? 0.16 : 0.09),
                codeWell: Color(hex: 0x181B20),
                codeInk: Color(hex: 0xE8ECF2),
                codeMuted: highContrast ? Color(hex: 0xB5BCC8) : Color(hex: 0x939BA8),
                codeAccent: Color(hex: 0x74BFB2),
                warn: highContrast ? Color(hex: 0x8A3E18) : Color(hex: 0xA85328),
                warnTint: Color(hex: 0xA85328, alpha: highContrast ? 0.14 : 0.08),
                fault: highContrast ? Color(hex: 0x8A2222) : Color(hex: 0xA63434),
                faultTint: Color(hex: 0xA63434, alpha: highContrast ? 0.14 : 0.08),
                verified: highContrast ? Color(hex: 0x1B5237) : Color(hex: 0x266A4A),
                verifiedTint: Color(hex: 0x266A4A, alpha: highContrast ? 0.14 : 0.09),
                hairline: Color(hex: 0x1A1B1E, alpha: highContrast ? 0.28 : 0.10),
                structuralRule: Color(hex: 0x1A1B1E, alpha: highContrast ? 0.48 : 0.22)
            )

        case .ink:
            return EditorialPalette(
                theme: .ink,
                isHighContrast: highContrast,
                canvas: Color(hex: 0x141518),
                folio: Color(hex: 0x1C1E23),
                linen: Color(hex: 0x24272E),
                ink: Color(hex: 0xECEAE4),
                secondaryInk: highContrast ? Color(hex: 0xC7CCD6) : Color(hex: 0xA9AEB8),
                mutedInk: highContrast ? Color(hex: 0xA2A8B4) : Color(hex: 0x7C828E),
                accent: highContrast ? Color(hex: 0x74BFB2) : Color(hex: 0x5CA99C),
                accentDeep: Color(hex: 0x74BFB2),
                accentTint: Color(hex: 0x5CA99C, alpha: highContrast ? 0.22 : 0.14),
                codeWell: Color(hex: 0x0F1115),
                codeInk: Color(hex: 0xE8ECF2),
                codeMuted: highContrast ? Color(hex: 0xB5BCC8) : Color(hex: 0x8D95A3),
                codeAccent: Color(hex: 0x74BFB2),
                warn: highContrast ? Color(hex: 0xF0A277) : Color(hex: 0xDF8A5D),
                warnTint: Color(hex: 0xDF8A5D, alpha: highContrast ? 0.18 : 0.12),
                fault: highContrast ? Color(hex: 0xF19595) : Color(hex: 0xE27C7C),
                faultTint: Color(hex: 0xE27C7C, alpha: highContrast ? 0.18 : 0.12),
                verified: highContrast ? Color(hex: 0x81D1A7) : Color(hex: 0x65B98E),
                verifiedTint: Color(hex: 0x65B98E, alpha: highContrast ? 0.18 : 0.12),
                hairline: Color(hex: 0xECEAE4, alpha: highContrast ? 0.30 : 0.11),
                structuralRule: Color(hex: 0xECEAE4, alpha: highContrast ? 0.50 : 0.24)
            )
        }
    }
}

// MARK: - Color Hex Helper

public extension Color {
    /// Initializes a `Color` from a hex string such as `#F6F3EC`, `1E5A50`, or `#1E5A50CC`.
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)

        let r, g, b, a: Double
        switch cleaned.count {
        case 6:
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
            a = 1.0
        case 8:
            r = Double((value >> 24) & 0xFF) / 255.0
            g = Double((value >> 16) & 0xFF) / 255.0
            b = Double((value >> 8) & 0xFF) / 255.0
            a = Double(value & 0xFF) / 255.0
        case 3:
            r = Double(((value >> 8) & 0xF) * 17) / 255.0
            g = Double(((value >> 4) & 0xF) * 17) / 255.0
            b = Double((value & 0xF) * 17) / 255.0
            a = 1.0
        default:
            r = 0.5
            g = 0.5
            b = 0.5
            a = 1.0
        }

        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

// MARK: - Environment Keys (iPadOS 17.0 Compatible)

private struct EditorialPaletteKey: EnvironmentKey {
    static let defaultValue: EditorialPalette = .paper
}

private struct WorkspaceActiveKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

public extension EnvironmentValues {
    var editorialPalette: EditorialPalette {
        get { self[EditorialPaletteKey.self] }
        set { self[EditorialPaletteKey.self] = newValue }
    }

    /// True when the enclosing root workspace mode is currently active and visible.
    /// Background workspaces receive `false` so timers, canvases, and animations pause automatically.
    var isWorkspaceActive: Bool {
        get { self[WorkspaceActiveKey.self] }
        set { self[WorkspaceActiveKey.self] = newValue }
    }
}

public extension View {
    func editorialPalette(_ palette: EditorialPalette) -> some View {
        environment(\.editorialPalette, palette)
    }

    func workspaceActive(_ active: Bool) -> some View {
        environment(\.isWorkspaceActive, active)
    }
}

// MARK: - Calibrated GPU-Friendly Motion Curves

public enum EditorialMotion {
    /// Crisp spring for selection highlights, tabs, chips, and step transitions.
    public static let snappy: Animation = .spring(response: 0.28, dampingFraction: 0.86)

    /// Fluid editorial spring for panels, cards, and graph focus transitions.
    public static let smooth: Animation = .spring(response: 0.36, dampingFraction: 0.88)

    /// Subtle fast ease for press feedback and micro-toggles.
    public static let quick: Animation = .easeOut(duration: 0.15)

    /// Returns `animation` unless Reduce Motion is enabled.
    public static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

// MARK: - Dynamic Type Semantic Fonts

public enum EditorialFonts {
    /// Chapter opener display title — scales with Dynamic Type `.largeTitle`.
    public static var displayTitle: Font {
        .system(.largeTitle, design: .serif).weight(.semibold)
    }

    /// Primary page title — scales with Dynamic Type `.title`.
    public static var chapterTitle: Font {
        .system(.title, design: .serif).weight(.semibold)
    }

    /// Section heading — scales with Dynamic Type `.title2`.
    public static var sectionHeading: Font {
        .system(.title2, design: .serif).weight(.semibold)
    }

    /// Secondary heading / breakout plate title — scales with Dynamic Type `.title3`.
    public static var subheading: Font {
        .system(.title3, design: .serif).weight(.medium)
    }

    /// Editorial card or callout title — scales with Dynamic Type `.headline`.
    public static var cardTitle: Font {
        .system(.headline, design: .serif)
    }

    /// Lead paragraph / epigraph — scales with Dynamic Type `.title3`.
    public static var leadProse: Font {
        .system(.title3, design: .default)
    }

    /// Primary body prose — scales with Dynamic Type `.body`.
    public static var bodyProse: Font {
        .system(.body, design: .default)
    }

    /// Supporting annotations and captions — scales with Dynamic Type `.subheadline`.
    public static var captionProse: Font {
        .system(.subheadline, design: .default)
    }

    /// Metadata and footnotes — scales with Dynamic Type `.footnote`.
    public static var footnote: Font {
        .system(.footnote, design: .default)
    }

    /// Code plates and blocks — scales with Dynamic Type `.callout`.
    public static var codeBody: Font {
        .system(.callout, design: .monospaced)
    }

    /// Inline signatures and derivation expressions — scales with Dynamic Type `.subheadline`.
    public static var codeInline: Font {
        .system(.subheadline, design: .monospaced)
    }

    /// Small monospace labels and tags — scales with Dynamic Type `.caption`.
    public static var codeCaption: Font {
        .system(.caption, design: .monospaced)
    }

    /// Tabular monospace numerals for chapter numbers and step indices.
    public static var monoNumeral: Font {
        .system(.caption, design: .monospaced).monospacedDigit()
    }

    /// Compact monospace pill badge.
    public static var monoBadge: Font {
        .system(.caption2, design: .monospaced).weight(.medium)
    }

    /// Resolves weight respecting iPadOS Bold Text accessibility preference.
    public static func weight(
        for legibilityWeight: LegibilityWeight?,
        regular: Font.Weight = .regular,
        bold: Font.Weight = .semibold
    ) -> Font.Weight {
        legibilityWeight == .bold ? bold : regular
    }
}

// MARK: - Editorial Layout Metrics

public enum EditorialMetrics {
    /// Comfortable reading prose measure (~72ch).
    public static let proseMaxWidth: CGFloat = 720

    /// Breakout plate maximum width for reduction steppers, code contrasts, and motion plates.
    public static let breakoutMaxWidth: CGFloat = 940

    /// Unified catalog/directory pane width across Reader, Reduction, Hackage, Typeclass, and Mastery.
    public static let catalogWidth: CGFloat = 304

    /// Corner radius for folio plates and code wells.
    public static let plateCornerRadius: CGFloat = 10

    /// Corner radius for unified catalog rows.
    public static let catalogRowCornerRadius: CGFloat = 10

    /// Corner radius for badges and tactile chips.
    public static let chipCornerRadius: CGFloat = 6

    /// Minimum HIG touch target size.
    public static let minTapTarget: CGFloat = 44
}

// MARK: - Editorial Tactile Button Styles

public struct EditorialPrimaryButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(palette.isDark ? Color(hex: 0x0F1115) : Color(hex: 0xFCFBF8))
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 8 : 10)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? palette.accentDeep : palette.accent)
            )
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.985 : 1.0)
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

public struct EditorialOutlineButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var compact: Bool
    public var tint: Color?

    public init(compact: Bool = false, tint: Color? = nil) {
        self.compact = compact
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        let fg = tint ?? palette.ink
        let borderColor = tint ?? palette.structuralRule

        return configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, compact ? 10 : 14)
            .padding(.vertical, compact ? 7 : 9)
            .frame(minHeight: compact ? 34 : EditorialMetrics.minTapTarget)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? palette.linen : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.5 : 1)
            )
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.985 : 1.0)
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

public struct EditorialGhostButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var tint: Color?

    public init(tint: Color? = nil) {
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EditorialFonts.captionProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(tint ?? palette.secondaryInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 34)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? palette.linen : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            .hoverEffect(.highlight)
    }
}
