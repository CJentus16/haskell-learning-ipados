import SwiftUI
import UIKit

// MARK: - Studio Appearance & Resolved Theme

/// User-selected appearance preference persisted in `AppStateStore`.
/// Strictly 2 curated studio surfaces (`柔白` alabaster & `墨夜` obsidian) with graceful legacy migration.
public enum ReaderAppearance: String, CaseIterable, Codable, Sendable, Identifiable {
    case light
    case dark

    public var id: String { rawValue }

    /// The 2 curated studio surfaces shown in `StudioAppearancePopover`.
    public static let studioSwatches: [ReaderAppearance] = [.light, .dark]

    /// Gracefully decodes/migrates any legacy persisted value (`"paper"`, `"system"`, `"ink"`, etc.).
    public static func fromStored(_ raw: String) -> ReaderAppearance {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "dark", "ink":
            return .dark
        default:
            return .light
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "light"
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .light: return "柔白"
        case .dark: return "墨夜"
        }
    }

    public var shortName: String { displayName }

    public var iconName: String {
        switch self {
        case .light: return "sun.max"
        case .dark: return "moon.stars"
        }
    }

    /// Explicit `ColorScheme` override for the selected studio surface.
    public var preferredColorScheme: ColorScheme {
        self == .dark ? .dark : .light
    }

    /// Concrete resolved `ReaderTheme`.
    public var theme: ReaderTheme {
        self == .dark ? .dark : .light
    }

    /// Resolves this preference into a concrete `ReaderTheme`.
    public func resolvedTheme(for _: ColorScheme = .light) -> ReaderTheme {
        theme
    }

    /// Toggles directly between the 2 curated studio surfaces (`柔白 <-> 墨夜`).
    public mutating func cycle() {
        self = (self == .dark) ? .light : .dark
    }
}

/// Concrete resolved surface theme used by `EditorialPalette`.
public enum ReaderTheme: String, CaseIterable, Codable, Sendable, Identifiable {
    case light
    case dark

    public var id: String { rawValue }

