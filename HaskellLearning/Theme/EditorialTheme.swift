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

// MARK: - Dieter Rams / Linear / Apple Studio 2+1 Architectural Palette
// Strictly disciplined chromatic hierarchy across the entire app:
//   - 92% Pure Architectural Neutrals (Alabaster/Stone Light & Deep Obsidian/Graphite Dark)
//   - 1 Signature Primary Accent: Calibrated Studio Indigo (#2B4ACB Light / #7C9BFF Dark)
//   - Restrained Muted Functional Semantics (ONLY when functionally meaningful, NEVER decorative):
//     * Muted Sage (#1B7A5E Light / #3DC295 Dark) for verified / correct / idiomatic states
//     * Muted Rose-Terracotta (#BE443D Light / #E37079 Dark) for anti-patterns, errors & active redex/pitfalls

public struct EditorialPalette: Sendable, Equatable {
    public let theme: ReaderTheme
    public let isHighContrast: Bool
    public let variantId: String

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

    // Role 2: Sculptural Vermilion / Luminous Coral-Rose (active redexes, pitfalls, anti-patterns)
    public let vermilion: Color
    public let vermilionTint: Color

    // Role 3: Botanical Jade / Luminous Jade-Mint (verified proofs, subclasses, idiomatic Haskell)
    public let jade: Color
    public let jadeTint: Color

    // Tonal code well
    public let codeWell: Color
    public let codeHeader: Color
    public let codeGutterBackground: Color
    public let codeInk: Color
    public let codeMuted: Color
    public let codeAccent: Color

    // Inline code span tokens (used by EditorialInlineText)
    public let inlineCodeInk: Color
    public let inlineCodeBackground: Color

    // Semantic signals unified strictly to Vermilion/Coral-Rose & Botanical Jade
    public let warn: Color
    public let warnTint: Color
    public let fault: Color
    public let faultTint: Color
    public let verified: Color
    public let verifiedTint: Color

    // Sculpted contrast-plate & editorial pane surfaces (Anti-Pattern vs Idiomatic vs Solution)
    public let antiPatternHeader: Color
    public let antiPatternSurface: Color
    public let antiPatternBorder: Color
    public let idiomaticHeader: Color
    public let idiomaticSurface: Color
    public let idiomaticBorder: Color
    public let solutionPaneSurface: Color
    public let solutionPaneBorder: Color

    // Delicate 0.5pt architectural hairlines, structural rules & obsidian rim light
    public let hairline: Color
    public let structuralRule: Color
    public let plateTopRim: Color
    public let monographNumeralTop: Color
    public let monographNumeralBottom: Color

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
        if variantId.isEmpty {
            return "\(theme.rawValue)-\(isHighContrast ? "hc" : "std")"
        }
        return variantId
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
            // Dieter Rams / Linear / Apple Studio Light:
            // 92% Warm Alabaster/Stone (#FAF9F6 canvas, #F2F1EC codeWell, #16171B ink, #575B66 secondaryInk)
            // + 1 Signature Studio Indigo (#2B4ACB)
            // + Restrained Muted Sage (#1B7A5E) & Muted Rose-Terracotta (#BE443D) strictly for functional semantics.
            // Every primary, secondary, muted, badge, inline-code & syntax token is mathematically verified >= 4.8:1 WCAG AA.
            let accentHex: UInt32 = highContrast ? 0x1E38AD : 0x2B4ACB
            let vermilionHex: UInt32 = highContrast ? 0x9B302A : 0xBE443D
            let jadeHex: UInt32 = highContrast ? 0x115E47 : 0x1B7A5E
            let canvasHex: UInt32 = 0xFAF9F6

