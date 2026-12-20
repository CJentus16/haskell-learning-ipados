import SwiftUI

// MARK: - Studio Appearance & Resolved Theme

/// User-selected appearance preference persisted in `AppStateStore`.
public enum ReaderAppearance: String, CaseIterable, Codable, Sendable, Identifiable {
    case system
    case light
    case paper
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "柔白"
        case .paper: return "暖纸"
        case .dark: return "墨夜"
        }
    }

    public var shortName: String { displayName }

    public var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .paper: return "book.pages"
        case .dark: return "moon.stars"
        }
    }

    /// Returns an explicit `ColorScheme` override, or `nil` when following iPadOS system appearance.
    public var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light, .paper: return .light
        case .dark: return .dark
        }
    }

    /// Resolves this preference against the current iPadOS environment `ColorScheme`.
    public func resolvedTheme(for systemScheme: ColorScheme) -> ReaderTheme {
        switch self {
        case .system:
            return systemScheme == .dark ? .dark : .light
        case .light:
            return .light
        case .paper:
            return .paper
        case .dark:
            return .dark
        }
    }

    public mutating func cycle() {
        switch self {
        case .system: self = .light
        case .light: self = .paper
        case .paper: self = .dark
        case .dark: self = .system
        }
    }
}

/// Concrete resolved surface theme used by `EditorialPalette`.
public enum ReaderTheme: String, CaseIterable, Codable, Sendable, Identifiable {
    case light
    case paper
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .light: return "柔白 Studio"
        case .paper: return "暖纸 Paper"
        case .dark: return "墨夜 Charcoal"
        }
    }

    public var shortName: String {
        switch self {
        case .light: return "柔白"
        case .paper: return "暖纸"
        case .dark: return "墨夜"
        }
    }

    public var iconName: String {
        switch self {
        case .light: return "sun.max"
        case .paper: return "book.pages"
        case .dark: return "moon.stars"
        }
    }

    public var preferredColorScheme: ColorScheme {
        self == .dark ? .dark : .light
    }

    public var isDark: Bool {
        self == .dark
    }
}

/// User-selected reading typography scale for the Chapter Reader.
public enum ReaderFontScale: String, CaseIterable, Codable, Sendable, Identifiable {
    case compact
    case standard
    case comfortable
    case large

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .compact: return "小"
        case .standard: return "标准"
        case .comfortable: return "舒适"
        case .large: return "大"
        }
    }

    public var bodyPointSize: CGFloat {
        switch self {
        case .compact: return 15.5
        case .standard: return 17.0
        case .comfortable: return 18.5
        case .large: return 20.5
        }
    }

    public var codePointSize: CGFloat {
        switch self {
        case .compact: return 13.5
        case .standard: return 14.5
        case .comfortable: return 15.5
        case .large: return 17.0
        }
    }

    public var lineSpacing: CGFloat {
        switch self {
        case .compact: return 6.0
        case .standard: return 7.5
        case .comfortable: return 8.5
        case .large: return 10.0
        }
    }

    public var scaleFactor: CGFloat {
        bodyPointSize / 17.0
    }
}

// MARK: - Editorial Studio Palette (Apple Books / Craft / Developer Craft)

public struct EditorialPalette: Sendable, Equatable {
    public let theme: ReaderTheme
    public let isHighContrast: Bool

    // Tonal surfaces (layered without heavy CSS borders)
    public let canvas: Color               // Primary reading / workspace canvas
    public let sidebarBackground: Color    // Native NavigationSplitView sidebar surface
    public let folio: Color                // Secondary tonal surface (cards, callouts, headers)
    public let elevatedSurface: Color      // Elevated floating/popout surface
    public let linen: Color                // Subtle inset tonal well (pills, badges, hover wells)

    // Typography inks
    public let ink: Color
    public let secondaryInk: Color
    public let mutedInk: Color

    // Singular scholarly Apple Studio accent (Indigo-Cobalt)
    public let accent: Color
    public let accentDeep: Color
    public let accentTint: Color
    public let accentForeground: Color

    // Tonal code well (adapts naturally to Light, Paper, and Dark like Apple Developer Docs)
    public let codeWell: Color
    public let codeHeader: Color
    public let codeInk: Color
    public let codeMuted: Color
    public let codeAccent: Color

    // Inline code span tokens (used by EditorialInlineText)
    public let inlineCodeInk: Color
    public let inlineCodeBackground: Color