    public static func fromStored(_ raw: String) -> ReaderTheme {
        ReaderAppearance.fromStored(raw).theme
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "light"
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .light: return "柔白"
        case .dark: return "墨夜"
        }
    }

    public var shortName: String { displayName }

    public var iconName: String {
        switch self {
        case .light: return "sun.max"
        case .dark: return "moon.stars"
        }
    }

    public var appearance: ReaderAppearance {
        switch self {
        case .light: return .light
        case .dark: return .dark
        }
    }

    public var preferredColorScheme: ColorScheme {
        self == .dark ? .dark : .light
    }

    public var isDark: Bool {
        self == .dark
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
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "compact", "small": return .compact
        case "large", "big": return .large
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
        case .compact: return 7.5
        case .standard: return 9.5
        case .large: return 11.5
        }
    }

    /// Calibrated global typography multiplier shared across all 6 studio modules (`小 / 标准 / 大`).
    public var scaleMultiplier: CGFloat {
        switch self {
        case .compact: return 0.88
        case .standard: return 1.00
        case .large: return 1.15
        }
    }

    /// Calibrated monospace / code typography multiplier (`小 / 标准 / 大`).
    public var codeScaleMultiplier: CGFloat {
        switch self {
        case .compact: return 0.90
        case .standard: return 1.00
        case .large: return 1.12
        }
    }

    /// Scales a base UI/prose point size and aligns to crisp 0.5pt Retina increments.
    public func scaledPoints(_ baseSize: CGFloat) -> CGFloat {
        (baseSize * scaleMultiplier * 2.0).rounded() / 2.0
    }

    /// Scales a base monospace/code point size and aligns to crisp 0.5pt Retina increments.
    public func scaledCodePoints(_ baseSize: CGFloat) -> CGFloat {
        (baseSize * codeScaleMultiplier * 2.0).rounded() / 2.0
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

    /// Stable lightweight key for off-main-thread text & layout caches.
    public var cacheKey: String {
        "\(theme.rawValue)-\(isHighContrast ? "hc" : "std")"
    }

    // Precomputed static palettes (zero repeated hex parsing inside SwiftUI `body`)
    public static let light = EditorialPalette.build(.light, highContrast: false)
    public static let lightHighContrast = EditorialPalette.build(.light, highContrast: true)
    public static let dark = EditorialPalette.build(.dark, highContrast: false)
    public static let darkHighContrast = EditorialPalette.build(.dark, highContrast: true)

    public static func forTheme(_ theme: ReaderTheme, highContrast: Bool = false) -> EditorialPalette {
        switch (theme, highContrast) {
        case (.light, false): return .light
        case (.light, true): return .lightHighContrast
        case (.dark, false): return .dark
        case (.dark, true): return .darkHighContrast
        }
    }

    public static func forAppearance(
        _ appearance: ReaderAppearance,
        systemScheme: ColorScheme = .light,
        highContrast: Bool = false
    ) -> EditorialPalette {
        forTheme(appearance.resolvedTheme(for: systemScheme), highContrast: highContrast)
    }

    private static func build(_ theme: ReaderTheme, highContrast: Bool) -> EditorialPalette {
        switch theme {
        case .light:
            // Museum Editorial Alabaster (#FAF9F6) + Indigo-Ultramarine (#2643B8) + Sculptural Vermilion (#B93B22) + Botanical Jade (#137356)
            // Every primary, secondary, muted, badge, inline-code & syntax token is mathematically verified >= 4.5:1 WCAG AA.
            let accentHex: UInt32 = highContrast ? 0x1A339E : 0x2643B8
            let vermilionHex: UInt32 = highContrast ? 0x992D18 : 0xB93B22
            let jadeHex: UInt32 = highContrast ? 0x0C5B42 : 0x137356
            let canvasHex: UInt32 = 0xFAF9F6

            return EditorialPalette(
                theme: .light,
                isHighContrast: highContrast,
                canvas: Color(hex: canvasHex),
                sidebarBackground: Color(hex: 0xF2F0EA),
                folio: Color(hex: 0xFFFFFF),
                elevatedSurface: Color(hex: 0xFFFFFF),
                linen: Color(hex: 0xECE9E1),
                ink: Color(hex: 0x15171C),
                secondaryInk: highContrast ? Color(hex: 0x2A2D36) : Color(hex: 0x454954),
                mutedInk: highContrast ? Color(hex: 0x454954) : Color(hex: 0x5E636E),
                accent: Color(hex: accentHex),
                accentDeep: Color(hex: 0x1B3394),
                accentTint: Color(hex: accentHex, alpha: highContrast ? 0.15 : 0.095),
                accentForeground: Color(hex: 0xFFFFFF),
                vermilion: Color(hex: vermilionHex),
                vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.145 : 0.088),
                jade: Color(hex: jadeHex),
                jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.145 : 0.088),
                codeWell: Color(hex: 0xF2EFE8),
                codeHeader: Color(hex: 0xEAE6DC),
                codeInk: Color(hex: 0x15171C),
                codeMuted: highContrast ? Color(hex: 0x3E434E) : Color(hex: 0x5A5F6B),
                codeAccent: Color(hex: accentHex),
                // Serene museum-press inline code: warm stone-neutral wash (~6.8%) + crisp deep slate-indigo ink
                inlineCodeInk: highContrast ? Color(hex: 0x1A294E) : Color(hex: 0x26365E),
                inlineCodeBackground: Color(hex: 0x22201B, alpha: highContrast ? 0.11 : 0.068),
                warn: Color(hex: vermilionHex),
                warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.14 : 0.082),
                fault: Color(hex: vermilionHex),
                faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.145 : 0.088),
                verified: Color(hex: jadeHex),
                verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.145 : 0.088),
                hairline: Color(hex: 0x15171C, alpha: highContrast ? 0.26 : 0.095),
                structuralRule: Color(hex: 0x15171C, alpha: highContrast ? 0.44 : 0.19),
                accentRGBA: StudioRGBA(hex: accentHex),
                vermilionRGBA: StudioRGBA(hex: vermilionHex),
                jadeRGBA: StudioRGBA(hex: jadeHex),
                canvasRGBA: StudioRGBA(hex: canvasHex)
            )

        case .dark:
            // Deep Architectural Obsidian Sumi-Ink (#0D0F13) + Luminous Indigo (#82A2FF) + Vermilion Glow (#F5836B) + Botanical Jade (#4CCBA4)
            // Every primary, secondary, muted, badge, inline-code & syntax token is mathematically verified >= 4.5:1 WCAG AA.
            let accentHex: UInt32 = highContrast ? 0x9EB8FF : 0x82A2FF
            let vermilionHex: UInt32 = highContrast ? 0xFF9E8A : 0xF5836B
            let jadeHex: UInt32 = highContrast ? 0x70E0BE : 0x4CCBA4
            let canvasHex: UInt32 = 0x0D0F13

            return EditorialPalette(
                theme: .dark,
                isHighContrast: highContrast,
                canvas: Color(hex: canvasHex),
                sidebarBackground: Color(hex: 0x13161C),
                folio: Color(hex: 0x161921),
                elevatedSurface: Color(hex: 0x1C2029),
                linen: Color(hex: 0x222733),
                ink: Color(hex: 0xF2F3F5),
                secondaryInk: highContrast ? Color(hex: 0xD4D9E4) : Color(hex: 0xB2B8C6),
                mutedInk: highContrast ? Color(hex: 0xB2B8C6) : Color(hex: 0x8F97A8),
                accent: Color(hex: accentHex),
                accentDeep: Color(hex: 0x6588F0),
                accentTint: Color(hex: accentHex, alpha: highContrast ? 0.24 : 0.155),
                accentForeground: Color(hex: 0x0B0D12),
                vermilion: Color(hex: vermilionHex),
                vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.22 : 0.145),
                jade: Color(hex: jadeHex),
                jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.22 : 0.145),
                codeWell: Color(hex: 0x13161D),
                codeHeader: Color(hex: 0x1A1E27),
                codeInk: Color(hex: 0xEEF0F5),
                codeMuted: highContrast ? Color(hex: 0xB9C0D0) : Color(hex: 0x949CAD),
                codeAccent: Color(hex: accentHex),
                // Serene obsidian-press inline code: alabaster mist (~8%) + pearlescent slate-indigo ink
                inlineCodeInk: highContrast ? Color(hex: 0xDDE6FA) : Color(hex: 0xCBD6EE),
                inlineCodeBackground: Color(hex: 0xF2F3F5, alpha: highContrast ? 0.14 : 0.08),
                warn: Color(hex: vermilionHex),
                warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.21 : 0.135),
                fault: Color(hex: vermilionHex),
                faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.22 : 0.145),
                verified: Color(hex: jadeHex),
                verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.22 : 0.145),
                hairline: Color(hex: 0xF2F3F5, alpha: highContrast ? 0.28 : 0.11),
                structuralRule: Color(hex: 0xF2F3F5, alpha: highContrast ? 0.46 : 0.22),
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