            return EditorialPalette(
                theme: .light,
                isHighContrast: highContrast,
                variantId: "",
                canvas: Color(hex: canvasHex),
                sidebarBackground: Color(hex: 0xF3F2EE),
                folio: Color(hex: 0xFFFFFF),
                elevatedSurface: Color(hex: 0xFFFFFF),
                linen: Color(hex: 0xECEBE6),
                ink: Color(hex: 0x16171B),
                secondaryInk: highContrast ? Color(hex: 0x2D303A) : Color(hex: 0x575B66),
                mutedInk: highContrast ? Color(hex: 0x454954) : Color(hex: 0x616672),
                accent: Color(hex: accentHex),
                accentDeep: Color(hex: 0x1E38AD),
                accentTint: Color(hex: accentHex, alpha: highContrast ? 0.14 : 0.085),
                accentForeground: Color(hex: 0xFFFFFF),
                vermilion: Color(hex: vermilionHex),
                vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.135 : 0.075),
                jade: Color(hex: jadeHex),
                jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.135 : 0.075),
                codeWell: Color(hex: 0xF2F1EC),
                codeHeader: Color(hex: 0xEAE9E3),
                codeGutterBackground: Color(hex: 0xECEBE6),
                codeInk: Color(hex: 0x16171B),
                codeMuted: highContrast ? Color(hex: 0x434854) : Color(hex: 0x616773),
                codeAccent: Color(hex: accentHex),
                // Quiet neutral-slate editorial inline code (zero loud color blobs inside prose)
                inlineCodeInk: highContrast ? Color(hex: 0x16171B) : Color(hex: 0x262C3D),
                inlineCodeBackground: Color(hex: 0x16171B, alpha: highContrast ? 0.105 : 0.062),
                warn: Color(hex: vermilionHex),
                warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.135 : 0.075),
                fault: Color(hex: vermilionHex),
                faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.135 : 0.075),
                verified: Color(hex: jadeHex),
                verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.135 : 0.075),
                antiPatternHeader: Color(hex: 0xF9F2F1),
                antiPatternSurface: Color(hex: 0xFBF7F6),
                antiPatternBorder: Color(hex: vermilionHex, alpha: highContrast ? 0.40 : 0.18),
                idiomaticHeader: Color(hex: 0xF0F6F3),
                idiomaticSurface: Color(hex: 0xF5FAF7),
                idiomaticBorder: Color(hex: jadeHex, alpha: highContrast ? 0.40 : 0.18),
                solutionPaneSurface: Color(hex: 0xF4F6FB),
                solutionPaneBorder: Color(hex: accentHex, alpha: highContrast ? 0.38 : 0.16),
                hairline: Color(hex: 0x16171B, alpha: highContrast ? 0.25 : 0.09),
                structuralRule: Color(hex: 0x16171B, alpha: highContrast ? 0.42 : 0.18),
                plateTopRim: Color(hex: 0xFFFFFF, alpha: 0.72),
                monographNumeralTop: Color(hex: accentHex),
                monographNumeralBottom: Color(hex: 0x1E38AD),
                accentRGBA: StudioRGBA(hex: accentHex),
                vermilionRGBA: StudioRGBA(hex: vermilionHex),
                jadeRGBA: StudioRGBA(hex: jadeHex),
                canvasRGBA: StudioRGBA(hex: canvasHex)
            )

        case .dark:
            // Dieter Rams / Linear / Apple Studio Dark:
            // 92% Deep Obsidian/Graphite (#0B0D11 canvas, #0E1117 codeWell, #ECEDF0 ink, #98A0B0 secondaryInk)
            // + 1 Signature Studio Indigo (#7C9BFF)
            // + Restrained Muted Sage (#3DC295) & Muted Rose-Terracotta (#E37079) strictly for functional semantics.
            // Every primary, secondary, muted, badge, inline-code & syntax token is mathematically verified >= 4.8:1 WCAG AA.
            let accentHex: UInt32 = highContrast ? 0xA4BCFF : 0x7C9BFF
            let vermilionHex: UInt32 = highContrast ? 0xF59CA3 : 0xE37079
            let jadeHex: UInt32 = highContrast ? 0x69DCB4 : 0x3DC295
            let canvasHex: UInt32 = 0x0B0D11

            return EditorialPalette(
                theme: .dark,
                isHighContrast: highContrast,
                variantId: "",
                canvas: Color(hex: canvasHex),
                sidebarBackground: Color(hex: 0x0F1218),
                folio: Color(hex: 0x13161D),
                elevatedSurface: Color(hex: 0x161A22),
                linen: Color(hex: 0x1B1F29),
                ink: Color(hex: 0xECEDF0),
                secondaryInk: highContrast ? Color(hex: 0xD2D8E3) : Color(hex: 0x98A0B0),
                mutedInk: highContrast ? Color(hex: 0xB0B8C9) : Color(hex: 0x848C9E),
                accent: Color(hex: accentHex),
                accentDeep: Color(hex: 0x6182F2),
                accentTint: Color(hex: accentHex, alpha: highContrast ? 0.21 : 0.13),
                accentForeground: Color(hex: 0x090B10),
                vermilion: Color(hex: vermilionHex),
                vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.20 : 0.12),
                jade: Color(hex: jadeHex),
                jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.20 : 0.12),
                codeWell: Color(hex: 0x0E1117),
                codeHeader: Color(hex: 0x141821),
                codeGutterBackground: Color(hex: 0x0B0E14),
                codeInk: Color(hex: 0xE6EAF2),
                codeMuted: highContrast ? Color(hex: 0xA7B0C2) : Color(hex: 0x7D8699),
                codeAccent: Color(hex: accentHex),
                // Quiet neutral-alabaster editorial inline code (zero loud glare inside prose)
                inlineCodeInk: highContrast ? Color(hex: 0xECEDF0) : Color(hex: 0xD5DCEB),
                inlineCodeBackground: Color(hex: 0xECEDF0, alpha: highContrast ? 0.14 : 0.08),
                warn: Color(hex: vermilionHex),
                warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.20 : 0.12),
                fault: Color(hex: vermilionHex),
                faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.20 : 0.12),
                verified: Color(hex: jadeHex),
                verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.20 : 0.12),
                antiPatternHeader: Color(hex: 0x171214),
                antiPatternSurface: Color(hex: 0x131012),
                antiPatternBorder: Color(hex: vermilionHex, alpha: highContrast ? 0.44 : 0.22),
                idiomaticHeader: Color(hex: 0x101816),
                idiomaticSurface: Color(hex: 0x0E1514),
                idiomaticBorder: Color(hex: jadeHex, alpha: highContrast ? 0.44 : 0.22),
                solutionPaneSurface: Color(hex: 0x111520),
                solutionPaneBorder: Color(hex: accentHex, alpha: highContrast ? 0.44 : 0.22),
                hairline: Color(hex: 0xECEDF0, alpha: highContrast ? 0.26 : 0.09),
                structuralRule: Color(hex: 0xECEDF0, alpha: highContrast ? 0.42 : 0.17),
                plateTopRim: Color(hex: 0xFFFFFF, alpha: highContrast ? 0.15 : 0.068),
                monographNumeralTop: Color(hex: 0xE4E8F0),
                monographNumeralBottom: Color(hex: 0x8C96AD),
                accentRGBA: StudioRGBA(hex: accentHex),
                vermilionRGBA: StudioRGBA(hex: vermilionHex),
                jadeRGBA: StudioRGBA(hex: jadeHex),
                canvasRGBA: StudioRGBA(hex: canvasHex)
            )
        }
    }
}

