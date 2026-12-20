import SwiftUI
import UIKit

// MARK: - Studio Appearance & Resolved Theme

/// User-selected appearance preference persisted in `AppStateStore`.
/// Exposes 3 signature tactile studio surfaces (`柔白`, `暖纸`, `墨夜`) via `studioSwatches`,
/// while keeping `.system` for first-launch system tracking and legacy persistence compatibility.
public enum ReaderAppearance: String, CaseIterable, Codable, Sendable, Identifiable {
    case system
    case light
    case paper
    case dark

    public var id: String { rawValue }

    /// The 3 curated studio surfaces shown in `StudioAppearancePopover`.
    public static let studioSwatches: [ReaderAppearance] = [.light, .paper, .dark]

    public var displayName: String {
        switch self {
        case .system: return "自动"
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

    /// Cycles directly through the 3 tactile studio surfaces (`柔白 -> 暖纸 -> 墨夜 -> 柔白`).
    public mutating func cycle() {
        switch self {
        case .system, .light: self = .paper
        case .paper: self = .dark
        case .dark: self = .light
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
        case .light: return "柔白"
        case .paper: return "暖纸"
        case .dark: return "墨夜"
        }
    }

    public var shortName: String { displayName }

    public var iconName: String {
        switch self {
        case .light: return "sun.max"
        case .paper: return "book.pages"
        case .dark: return "moon.stars"
        }
    }

    public var appearance: ReaderAppearance {
        switch self {
        case .light: return .light
        case .paper: return .paper
        case .dark: return .dark
        }
    }

    public var preferredColorScheme: ColorScheme {
        self == .dark ? .dark : .light
    }

    public var isDark: Bool {
        self == .dark
    }

    public var isPaper: Bool {
        self == .paper
    }
}

/// Unified 3-step typography scale shared across Reader & Studio controls (`小 / 标准 / 大`).
public enum ReaderFontScale: String, CaseIterable, Codable, Sendable, Identifiable {
    case compact
    case standard
    case large

    public var id: String { rawValue }

    /// Gracefully decodes legacy persisted values (e.g. `"comfortable"` -> `.standard`).
    public static func fromStored(_ raw: String) -> ReaderFontScale {
        switch raw {
        case "compact": return .compact
        case "large": return .large
        default: return .standard
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "standard"
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .compact: return "小"
        case .standard: return "标准"
        case .large: return "大"
        }
    }

    public var bodyPointSize: CGFloat {
        switch self {
        case .compact: return 15.5
        case .standard: return 17.5
        case .large: return 19.5
        }
    }

    public var codePointSize: CGFloat {
        switch self {
        case .compact: return 13.5
        case .standard: return 14.5
        case .large: return 16.0
        }
    }

    public var lineSpacing: CGFloat {
        switch self {
        case .compact: return 6.0
        case .standard: return 7.5
        case .large: return 9.5
        }
    }

    public var scaleFactor: CGFloat {
        bodyPointSize / 17.5
    }

    public var canStepDown: Bool {
        self != .compact
    }

    public var canStepUp: Bool {
        self != .large
    }

    public func steppedDown() -> ReaderFontScale {
        switch self {
        case .compact: return .compact
        case .standard: return .compact
        case .large: return .standard
        }
    }

    public func steppedUp() -> ReaderFontScale {
        switch self {
        case .compact: return .standard
        case .standard: return .large
        case .large: return .large
        }
    }
}

// MARK: - Metal Shader Color Payload

/// Precomputed sRGB float4 payload passed directly into `StudioShaders.metal` uniforms (zero runtime UIKit conversion).
public struct StudioRGBA: Sendable, Equatable, Hashable {
    public let r: Float
    public let g: Float
    public let b: Float
    public let a: Float

    public init(r: Float, g: Float, b: Float, a: Float = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32, alpha: Float = 1.0) {
        self.r = Float((hex >> 16) & 0xFF) / 255.0
        self.g = Float((hex >> 8) & 0xFF) / 255.0
        self.b = Float(hex & 0xFF) / 255.0
        self.a = alpha
    }
}

// MARK: - Swiss-Japanese Mathematical Atelier Palette
// Strictly 3 disciplined chromatic roles across the entire app:
//   1. Indigo-Ultramarine (Primary focus, structure, functor/monad spine)
//   2. Sculptural Vermilion (Active redexes, pitfalls, anti-patterns)
//   3. Botanical Jade (Verified derivations, subclasses, idiomatic patterns)

public struct EditorialPalette: Sendable, Equatable {
    public let theme: ReaderTheme
    public let isHighContrast: Bool

    // Architectural tonal surfaces
    public let canvas: Color               // Primary reading / workspace canvas
    public let sidebarBackground: Color    // Native NavigationSplitView sidebar surface
    public let folio: Color                // Sculpted surface plate (cards, hero plates, inspector wells)
    public let elevatedSurface: Color      // Elevated floating surface / popover
    public let linen: Color                // Inset tonal well (chips, progress tracks, muted badges)

    // Typography inks
    public let ink: Color
    public let secondaryInk: Color
    public let mutedInk: Color

    // Role 1: Indigo-Ultramarine primary accent
    public let accent: Color
    public let accentDeep: Color
    public let accentTint: Color
    public let accentForeground: Color

    // Role 2: Sculptural Vermilion (active redexes, pitfalls, anti-patterns)
    public let vermilion: Color
    public let vermilionTint: Color

    // Role 3: Botanical Jade (verified proofs, subclasses, idiomatic Haskell)
    public let jade: Color
    public let jadeTint: Color

    // Tonal code well
    public let codeWell: Color
    public let codeHeader: Color
    public let codeInk: Color
    public let codeMuted: Color
    public let codeAccent: Color

    // Inline code span tokens (used by EditorialInlineText)
    public let inlineCodeInk: Color
    public let inlineCodeBackground: Color

    // Semantic signals unified strictly to Vermilion & Botanical Jade
    public let warn: Color
    public let warnTint: Color
    public let fault: Color
    public let faultTint: Color
    public let verified: Color
    public let verifiedTint: Color

    // Delicate 0.5pt architectural hairlines & structural rules
    public let hairline: Color
    public let structuralRule: Color

    // Precomputed GPU shader color uniforms
    public let accentRGBA: StudioRGBA
    public let vermilionRGBA: StudioRGBA
    public let jadeRGBA: StudioRGBA
    public let canvasRGBA: StudioRGBA

    public var isDark: Bool {
        theme == .dark
    }

    public var isPaper: Bool {
        theme == .paper
    }

    /// Stable lightweight key for off-main-thread text & layout caches.
    public var cacheKey: String {
        "\(theme.rawValue)-\(isHighContrast ? "hc" : "std")"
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
            // Warm Studio Alabaster (#F7F6F2) + Indigo-Ultramarine (#2B4ACB) + Vermilion (#D95338) + Botanical Jade (#1D8A6B)
            let accentHex: UInt32 = highContrast ? 0x1D38AD : 0x2B4ACB
            let vermilionHex: UInt32 = highContrast ? 0xB33A22 : 0xD95338
            let jadeHex: UInt32 = highContrast ? 0x126B52 : 0x1D8A6B
            let canvasHex: UInt32 = 0xF7F6F2

            return EditorialPalette(
                theme: .light,
                isHighContrast: highContrast,
                canvas: Color(hex: canvasHex),
                sidebarBackground: Color(hex: 0xEFECE5),
                folio: Color(hex: 0xFFFFFF),
                elevatedSurface: Color(hex: 0xFFFFFF),
                linen: Color(hex: 0xEAE6DD),
                ink: Color(hex: 0x16171A),
                secondaryInk: highContrast ? Color(hex: 0x2D3037) : Color(hex: 0x4A4E57),
                mutedInk: highContrast ? Color(hex: 0x4A4E57) : Color(hex: 0x7A7E88),
                accent: Color(hex: accentHex),
                accentDeep: Color(hex: 0x1E369E),
                accentTint: Color(hex: accentHex, alpha: highContrast ? 0.16 : 0.10),
                accentForeground: Color(hex: 0xFFFFFF),
                vermilion: Color(hex: vermilionHex),
                vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.16 : 0.095),
                jade: Color(hex: jadeHex),
                jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.16 : 0.095),
                codeWell: Color(hex: 0xF0EDE5),
                codeHeader: Color(hex: 0xE7E3D9),
                codeInk: Color(hex: 0x16171A),
                codeMuted: highContrast ? Color(hex: 0x454852) : Color(hex: 0x6A6E78),
                codeAccent: Color(hex: accentHex),
                inlineCodeInk: highContrast ? Color(hex: 0x193299) : Color(hex: 0x2440B3),
                inlineCodeBackground: Color(hex: accentHex, alpha: highContrast ? 0.14 : 0.08),
                warn: Color(hex: vermilionHex),
                warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.15 : 0.085),
                fault: Color(hex: vermilionHex),
                faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.16 : 0.095),
                verified: Color(hex: jadeHex),
                verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.16 : 0.095),
                hairline: Color(hex: 0x16171A, alpha: highContrast ? 0.24 : 0.085),
                structuralRule: Color(hex: 0x16171A, alpha: highContrast ? 0.42 : 0.17),
                accentRGBA: StudioRGBA(hex: accentHex),
                vermilionRGBA: StudioRGBA(hex: vermilionHex),
                jadeRGBA: StudioRGBA(hex: jadeHex),
                canvasRGBA: StudioRGBA(hex: canvasHex)
            )

        case .paper:
            // Tactile Archival Paper (#F4EFE6) + Deep Paper Indigo (#3B53B0) + Terracotta Vermilion (#C84A31) + Botanical Jade (#1D7E62)
            let accentHex: UInt32 = highContrast ? 0x293E96 : 0x3B53B0
            let vermilionHex: UInt32 = highContrast ? 0xA3351F : 0xC84A31
            let jadeHex: UInt32 = highContrast ? 0x13604A : 0x1D7E62
            let canvasHex: UInt32 = 0xF4EFE6

            return EditorialPalette(
                theme: .paper,
                isHighContrast: highContrast,
                canvas: Color(hex: canvasHex),
                sidebarBackground: Color(hex: 0xEBE4D7),
                folio: Color(hex: 0xFAF7F0),
                elevatedSurface: Color(hex: 0xFCF9F3),
                linen: Color(hex: 0xE5DDD0),
                ink: Color(hex: 0x221D16),
                secondaryInk: highContrast ? Color(hex: 0x393126) : Color(hex: 0x564D40),
                mutedInk: highContrast ? Color(hex: 0x564D40) : Color(hex: 0x857A6A),
                accent: Color(hex: accentHex),
                accentDeep: Color(hex: 0x2A3D8C),
                accentTint: Color(hex: accentHex, alpha: highContrast ? 0.16 : 0.105),
                accentForeground: Color(hex: 0xFCF9F3),
                vermilion: Color(hex: vermilionHex),
                vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.16 : 0.095),
                jade: Color(hex: jadeHex),
                jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.16 : 0.095),
                codeWell: Color(hex: 0xECE5D8),
                codeHeader: Color(hex: 0xE3DACB),
                codeInk: Color(hex: 0x221D16),
                codeMuted: highContrast ? Color(hex: 0x4A4236) : Color(hex: 0x73695A),
                codeAccent: Color(hex: accentHex),
                inlineCodeInk: highContrast ? Color(hex: 0x233687) : Color(hex: 0x31479E),
                inlineCodeBackground: Color(hex: accentHex, alpha: highContrast ? 0.14 : 0.085),
                warn: Color(hex: vermilionHex),
                warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.15 : 0.085),
                fault: Color(hex: vermilionHex),
                faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.16 : 0.095),
                verified: Color(hex: jadeHex),
                verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.16 : 0.095),
                hairline: Color(hex: 0x221D16, alpha: highContrast ? 0.25 : 0.095),
                structuralRule: Color(hex: 0x221D16, alpha: highContrast ? 0.44 : 0.19),
                accentRGBA: StudioRGBA(hex: accentHex),
                vermilionRGBA: StudioRGBA(hex: vermilionHex),
                jadeRGBA: StudioRGBA(hex: jadeHex),
                canvasRGBA: StudioRGBA(hex: canvasHex)
            )

        case .dark:
            // Deep Architectural Obsidian (#111215) + Luminous Indigo (#7A9BFF) + Vermilion Glow (#F0785E) + Botanical Jade (#47C49F)
            let accentHex: UInt32 = highContrast ? 0x96B2FF : 0x7A9BFF
            let vermilionHex: UInt32 = highContrast ? 0xFF9680 : 0xF0785E
            let jadeHex: UInt32 = highContrast ? 0x6BDDBB : 0x47C49F
            let canvasHex: UInt32 = 0x111215

            return EditorialPalette(
                theme: .dark,
                isHighContrast: highContrast,
                canvas: Color(hex: canvasHex),
                sidebarBackground: Color(hex: 0x16181D),
                folio: Color(hex: 0x191B22),
                elevatedSurface: Color(hex: 0x20232C),
                linen: Color(hex: 0x262A35),
                ink: Color(hex: 0xF2F3F7),
                secondaryInk: highContrast ? Color(hex: 0xCED3DF) : Color(hex: 0xA6ACBA),
                mutedInk: highContrast ? Color(hex: 0xA2A8B8) : Color(hex: 0x777E8E),
                accent: Color(hex: accentHex),
                accentDeep: Color(hex: 0x5B7FE6),
                accentTint: Color(hex: accentHex, alpha: highContrast ? 0.25 : 0.16),
                accentForeground: Color(hex: 0x0E1015),
                vermilion: Color(hex: vermilionHex),
                vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.22 : 0.145),
                jade: Color(hex: jadeHex),
                jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.22 : 0.145),
                codeWell: Color(hex: 0x16181F),
                codeHeader: Color(hex: 0x1D202A),
                codeInk: Color(hex: 0xECEEF4),
                codeMuted: highContrast ? Color(hex: 0xB5BCCB) : Color(hex: 0x8990A2),
                codeAccent: Color(hex: accentHex),
                inlineCodeInk: highContrast ? Color(hex: 0xACC3FF) : Color(hex: 0x94B0FF),
                inlineCodeBackground: Color(hex: accentHex, alpha: highContrast ? 0.22 : 0.145),
                warn: Color(hex: vermilionHex),
                warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.21 : 0.135),
                fault: Color(hex: vermilionHex),
                faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.22 : 0.145),
                verified: Color(hex: jadeHex),
                verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.22 : 0.145),
                hairline: Color(hex: 0xF2F3F7, alpha: highContrast ? 0.26 : 0.095),
                structuralRule: Color(hex: 0xF2F3F7, alpha: highContrast ? 0.44 : 0.19),
                accentRGBA: StudioRGBA(hex: accentHex),
                vermilionRGBA: StudioRGBA(hex: vermilionHex),
                jadeRGBA: StudioRGBA(hex: jadeHex),
                canvasRGBA: StudioRGBA(hex: canvasHex)
            )
        }
    }
}