private struct StudioFontScaleKey: EnvironmentKey {
    static let defaultValue: ReaderFontScale = .standard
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

    /// Global app-wide typography scale (`小 / 标准 / 大`) injected at root and observed by every module.
    var studioFontScale: ReaderFontScale {
        get { self[StudioFontScaleKey.self] }
        set { self[StudioFontScaleKey.self] = newValue }
    }
}

public extension View {
    func editorialPalette(_ palette: EditorialPalette) -> some View {
        environment(\.editorialPalette, palette)
    }

    func workspaceActive(_ active: Bool) -> some View {
        environment(\.isWorkspaceActive, active)
    }

    func studioFontScale(_ scale: ReaderFontScale) -> some View {
        environment(\.studioFontScale, scale)
    }
}

// MARK: - Calibrated Native iPadOS Motion Curves

public enum EditorialMotion {
    /// Crisp spring for selection highlights, tabs, chips, and step transitions.
    public static let snappy: Animation = .spring(response: 0.28, dampingFraction: 0.86)

    /// Fluid editorial spring for panels, cards, Metal spotlight glides, and graph focus transitions.
    public static let smooth: Animation = .spring(response: 0.38, dampingFraction: 0.86)

    /// Silky, weighted spring choreography tuned specifically for collapsible disclosures, hints, and media drawers.
    public static let disclosure: Animation = .spring(response: 0.42, dampingFraction: 0.86)

    /// Physical 3D flip spring for tactile flashcards.
    public static let flip: Animation = .spring(response: 0.46, dampingFraction: 0.82)

    /// Subtle fast ease for press feedback and micro-toggles.
    public static let quick: Animation = .easeOut(duration: 0.15)