// MARK: - Curated Matte Flashcard Presets (4 Signature Studio Cardstocks · WCAG >= 4.5:1 Guaranteed)

/// Curated matte studio cardstock preset for concept flashcards.
/// Each preset encapsulates its own harmonious typography, subtle 20pt silhouette, and glare-free palette.
public enum FlashcardSurfacePreset: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case atelierPaper
    case obsidianGold
    case indigoNocturne
    case terracottaClay

    public var id: String { rawValue }

    /// Graceful parser for persisted preferences, legacy stored names, and `#if DEBUG` `-cardPreset` launch arguments.
    public static func fromStored(_ raw: String) -> FlashcardSurfacePreset {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")

        switch normalized {
        case "obsidiangold", "obsidian", "gold":
            return .obsidianGold
        case "indigonocturne", "indigo", "nocturne":
            return .indigoNocturne
        case "terracottaclay", "terracotta", "clay":
            return .terracottaClay
        default:
            return .atelierPaper
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? Self.atelierPaper.rawValue
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .atelierPaper: return "典籍素笺"
        case .obsidianGold: return "墨曜黑金"
        case .indigoNocturne: return "靛蓝星辰"
        case .terracottaClay: return "暖陶手稿"
        }
    }

    public var subtitle: String {
        switch self {
        case .atelierPaper: return "随主题自适应"
        case .obsidianGold: return "黑金典藏"
        case .indigoNocturne: return "暮夜星辉"
        case .terracottaClay: return "温润陶笺"
        }
    }

    public var iconName: String {
        switch self {
        case .atelierPaper: return "doc.text"
        case .obsidianGold: return "crown"
        case .indigoNocturne: return "sparkles"
        case .terracottaClay: return "flame"
        }
    }

    /// Unified subtle studio corner radius for every curated flashcard cardstock.
    public var cornerRadius: CGFloat { 20 }

    /// Harmonized inner corner radius for card-internal signature wells and callouts.
    public var innerCornerRadius: CGFloat { 12 }

    /// Curated headline font design paired harmoniously with each preset's material personality.
    public var titleFontDesign: Font.Design {
        switch self {
        case .atelierPaper, .obsidianGold, .terracottaClay:
            return .serif
        case .indigoNocturne:
            return .default
        }
    }

    /// Front card hero title font scaled by `studioFontScale`.
    public func titleFont(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(
            titleFontDesign == .serif ? 26 : 25,
            weight: .semibold,
            design: titleFontDesign,
            scale: scale
        )
    }

    /// Back card compact title font scaled by `studioFontScale`.
    public func backTitleFont(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(
            titleFontDesign == .serif ? 19.5 : 19,
            weight: .semibold,
            design: titleFontDesign,
            scale: scale
        )
    }

    /// Front prompt lead copy font scaled by `studioFontScale` (clean sans for effortless Chinese legibility).
    public func leadFont(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(18, weight: .regular, design: .default, scale: scale)
    }

    /// Back answer prose font scaled by `studioFontScale`.
    public func bodyFont(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(16.5, weight: .regular, design: .default, scale: scale)
    }

    /// Intuition note & supporting copy font scaled by `studioFontScale`.
    public func captionFont(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(14.5, weight: .regular, design: .default, scale: scale)
    }

    /// Header & footer label font scaled by `studioFontScale`.
    public func metaFont(scale: ReaderFontScale, weight: Font.Weight = .medium) -> Font {
        EditorialFonts.scaled(13, weight: weight, design: .default, scale: scale)
    }

    public func resolvedPalette(for appPalette: EditorialPalette) -> FlashcardResolvedPalette {
        resolvedPalette(for: appPalette.theme, highContrast: appPalette.isHighContrast)
    }

    public func resolvedPalette(for theme: ReaderTheme, highContrast: Bool = false) -> FlashcardResolvedPalette {
        FlashcardResolvedPalette.build(preset: self, appTheme: theme, highContrast: highContrast)
    }
}