    // Semantic pedagogical signals
    public let warn: Color
    public let warnTint: Color
    public let fault: Color
    public let faultTint: Color
    public let verified: Color
    public let verifiedTint: Color

    // Delicate 0.5pt Apple hairlines & structural rules
    public let hairline: Color
    public let structuralRule: Color

    public var isDark: Bool {
        theme == .dark
    }

    public var isPaper: Bool {
        theme == .paper
    }

    // Precomputed static palettes (zero repeated hex parsing inside SwiftUI `body`)
    public static let light = EditorialPalette.build(.light, highContrast: false)
    public static let lightHighContrast = EditorialPalette.build(.light, highContrast: true)
    public static let paper = EditorialPalette.build(.paper, highContrast: false)
    public static let paperHighContrast = EditorialPalette.build(.paper, highContrast: true)
    public static let dark = EditorialPalette.build(.dark, highContrast: false)
    public static let darkHighContrast = EditorialPalette.build(.dark, highContrast: true)

    public static func forTheme(_ theme: ReaderTheme, highContrast: Bool = false) -> EditorialPalette {
        switch (theme, highContrast) {
        case (.light, false): return .light
        case (.light, true): return .lightHighContrast
        case (.paper, false): return .paper
        case (.paper, true): return .paperHighContrast
        case (.dark, false): return .dark
        case (.dark, true): return .darkHighContrast
        }
    }

    public static func forAppearance(
        _ appearance: ReaderAppearance,
        systemScheme: ColorScheme,
        highContrast: Bool = false
    ) -> EditorialPalette {
        forTheme(appearance.resolvedTheme(for: systemScheme), highContrast: highContrast)
    }