// MARK: - Color Hex & RGBA Helpers

public extension Color {
    /// Initializes a `Color` from a hex string such as `#F4EFE6`, `2B4ACB`, or `#2B4ACBAA`.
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

    /// Converts a `Color` into sRGB `StudioRGBA` for Metal shader uniforms.
    var studioRGBA: StudioRGBA {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            return StudioRGBA(r: Float(r), g: Float(g), b: Float(b), a: Float(a))
        }
        var white: CGFloat = 0.5
        if uiColor.getWhite(&white, alpha: &a) {
            return StudioRGBA(r: Float(white), g: Float(white), b: Float(white), a: Float(a))
        }
        return StudioRGBA(r: 0.17, g: 0.29, b: 0.80, a: 1.0)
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

    /// Fluid editorial spring for panels, cards, Metal spotlight glides, and graph focus transitions.
    public static let smooth: Animation = .spring(response: 0.38, dampingFraction: 0.86)

    /// Physical 3D flip spring for tactile flashcards.
    public static let flip: Animation = .spring(response: 0.46, dampingFraction: 0.82)

    /// Subtle fast ease for press feedback and micro-toggles.
    public static let quick: Animation = .easeOut(duration: 0.15)

    /// Returns `animation` unless Reduce Motion is enabled.
    public static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

// MARK: - Curated Monograph Typography (Dynamic Type Semantic Fonts)

public enum EditorialFonts {
    /// Sculptural oversized numeral for monograph chapter openers & pattern indices.
    public static var monographNumeral: Font {
        .system(size: 72, weight: .light, design: .serif).monospacedDigit()
    }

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