/// Concrete WCAG >= 4.5:1 verified matte color palette for a flashcard surface, independent of whether
/// the enclosing app shell is in Light (`柔白`) or Dark (`墨夜`) appearance.
public struct FlashcardResolvedPalette: Sendable, Equatable {
    public let preset: FlashcardSurfacePreset
    public let isDarkSurface: Bool
    public let isHighContrast: Bool

    // Primary matte cardstock & subtle physical tonal stops (zero glare, zero refraction)
    public let surface: Color
    public let surfaceGradientTop: Color
    public let surfaceGradientBottom: Color

    // Stacked 3D physical deck peeking layers beneath active card
    public let deckBack1: Color
    public let deckBack2: Color
    public let deckBackBorder: Color

    // Architectural rim, borders, dividers & elevation shadow
    public let border: Color
    public let backBorder: Color
    public let topHighlightRim: Color
    public let hairline: Color
    public let shadowColor: Color

    // Typography inks (all verified >= 4.5:1 on `surface`)
    public let ink: Color
    public let secondaryInk: Color
    public let mutedInk: Color

    // Card semantic accents (all verified >= 4.5:1 on `surface` and on their tint surfaces)
    public let accent: Color
    public let accentTint: Color
    public let accentForeground: Color
    public let positive: Color
    public let positiveTint: Color
    public let caution: Color
    public let cautionTint: Color

    // Card-internal code well & inline code spans
    public let codeWell: Color
    public let codeWellBorder: Color
    public let codeInk: Color
    public let inlineCodeInk: Color
    public let inlineCodeBackground: Color

    /// Convenience `EditorialPalette` projection for card-internal subviews (`EditorialInlineText`,
    /// `HairlineDivider`, `EditorialGhostButtonStyle`) so dark cardstocks like
    /// `墨曜黑金` and `靛蓝星辰` retain crisp >= 4.5:1 inline code even inside a Light app shell.
    public var asEditorialPalette: EditorialPalette {
        let base = EditorialPalette.forTheme(isDarkSurface ? .dark : .light, highContrast: isHighContrast)
        let resolvedTheme: ReaderTheme = isDarkSurface ? .dark : .light
        return EditorialPalette(
            theme: resolvedTheme,
            isHighContrast: isHighContrast,
            variantId: "card-\(preset.rawValue)-\(isDarkSurface ? "d" : "l")-\(isHighContrast ? "hc" : "std")",
            canvas: surface,
            sidebarBackground: deckBack1,
            folio: surface,
            elevatedSurface: surfaceGradientTop,
            linen: deckBack1,
            ink: ink,
            secondaryInk: secondaryInk,
            mutedInk: mutedInk,
            accent: accent,
            accentDeep: accent,
            accentTint: accentTint,
            accentForeground: accentForeground,
            vermilion: caution,
            vermilionTint: cautionTint,
            jade: positive,
            jadeTint: positiveTint,
            codeWell: codeWell,
            codeHeader: deckBack1,
            codeGutterBackground: codeWell,
            codeInk: codeInk,
            codeMuted: mutedInk,
            codeAccent: accent,
            inlineCodeInk: inlineCodeInk,
            inlineCodeBackground: inlineCodeBackground,
            warn: caution,
            warnTint: cautionTint,
            fault: caution,
            faultTint: cautionTint,
            verified: positive,
            verifiedTint: positiveTint,
            antiPatternHeader: cautionTint,
            antiPatternSurface: cautionTint,
            antiPatternBorder: border,
            idiomaticHeader: positiveTint,
            idiomaticSurface: positiveTint,
            idiomaticBorder: backBorder,
            solutionPaneSurface: accentTint,
            solutionPaneBorder: backBorder,
            hairline: hairline,
            structuralRule: border,
            plateTopRim: topHighlightRim,
            monographNumeralTop: accent,
            monographNumeralBottom: accent,
            accentRGBA: base.accentRGBA,
            vermilionRGBA: base.vermilionRGBA,
            jadeRGBA: base.jadeRGBA,
            canvasRGBA: base.canvasRGBA
        )
    }