    private static func build(_ theme: ReaderTheme, highContrast: Bool) -> EditorialPalette {
        switch theme {
        case .light:
            // Refined Apple Studio Ivory / Pure Light (Apple Books + Craft + Apple Developer)
            return EditorialPalette(
                theme: .light,
                isHighContrast: highContrast,
                canvas: Color(hex: 0xFFFFFF),
                sidebarBackground: Color(hex: 0xF5F5F7),
                folio: Color(hex: 0xF7F8FA),
                elevatedSurface: Color(hex: 0xFFFFFF),
                linen: Color(hex: 0xEEF0F4),
                ink: Color(hex: 0x1D1D1F),
                secondaryInk: highContrast ? Color(hex: 0x2F3238) : Color(hex: 0x4C515C),
                mutedInk: highContrast ? Color(hex: 0x4C515C) : Color(hex: 0x7D838F),
                accent: highContrast ? Color(hex: 0x1C45B8) : Color(hex: 0x2B5CE6),
                accentDeep: Color(hex: 0x1E46B8),
                accentTint: Color(hex: 0x2B5CE6, alpha: highContrast ? 0.16 : 0.10),
                accentForeground: Color(hex: 0xFFFFFF),
                codeWell: Color(hex: 0xF5F6F9),
                codeHeader: Color(hex: 0xECEEF3),
                codeInk: Color(hex: 0x1D1D1F),
                codeMuted: highContrast ? Color(hex: 0x4C515C) : Color(hex: 0x6E7582),
                codeAccent: highContrast ? Color(hex: 0x1C45B8) : Color(hex: 0x2B5CE6),
                inlineCodeInk: highContrast ? Color(hex: 0x183CA3) : Color(hex: 0x244BC0),
                inlineCodeBackground: Color(hex: 0x2B5CE6, alpha: highContrast ? 0.14 : 0.08),
                warn: highContrast ? Color(hex: 0x994900) : Color(hex: 0xB85C0B),
                warnTint: Color(hex: 0xB85C0B, alpha: highContrast ? 0.14 : 0.08),
                fault: highContrast ? Color(hex: 0xA81D26) : Color(hex: 0xC8323B),
                faultTint: Color(hex: 0xC8323B, alpha: highContrast ? 0.14 : 0.08),
                verified: highContrast ? Color(hex: 0x13683B) : Color(hex: 0x1F7E4B),
                verifiedTint: Color(hex: 0x1F7E4B, alpha: highContrast ? 0.14 : 0.09),
                hairline: Color(hex: 0x1D1D1F, alpha: highContrast ? 0.24 : 0.085),
                structuralRule: Color(hex: 0x1D1D1F, alpha: highContrast ? 0.42 : 0.16)
            )

        case .paper:
            // Warm Apple Books Sepia / Editorial Monograph Paper
            return EditorialPalette(
                theme: .paper,
                isHighContrast: highContrast,
                canvas: Color(hex: 0xF8F4EB),
                sidebarBackground: Color(hex: 0xF1ECE1),
                folio: Color(hex: 0xF3EEE3),
                elevatedSurface: Color(hex: 0xFCF9F2),
                linen: Color(hex: 0xE9E2D3),
                ink: Color(hex: 0x241F18),
                secondaryInk: highContrast ? Color(hex: 0x3A3329) : Color(hex: 0x574E41),
                mutedInk: highContrast ? Color(hex: 0x574E41) : Color(hex: 0x867B6B),
                accent: highContrast ? Color(hex: 0x1E46A8) : Color(hex: 0x2A55BF),
                accentDeep: Color(hex: 0x1E429E),
                accentTint: Color(hex: 0x2A55BF, alpha: highContrast ? 0.16 : 0.10),
                accentForeground: Color(hex: 0xFCF9F2),
                codeWell: Color(hex: 0xEFE9DC),
                codeHeader: Color(hex: 0xE7E0D0),
                codeInk: Color(hex: 0x241F18),
                codeMuted: highContrast ? Color(hex: 0x4C4438) : Color(hex: 0x746A5B),
                codeAccent: highContrast ? Color(hex: 0x1E46A8) : Color(hex: 0x2A55BF),
                inlineCodeInk: highContrast ? Color(hex: 0x1A3E96) : Color(hex: 0x234AA8),
                inlineCodeBackground: Color(hex: 0x2A55BF, alpha: highContrast ? 0.14 : 0.085),
                warn: highContrast ? Color(hex: 0x8F430C) : Color(hex: 0xAE5619),
                warnTint: Color(hex: 0xAE5619, alpha: highContrast ? 0.15 : 0.09),
                fault: highContrast ? Color(hex: 0x992020) : Color(hex: 0xB83333),
                faultTint: Color(hex: 0xB83333, alpha: highContrast ? 0.15 : 0.09),
                verified: highContrast ? Color(hex: 0x175E38) : Color(hex: 0x237348),
                verifiedTint: Color(hex: 0x237348, alpha: highContrast ? 0.15 : 0.09),
                hairline: Color(hex: 0x241F18, alpha: highContrast ? 0.25 : 0.095),
                structuralRule: Color(hex: 0x241F18, alpha: highContrast ? 0.44 : 0.18)
            )

        case .dark:
            // Refined Deep Charcoal / Ink (Apple Studio Dark — neutral charcoal, never green)
            return EditorialPalette(
                theme: .dark,
                isHighContrast: highContrast,
                canvas: Color(hex: 0x121316),
                sidebarBackground: Color(hex: 0x17181C),
                folio: Color(hex: 0x1B1D22),
                elevatedSurface: Color(hex: 0x21242B),
                linen: Color(hex: 0x262932),
                ink: Color(hex: 0xF2F3F7),
                secondaryInk: highContrast ? Color(hex: 0xCED2DC) : Color(hex: 0xA8AEBC),
                mutedInk: highContrast ? Color(hex: 0xA4AAB8) : Color(hex: 0x7C8291),
                accent: highContrast ? Color(hex: 0x82ABFF) : Color(hex: 0x6494FF),
                accentDeep: Color(hex: 0x4A7CF0),
                accentTint: Color(hex: 0x6494FF, alpha: highContrast ? 0.24 : 0.15),
                accentForeground: Color(hex: 0x0F1116),
                codeWell: Color(hex: 0x181A20),
                codeHeader: Color(hex: 0x1F2229),
                codeInk: Color(hex: 0xECEEF4),
                codeMuted: highContrast ? Color(hex: 0xB5BCCB) : Color(hex: 0x8B92A3),
                codeAccent: highContrast ? Color(hex: 0x82ABFF) : Color(hex: 0x6494FF),
                inlineCodeInk: highContrast ? Color(hex: 0x99BCFF) : Color(hex: 0x84ACFF),
                inlineCodeBackground: Color(hex: 0x6494FF, alpha: highContrast ? 0.22 : 0.14),
                warn: highContrast ? Color(hex: 0xFFB57A) : Color(hex: 0xF09B59),
                warnTint: Color(hex: 0xF09B59, alpha: highContrast ? 0.20 : 0.13),
                fault: highContrast ? Color(hex: 0xFF9A9E) : Color(hex: 0xEC7B80),
                faultTint: Color(hex: 0xEC7B80, alpha: highContrast ? 0.20 : 0.13),
                verified: highContrast ? Color(hex: 0x7CE0A8) : Color(hex: 0x5CC88D),
                verifiedTint: Color(hex: 0x5CC88D, alpha: highContrast ? 0.20 : 0.13),
                hairline: Color(hex: 0xF2F3F7, alpha: highContrast ? 0.26 : 0.095),
                structuralRule: Color(hex: 0xF2F3F7, alpha: highContrast ? 0.44 : 0.19)
            )
        }
    }
}