    // MARK: Curated Reader Typography Helpers (Single Harmonious Pairing)

    public static func readerTitle(scale: ReaderFontScale, useSerif: Bool = true) -> Font {
        .system(size: round(34 * scale.scaleFactor), weight: .semibold, design: useSerif ? .serif : .default)
    }

    public static func readerHeading(scale: ReaderFontScale, useSerif: Bool = true) -> Font {
        .system(size: round(22 * scale.scaleFactor), weight: .semibold, design: useSerif ? .serif : .default)
    }

    public static func readerLead(scale: ReaderFontScale, useSerif: Bool = false) -> Font {
        .system(size: round(18.5 * scale.scaleFactor), weight: .regular, design: useSerif ? .serif : .default)
    }

    public static func readerBody(scale: ReaderFontScale, useSerif: Bool = false) -> Font {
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
    /// Focused monograph reading measure (~66ch).
    public static let proseFocusedWidth: CGFloat = 680

    /// Spacious reading measure (~74ch).
    public static let proseSpaciousWidth: CGFloat = 740

    /// Default reading measure.
    public static let proseMaxWidth: CGFloat = 710

    /// Breakout plate maximum width for reduction steppers and wide contrasts.
    public static let breakoutMaxWidth: CGFloat = 940

    /// Automatically adapts the reading measure to viewport width (eliminates manual width switches).
    public static func adaptiveReadingWidth(for viewportWidth: CGFloat) -> CGFloat {
        if viewportWidth >= 1040 {
            return 740
        } else if viewportWidth >= 820 {
            return 700
        } else {
            return min(max(viewportWidth - 48, 320), 660)
        }
    }

    /// Unified native NavigationSplitView sidebar ideal width across all 6 modules.
    public static let sidebarMinWidth: CGFloat = 272
    public static let sidebarIdealWidth: CGFloat = 296
    public static let sidebarMaxWidth: CGFloat = 340

    /// Corner radius for sculptural plates and code wells.
    public static let plateCornerRadius: CGFloat = 14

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
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 8 : 10)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.accentDeep : palette.accent)
            )
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.975 : 1.0)
            .contentShape(Capsule())
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Tonal architectural secondary button (clean tactile capsule without heavy web borders).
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
                return tint.opacity(configuration.isPressed ? 0.19 : 0.11)
            }
            return configuration.isPressed ? palette.linen : palette.folio
        }()

        return configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, compact ? 12 : 16)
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
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.975 : 1.0)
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