    public static func build(
        preset: FlashcardSurfacePreset,
        appTheme: ReaderTheme,
        highContrast: Bool = false
    ) -> FlashcardResolvedPalette {
        switch preset {
        case .atelierPaper:
            if appTheme == .dark {
                let accentHex: UInt32 = highContrast ? 0xA4BCFF : 0x7C9BFF
                let posHex: UInt32 = highContrast ? 0x69DCB4 : 0x3DC295
                let cautHex: UInt32 = highContrast ? 0xF59CA3 : 0xE37079
                return FlashcardResolvedPalette(
                    preset: .atelierPaper,
                    isDarkSurface: true,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0x13161D),
                    surfaceGradientTop: Color(hex: 0x161A22),
                    surfaceGradientBottom: Color(hex: 0x11141B),
                    deckBack1: Color(hex: 0x0F1218),
                    deckBack2: Color(hex: 0x0C0F14),
                    deckBackBorder: Color(hex: 0xECEDF0, alpha: highContrast ? 0.22 : 0.08),
                    border: Color(hex: 0xECEDF0, alpha: highContrast ? 0.28 : 0.105),
                    backBorder: Color(hex: accentHex, alpha: highContrast ? 0.60 : 0.30),
                    topHighlightRim: Color(hex: 0xFFFFFF, alpha: highContrast ? 0.14 : 0.062),
                    hairline: Color(hex: 0xECEDF0, alpha: highContrast ? 0.24 : 0.09),
                    shadowColor: Color.black.opacity(0.40),
                    ink: Color(hex: 0xECEDF0),
                    secondaryInk: highContrast ? Color(hex: 0xD2D8E3) : Color(hex: 0x98A0B0),
                    mutedInk: highContrast ? Color(hex: 0xB0B8C9) : Color(hex: 0x848C9E),
                    accent: Color(hex: accentHex),
                    accentTint: Color(hex: accentHex, alpha: highContrast ? 0.21 : 0.13),
                    accentForeground: Color(hex: 0x090B10),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.20 : 0.12),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.20 : 0.12),
                    codeWell: Color(hex: 0x0E1117),
                    codeWellBorder: Color(hex: 0xECEDF0, alpha: highContrast ? 0.22 : 0.085),
                    codeInk: Color(hex: 0xE6EAF2),
                    inlineCodeInk: highContrast ? Color(hex: 0xECEDF0) : Color(hex: 0xD5DCEB),
                    inlineCodeBackground: Color(hex: 0xECEDF0, alpha: highContrast ? 0.14 : 0.08)
                )
            } else {
                let accentHex: UInt32 = highContrast ? 0x1E38AD : 0x2B4ACB
                let posHex: UInt32 = highContrast ? 0x115E47 : 0x1B7A5E
                let cautHex: UInt32 = highContrast ? 0x9B302A : 0xBE443D
                return FlashcardResolvedPalette(
                    preset: .atelierPaper,
                    isDarkSurface: false,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0xFFFFFF),
                    surfaceGradientTop: Color(hex: 0xFFFFFF),
                    surfaceGradientBottom: Color(hex: 0xFAF9F6),
                    deckBack1: Color(hex: 0xF3F2EE),
                    deckBack2: Color(hex: 0xECEBE6),
                    deckBackBorder: Color(hex: 0x16171B, alpha: highContrast ? 0.24 : 0.095),
                    border: Color(hex: 0x16171B, alpha: highContrast ? 0.28 : 0.105),
                    backBorder: Color(hex: accentHex, alpha: highContrast ? 0.56 : 0.26),
                    topHighlightRim: Color(hex: 0xFFFFFF, alpha: 0.85),
                    hairline: Color(hex: 0x16171B, alpha: highContrast ? 0.24 : 0.09),
                    shadowColor: Color(hex: 0x16171B, alpha: 0.09),
                    ink: Color(hex: 0x16171B),
                    secondaryInk: highContrast ? Color(hex: 0x2D303A) : Color(hex: 0x575B66),
                    mutedInk: highContrast ? Color(hex: 0x454954) : Color(hex: 0x616672),
                    accent: Color(hex: accentHex),
                    accentTint: Color(hex: accentHex, alpha: highContrast ? 0.14 : 0.085),
                    accentForeground: Color(hex: 0xFFFFFF),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.135 : 0.075),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.135 : 0.075),
                    codeWell: Color(hex: 0xF2F1EC),
                    codeWellBorder: Color(hex: 0x16171B, alpha: highContrast ? 0.22 : 0.085),
                    codeInk: Color(hex: 0x16171B),
                    inlineCodeInk: highContrast ? Color(hex: 0x16171B) : Color(hex: 0x262C3D),
                    inlineCodeBackground: Color(hex: 0x16171B, alpha: highContrast ? 0.105 : 0.062)
                )
            }

        case .obsidianGold:
            // Velvet matte obsidian (#111318) + restrained champagne-gold (#D8B878) + ivory ink (#F0ECE4)
            let goldHex: UInt32 = highContrast ? 0xEBCF92 : 0xD8B878
            let posHex: UInt32 = highContrast ? 0x69DCB4 : 0x3DC295
            let cautHex: UInt32 = highContrast ? 0xF59CA3 : 0xE37079
            return FlashcardResolvedPalette(
                preset: .obsidianGold,
                isDarkSurface: true,
                isHighContrast: highContrast,
                surface: Color(hex: 0x111318),
                surfaceGradientTop: Color(hex: 0x15181F),
                surfaceGradientBottom: Color(hex: 0x0F1116),
                deckBack1: Color(hex: 0x171A21),
                deckBack2: Color(hex: 0x1E222A),
                deckBackBorder: Color(hex: goldHex, alpha: highContrast ? 0.34 : 0.16),
                border: Color(hex: goldHex, alpha: highContrast ? 0.50 : 0.24),
                backBorder: Color(hex: goldHex, alpha: highContrast ? 0.68 : 0.38),
                topHighlightRim: Color(hex: goldHex, alpha: highContrast ? 0.24 : 0.12),
                hairline: Color(hex: goldHex, alpha: highContrast ? 0.26 : 0.14),
                shadowColor: Color.black.opacity(appTheme == .dark ? 0.48 : 0.26),
                ink: Color(hex: 0xF0ECE4),
                secondaryInk: highContrast ? Color(hex: 0xDCD6CA) : Color(hex: 0xBDB6A8),
                mutedInk: highContrast ? Color(hex: 0xB8B0A0) : Color(hex: 0x948D7E),
                accent: Color(hex: goldHex),
                accentTint: Color(hex: goldHex, alpha: highContrast ? 0.19 : 0.125),
                accentForeground: Color(hex: 0x111318),
                positive: Color(hex: posHex),
                positiveTint: Color(hex: posHex, alpha: highContrast ? 0.19 : 0.12),
                caution: Color(hex: cautHex),
                cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.19 : 0.12),
                codeWell: Color(hex: 0x0B0D12),
                codeWellBorder: Color(hex: goldHex, alpha: highContrast ? 0.32 : 0.16),
                codeInk: Color(hex: 0xE6EAF2),
                inlineCodeInk: highContrast ? Color(hex: 0xF7E8C6) : Color(hex: 0xEBD6AA),
                inlineCodeBackground: Color(hex: goldHex, alpha: highContrast ? 0.17 : 0.11)
            )

        case .indigoNocturne:
            // Deep midnight indigo (#101626) + calibrated Studio Indigo (#88A5FF) + alabaster ink (#ECF0FA)
            let indigoHex: UInt32 = highContrast ? 0xA8C1FF : 0x88A5FF
            let posHex: UInt32 = highContrast ? 0x69DCB4 : 0x3DC295
            let cautHex: UInt32 = highContrast ? 0xF59CA3 : 0xE37079
            return FlashcardResolvedPalette(
                preset: .indigoNocturne,
                isDarkSurface: true,
                isHighContrast: highContrast,
                surface: Color(hex: 0x101626),
                surfaceGradientTop: Color(hex: 0x141C30),
                surfaceGradientBottom: Color(hex: 0x0D1220),
                deckBack1: Color(hex: 0x161D32),
                deckBack2: Color(hex: 0x1C253F),
                deckBackBorder: Color(hex: indigoHex, alpha: highContrast ? 0.34 : 0.16),
                border: Color(hex: indigoHex, alpha: highContrast ? 0.50 : 0.24),
                backBorder: Color(hex: indigoHex, alpha: highContrast ? 0.68 : 0.38),
                topHighlightRim: Color(hex: 0xC7DAFF, alpha: highContrast ? 0.22 : 0.11),
                hairline: Color(hex: indigoHex, alpha: highContrast ? 0.26 : 0.14),
                shadowColor: Color(hex: 0x060A18, alpha: appTheme == .dark ? 0.50 : 0.26),
                ink: Color(hex: 0xECF0FA),
                secondaryInk: highContrast ? Color(hex: 0xD1DAF2) : Color(hex: 0xB0BCDD),
                mutedInk: highContrast ? Color(hex: 0xAEB9DB) : Color(hex: 0x8B98BE),
                accent: Color(hex: indigoHex),
                accentTint: Color(hex: indigoHex, alpha: highContrast ? 0.20 : 0.13),
                accentForeground: Color(hex: 0x0B0F1E),
                positive: Color(hex: posHex),
                positiveTint: Color(hex: posHex, alpha: highContrast ? 0.20 : 0.12),
                caution: Color(hex: cautHex),
                cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.20 : 0.12),
                codeWell: Color(hex: 0x0B0E1A),
                codeWellBorder: Color(hex: indigoHex, alpha: highContrast ? 0.34 : 0.16),
                codeInk: Color(hex: 0xE6EAF2),
                inlineCodeInk: highContrast ? Color(hex: 0xE6EEFF) : Color(hex: 0xCFDDFB),
                inlineCodeBackground: Color(hex: indigoHex, alpha: highContrast ? 0.18 : 0.115)
            )

        case .terracottaClay:
            if appTheme == .dark {
                // Warm matte umber (#191412) + muted kiln terracotta (#E37A68)
                let terraHex: UInt32 = highContrast ? 0xF59989 : 0xE37A68
                let posHex: UInt32 = highContrast ? 0x69DCB4 : 0x3DC295
                let cautHex: UInt32 = highContrast ? 0xF59CA3 : 0xE37079
                return FlashcardResolvedPalette(
                    preset: .terracottaClay,
                    isDarkSurface: true,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0x191412),
                    surfaceGradientTop: Color(hex: 0x1F1816),
                    surfaceGradientBottom: Color(hex: 0x16110F),
                    deckBack1: Color(hex: 0x14100E),
                    deckBack2: Color(hex: 0x100C0B),
                    deckBackBorder: Color(hex: terraHex, alpha: highContrast ? 0.34 : 0.16),
                    border: Color(hex: terraHex, alpha: highContrast ? 0.50 : 0.23),
                    backBorder: Color(hex: terraHex, alpha: highContrast ? 0.68 : 0.38),
                    topHighlightRim: Color(hex: 0xF6D2C6, alpha: highContrast ? 0.20 : 0.10),
                    hairline: Color(hex: terraHex, alpha: highContrast ? 0.26 : 0.14),
                    shadowColor: Color.black.opacity(0.44),
                    ink: Color(hex: 0xF2EAE3),
                    secondaryInk: highContrast ? Color(hex: 0xDDD0C5) : Color(hex: 0xC2B4A8),
                    mutedInk: highContrast ? Color(hex: 0xBDACA0) : Color(hex: 0x9C8D82),
                    accent: Color(hex: terraHex),
                    accentTint: Color(hex: terraHex, alpha: highContrast ? 0.20 : 0.125),
                    accentForeground: Color(hex: 0x191412),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.19 : 0.12),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.20 : 0.12),
                    codeWell: Color(hex: 0x120E0D),
                    codeWellBorder: Color(hex: terraHex, alpha: highContrast ? 0.32 : 0.16),
                    codeInk: Color(hex: 0xE6EAF2),
                    inlineCodeInk: highContrast ? Color(hex: 0xFBE0D8) : Color(hex: 0xF2CDC2),
                    inlineCodeBackground: Color(hex: terraHex, alpha: highContrast ? 0.18 : 0.115)
                )
            } else {
                // Archival warm parchment (#F7F1E8) + muted kiln rose-terracotta (#AD4035)
                let terraHex: UInt32 = highContrast ? 0x8F2F26 : 0xAD4035
                let posHex: UInt32 = highContrast ? 0x115E47 : 0x1B7A5E
                let cautHex: UInt32 = highContrast ? 0x9B302A : 0xBE443D
                return FlashcardResolvedPalette(
                    preset: .terracottaClay,
                    isDarkSurface: false,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0xF7F1E8),
                    surfaceGradientTop: Color(hex: 0xFAF5ED),
                    surfaceGradientBottom: Color(hex: 0xF2EAE0),
                    deckBack1: Color(hex: 0xEDE4D8),
                    deckBack2: Color(hex: 0xE4D9CA),
                    deckBackBorder: Color(hex: terraHex, alpha: highContrast ? 0.32 : 0.15),
                    border: Color(hex: terraHex, alpha: highContrast ? 0.44 : 0.20),
                    backBorder: Color(hex: terraHex, alpha: highContrast ? 0.62 : 0.34),
                    topHighlightRim: Color(hex: 0xFFFFFF, alpha: 0.80),
                    hairline: Color(hex: 0x4A3426, alpha: highContrast ? 0.26 : 0.12),
                    shadowColor: Color(hex: 0x3A2418, alpha: 0.10),
                    ink: Color(hex: 0x221915),
                    secondaryInk: highContrast ? Color(hex: 0x3C2E26) : Color(hex: 0x57483F),
                    mutedInk: highContrast ? Color(hex: 0x54443B) : Color(hex: 0x6B5A50),
                    accent: Color(hex: terraHex),
                    accentTint: Color(hex: terraHex, alpha: highContrast ? 0.13 : 0.08),
                    accentForeground: Color(hex: 0xFFFFFF),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.135 : 0.08),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.13 : 0.08),
                    codeWell: Color(hex: 0xEEE5D9),
                    codeWellBorder: Color(hex: 0x4A3426, alpha: highContrast ? 0.28 : 0.14),
                    codeInk: Color(hex: 0x16171B),
                    inlineCodeInk: highContrast ? Color(hex: 0x522119) : Color(hex: 0x6A2E24),
                    inlineCodeBackground: Color(hex: 0x8A4A3A, alpha: highContrast ? 0.125 : 0.08)
                )
            }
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