// MARK: - Color Hex Helper

public extension Color {
    /// Initializes a `Color` from a hex string such as `#F8F4EB`, `2B5CE6`, or `#2B5CE6CC`.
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

// MARK: - Environment Keys (iPadOS 17.0+)

private struct EditorialPaletteKey: EnvironmentKey {
    static let defaultValue: EditorialPalette = .light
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

// MARK: - Calibrated Native iPadOS Motion Curves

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
        .system(.title3, design: .default).weight(.semibold)
    }

    /// Editorial card or callout title — scales with Dynamic Type `.headline`.
    public static var cardTitle: Font {
        .system(.headline, design: .default)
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

    // MARK: Configurable Reader Typography Helpers

    public static func readerTitle(scale: ReaderFontScale, useSerif: Bool) -> Font {
        .system(size: round(32 * scale.scaleFactor), weight: .bold, design: useSerif ? .serif : .default)
    }

    public static func readerHeading(scale: ReaderFontScale, useSerif: Bool) -> Font {
        .system(size: round(22 * scale.scaleFactor), weight: .semibold, design: useSerif ? .serif : .default)
    }

    public static func readerLead(scale: ReaderFontScale, useSerif: Bool) -> Font {
        .system(size: round(19 * scale.scaleFactor), weight: .regular, design: useSerif ? .serif : .default)
    }

    public static func readerBody(scale: ReaderFontScale, useSerif: Bool) -> Font {
        .system(size: scale.bodyPointSize, weight: .regular, design: useSerif ? .serif : .default)
    }

    public static func readerCode(scale: ReaderFontScale) -> Font {
        .system(size: scale.codePointSize, weight: .regular, design: .monospaced)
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

// MARK: - Studio Layout Metrics

public enum EditorialMetrics {
    /// Focused book-column reading measure (~66ch).
    public static let proseFocusedWidth: CGFloat = 680

    /// Spacious reading measure (~76ch).
    public static let proseSpaciousWidth: CGFloat = 780

    /// Default reading measure alias.
    public static let proseMaxWidth: CGFloat = 720

    /// Breakout plate maximum width for reduction steppers and wide contrasts.
    public static let breakoutMaxWidth: CGFloat = 960

    /// Unified native NavigationSplitView sidebar ideal width across all 6 modules.
    public static let sidebarMinWidth: CGFloat = 272
    public static let sidebarIdealWidth: CGFloat = 296
    public static let sidebarMaxWidth: CGFloat = 340

    /// Corner radius for tonal plates and code wells.
    public static let plateCornerRadius: CGFloat = 12

    /// Corner radius for unified sidebar rows.
    public static let sidebarRowCornerRadius: CGFloat = 10

    /// Corner radius for badges and tactile chips.
    public static let chipCornerRadius: CGFloat = 8

    /// Minimum HIG touch target size.
    public static let minTapTarget: CGFloat = 44
}

// MARK: - Native Apple Studio Button Styles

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
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
            .foregroundStyle(palette.accentForeground)
            .lineLimit(1)
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 8 : 10)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.accentDeep : palette.accent)
            )
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.98 : 1.0)
            .contentShape(Capsule())
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Tonal Apple-style secondary button (no heavy Tailwind 1px outer frame unless High Contrast is active).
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
        let fillColor: Color = {
            if let tint {
                return tint.opacity(configuration.isPressed ? 0.18 : 0.11)
            }
            return configuration.isPressed ? palette.linen : palette.folio
        }()

        return configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, compact ? 12 : 15)
            .padding(.vertical, compact ? 7 : 9)
            .frame(minHeight: compact ? 34 : EditorialMetrics.minTapTarget)
            .background(
                Capsule()
                    .fill(fillColor)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        palette.isHighContrast ? (tint ?? palette.structuralRule) : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.25 : 0.5
                    )
            )
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.98 : 1.0)
            .contentShape(Capsule())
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
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 34)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.linen : Color.clear)
            )
            .contentShape(Capsule())
            .hoverEffect(.highlight)
    }
}