    /// Weighted tactile spring tuned for Raycast-style bottom HUD toasts.
    public static let hud: Animation = .spring(response: 0.26, dampingFraction: 0.88)

    /// Gentle horizontal spring curve paired with `EditorialShakeEffect`.
    public static let gentleShake: Animation = .spring(response: 0.34, dampingFraction: 0.42)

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

    // MARK: Global Scaled Studio Typography Helpers

    public static func scaled(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        scale: ReaderFontScale
    ) -> Font {
        .system(size: scale.scaledPoints(baseSize), weight: weight, design: design)
    }

    public static func scaledCode(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        scale: ReaderFontScale
    ) -> Font {
        .system(size: scale.scaledCodePoints(baseSize), weight: weight, design: .monospaced)
    }

    public static func scaledTitle(_ scale: ReaderFontScale, design: Font.Design = .serif) -> Font {
        scaled(28, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledHeading(_ scale: ReaderFontScale, design: Font.Design = .serif) -> Font {
        scaled(22, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledSubhead(_ scale: ReaderFontScale, design: Font.Design = .default) -> Font {
        scaled(18.5, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledCardTitle(_ scale: ReaderFontScale) -> Font {
        scaled(16.5, weight: .semibold, design: .default, scale: scale)
    }

    public static func scaledLead(_ scale: ReaderFontScale) -> Font {
        scaled(18.5, weight: .regular, design: .default, scale: scale)
    }

    public static func scaledBody(_ scale: ReaderFontScale) -> Font {
        scaled(16.5, weight: .regular, design: .default, scale: scale)
    }

    public static func scaledCaption(_ scale: ReaderFontScale) -> Font {
        scaled(14.5, weight: .regular, design: .default, scale: scale)
    }

    public static func scaledFootnote(_ scale: ReaderFontScale) -> Font {
        scaled(13, weight: .regular, design: .default, scale: scale)
    }

    public static func scaledCodeBody(_ scale: ReaderFontScale) -> Font {
        scaledCode(14.5, weight: .regular, scale: scale)
    }

    public static func scaledCodeInline(_ scale: ReaderFontScale) -> Font {
        scaledCode(14, weight: .regular, scale: scale)
    }

    public static func scaledCodeCaption(_ scale: ReaderFontScale) -> Font {
        scaledCode(12.5, weight: .regular, scale: scale)
    }

    /// Maps standard static `EditorialFonts` / SwiftUI text-style tokens to their `studioFontScale`-aware
    /// equivalents while leaving already-scaled custom fonts untouched (prevents double-scaling).
    public static func resolveScaled(_ font: Font, scale: ReaderFontScale) -> Font {
        if font == displayTitle { return scaled(32, weight: .semibold, design: .serif, scale: scale) }
        if font == chapterTitle { return scaledTitle(scale) }
        if font == sectionHeading { return scaledHeading(scale) }
        if font == subheading { return scaledSubhead(scale) }
        if font == cardTitle { return scaledCardTitle(scale) }
        if font == leadProse { return scaledLead(scale) }
        if font == bodyProse || font == .body { return scaledBody(scale) }
        if font == captionProse || font == .subheadline { return scaledCaption(scale) }
        if font == footnote || font == .footnote { return scaledFootnote(scale) }
        if font == .headline { return scaledCardTitle(scale) }
        if font == .title3 { return scaledSubhead(scale) }
        if font == .title2 { return scaledHeading(scale) }
        if font == .title { return scaledTitle(scale) }
        if font == .caption { return scaled(12, weight: .regular, design: .default, scale: scale) }
        if font == .caption2 { return scaled(11, weight: .regular, design: .default, scale: scale) }
        if font == codeBody { return scaledCodeBody(scale) }
        if font == codeInline { return scaledCodeInline(scale) }
        if font == codeCaption { return scaledCodeCaption(scale) }
        return font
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
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Tonal architectural secondary button (clean tactile capsule with >=44pt hit area and zero layout-shifting press states).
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
                return tint.opacity(configuration.isPressed ? 0.20 : 0.11)
            }
            return configuration.isPressed ? palette.linen : palette.folio
        }()

        return configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, compact ? 13 : 16)
            .padding(.vertical, compact ? 8 : 10)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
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
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

public struct EditorialGhostButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.linen : Color.clear)
            )
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