// MARK: - Calibrated Apple Design Award Motion Language (Reduce-Motion Aware)

public enum EditorialMotion {
    /// Tactile spring compression for buttons, chips, swatches, and sidebar rows.
    public static let tactilePress: Animation = .spring(response: 0.24, dampingFraction: 0.72)

    /// Fluid gliding spring for `matchedGeometryEffect` segmented thumbs, mode capsules, and filter strips.
    public static let segmentedGlide: Animation = .spring(response: 0.34, dampingFraction: 0.82)

    /// Silky weighted spring choreography for collapsible disclosures, hints, and media drawers.
    public static let disclosure: Animation = .spring(response: 0.40, dampingFraction: 0.86)

    /// Weighted physical 3D book-flip spring for matte concept flashcards.
    public static let cardFlip: Animation = .spring(response: 0.54, dampingFraction: 0.82)

    /// Physical deck promotion spring as peeking cards rise and settle into the top slot.
    public static let deckPromote: Animation = .spring(response: 0.42, dampingFraction: 0.80)

    /// Cohesive morph spring for workspace crossfades, inspector specimen swaps, and swatch selections.
    public static let heroMorph: Animation = .spring(response: 0.38, dampingFraction: 0.84)

    /// Lively spring tuned for Raycast-style bottom HUD toasts and celebration pills.
    public static let hudPop: Animation = .spring(response: 0.36, dampingFraction: 0.78)

    /// Crisp spring for selection highlights, tabs, chips, and step transitions.
    public static let snappy: Animation = .spring(response: 0.28, dampingFraction: 0.84)

    /// Fluid editorial spring for panels, cards, and graph focus transitions.
    public static let smooth: Animation = heroMorph

    /// Backwards-compatible alias for `cardFlip`.
    public static let flip: Animation = cardFlip

    /// Subtle fast ease for micro-opacity transitions.
    public static let quick: Animation = .easeOut(duration: 0.15)

    /// Backwards-compatible alias for `hudPop`.
    public static let hud: Animation = hudPop

    /// Gentle horizontal spring curve paired with `EditorialShakeEffect`.
    public static let gentleShake: Animation = .spring(response: 0.34, dampingFraction: 0.42)

    /// Returns `animation` unless Reduce Motion is enabled.
    public static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    /// Executes `body` inside `withAnimation(animation)` unless Reduce Motion is enabled.
    public static func perform(_ animation: Animation, reduceMotion: Bool, _ body: () -> Void) {
        if reduceMotion {
            body()
        } else {
            withAnimation(animation, body)
        }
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

/// Reusable GPU-composited tactile spring press style (zero layout shift, Reduce-Motion aware).
public struct StudioTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var pressedScale: CGFloat
    public var pressedOpacity: Double

    public init(pressedScale: CGFloat = 0.97, pressedOpacity: Double = 0.86) {
        self.pressedScale = pressedScale
        self.pressedOpacity = pressedOpacity
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? pressedScale : 1.0))
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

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
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

/// Tonal architectural secondary button (clean tactile capsule with >=44pt hit area and spring press feedback).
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
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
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
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}
