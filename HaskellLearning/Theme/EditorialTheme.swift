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
            // Museum Editorial Alabaster (#FAF9F6) + Indigo-Ultramarine (#2643B8) + Sculptural Vermilion (#B93B22) + Botanical Jade (#137356)
            // Every primary, secondary, muted, badge, inline-code & syntax token is mathematically verified >= 4.5:1 WCAG AA.
            let accentHex: UInt32 = highContrast ? 0x1A339E : 0x2643B8
            let vermilionHex: UInt32 = highContrast ? 0x992D18 : 0xB93B22
            let jadeHex: UInt32 = highContrast ? 0x0C5B42 : 0x137356
            let canvasHex: UInt32 = 0xFAF9F6

            return EditorialPalette(
                theme: .light,
                isHighContrast: highContrast,
                variantId: "",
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
                codeGutterBackground: Color(hex: 0xECE8E0),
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
                antiPatternHeader: Color(hex: 0xFCF2F0),
                antiPatternSurface: Color(hex: 0xFCF6F5),
                antiPatternBorder: Color(hex: vermilionHex, alpha: highContrast ? 0.42 : 0.20),
                idiomaticHeader: Color(hex: 0xEFF7F3),
                idiomaticSurface: Color(hex: 0xF3FAF6),
                idiomaticBorder: Color(hex: jadeHex, alpha: highContrast ? 0.42 : 0.20),
                solutionPaneSurface: Color(hex: 0xF3F5FC),
                solutionPaneBorder: Color(hex: accentHex, alpha: highContrast ? 0.40 : 0.18),
                hairline: Color(hex: 0x15171C, alpha: highContrast ? 0.26 : 0.095),
                structuralRule: Color(hex: 0x15171C, alpha: highContrast ? 0.44 : 0.19),
                plateTopRim: Color(hex: 0xFFFFFF, alpha: 0.72),
                monographNumeralTop: Color(hex: accentHex),
                monographNumeralBottom: Color(hex: 0x1B3394),
                accentRGBA: StudioRGBA(hex: accentHex),
                vermilionRGBA: StudioRGBA(hex: vermilionHex),
                jadeRGBA: StudioRGBA(hex: jadeHex),
                canvasRGBA: StudioRGBA(hex: canvasHex)
            )

        case .dark:
            // Luxury Boutique Obsidian Studio Craft (Linear / Raycast / Tokyo Night / Rosé Pine Moon inspired)
            // Deep sculpted obsidian layering (#0B0D11 -> #12161E -> #141821, codeWell #0E1117),
            // Luminous Studio Periwinkle-Indigo (#8EA8FF), Coral-Rose (#FB7185), Jade-Mint (#34D399).
            // Every primary, secondary, muted, badge, inline-code & syntax token is mathematically verified >= 4.8:1 WCAG AA.
            let accentHex: UInt32 = highContrast ? 0xAEC3FF : 0x8EA8FF
            let vermilionHex: UInt32 = highContrast ? 0xFDA4AF : 0xFB7185
            let jadeHex: UInt32 = highContrast ? 0x6EE7B7 : 0x34D399
            let canvasHex: UInt32 = 0x0B0D11

            return EditorialPalette(
                theme: .dark,
                isHighContrast: highContrast,
                variantId: "",
                canvas: Color(hex: canvasHex),
                sidebarBackground: Color(hex: 0x0F1218),
                folio: Color(hex: 0x141821),
                elevatedSurface: Color(hex: 0x12161E),
                linen: Color(hex: 0x1B202C),
                ink: Color(hex: 0xEEF1F7),
                secondaryInk: highContrast ? Color(hex: 0xD6DDE9) : Color(hex: 0xB3BCCB),
                mutedInk: highContrast ? Color(hex: 0xB3BCCB) : Color(hex: 0x8B95A8),
                accent: Color(hex: accentHex),
                accentDeep: Color(hex: 0x6F8DF5),
                accentTint: Color(hex: accentHex, alpha: highContrast ? 0.22 : 0.14),
                accentForeground: Color(hex: 0x090B10),
                vermilion: Color(hex: vermilionHex),
                vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.22 : 0.14),
                jade: Color(hex: jadeHex),
                jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.22 : 0.14),
                codeWell: Color(hex: 0x0E1117),
                codeHeader: Color(hex: 0x141923),
                codeGutterBackground: Color(hex: 0x0B0E14),
                codeInk: Color(hex: 0xE8ECF4),
                codeMuted: highContrast ? Color(hex: 0xB2BCCF) : Color(hex: 0x838FA6),
                codeAccent: Color(hex: accentHex),
                // Serene obsidian-press inline code: alabaster mist (~8.5%) + pearlescent periwinkle-ivory ink
                inlineCodeInk: highContrast ? Color(hex: 0xE5ECFF) : Color(hex: 0xD2DCF5),
                inlineCodeBackground: Color(hex: 0xEEF1F7, alpha: highContrast ? 0.14 : 0.085),
                warn: Color(hex: vermilionHex),
                warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.22 : 0.135),
                fault: Color(hex: vermilionHex),
                faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.22 : 0.14),
                verified: Color(hex: jadeHex),
                verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.22 : 0.14),
                antiPatternHeader: Color(hex: 0x191216),
                antiPatternSurface: Color(hex: 0x141015),
                antiPatternBorder: Color(hex: vermilionHex, alpha: highContrast ? 0.46 : 0.24),
                idiomaticHeader: Color(hex: 0x0E1A18),
                idiomaticSurface: Color(hex: 0x0D1615),
                idiomaticBorder: Color(hex: jadeHex, alpha: highContrast ? 0.46 : 0.24),
                solutionPaneSurface: Color(hex: 0x111624),
                solutionPaneBorder: Color(hex: accentHex, alpha: highContrast ? 0.46 : 0.24),
                hairline: Color(hex: 0xEEF1F7, alpha: highContrast ? 0.28 : 0.095),
                structuralRule: Color(hex: 0xEEF1F7, alpha: highContrast ? 0.44 : 0.18),
                plateTopRim: Color(hex: 0xFFFFFF, alpha: highContrast ? 0.16 : 0.075),
                monographNumeralTop: Color(hex: 0xE4EBF8),
                monographNumeralBottom: Color(hex: 0x8EA2CB),
                accentRGBA: StudioRGBA(hex: accentHex),
                vermilionRGBA: StudioRGBA(hex: vermilionHex),
                jadeRGBA: StudioRGBA(hex: jadeHex),
                canvasRGBA: StudioRGBA(hex: canvasHex)
            )
        }
    }
}

// MARK: - Bespoke Flashcard Style System (5 Curated Cardstocks · WCAG >= 4.5:1 Guaranteed)

/// Curated physical cardstock preset for concept flashcards.
public enum FlashcardSurfacePreset: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case atelierPaper
    case obsidianGold
    case indigoNocturne
    case jadeBamboo
    case terracottaClay

    public var id: String { rawValue }

    /// Graceful parser for persisted preferences and `#if DEBUG` `-cardPreset` launch arguments.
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
        case "jadebamboo", "jade", "bamboo":
            return .jadeBamboo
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
        case .jadeBamboo: return "翠玉竹简"
        case .terracottaClay: return "暖陶手稿"
        }
    }

    public var subtitle: String {
        switch self {
        case .atelierPaper: return "随主题自适应"
        case .obsidianGold: return "黑金典藏"
        case .indigoNocturne: return "暮夜星辉"
        case .jadeBamboo: return "清雅竹韵"
        case .terracottaClay: return "温润陶笺"
        }
    }

    public var iconName: String {
        switch self {
        case .atelierPaper: return "doc.text"
        case .obsidianGold: return "crown"
        case .indigoNocturne: return "sparkles"
        case .jadeBamboo: return "leaf"
        case .terracottaClay: return "flame"
        }
    }

    public func resolvedPalette(for appPalette: EditorialPalette) -> FlashcardResolvedPalette {
        resolvedPalette(for: appPalette.theme, highContrast: appPalette.isHighContrast)
    }

    public func resolvedPalette(for theme: ReaderTheme, highContrast: Bool = false) -> FlashcardResolvedPalette {
        FlashcardResolvedPalette.build(preset: self, appTheme: theme, highContrast: highContrast)
    }
}

/// Curated typography personality for flashcards.
public enum FlashcardTypographyStyle: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case editorialSerif
    case swissSans
    case monoTechnical

    public var id: String { rawValue }

    public static func fromStored(_ raw: String) -> FlashcardTypographyStyle {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")

        switch normalized {
        case "swisssans", "sans", "swiss":
            return .swissSans
        case "monotechnical", "mono", "technical":
            return .monoTechnical
        default:
            return .editorialSerif
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? Self.editorialSerif.rawValue
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .editorialSerif: return "书志衬线"
        case .swissSans: return "瑞士无衬线"
        case .monoTechnical: return "代码等宽"
        }
    }

    public var shortName: String {
        switch self {
        case .editorialSerif: return "衬线"
        case .swissSans: return "无衬线"
        case .monoTechnical: return "等宽"
        }
    }

    public var sampleGlyph: String {
        switch self {
        case .editorialSerif: return "Aa"
        case .swissSans: return "Aa"
        case .monoTechnical: return "λ;"
        }
    }

    public var fontDesign: Font.Design {
        switch self {
        case .editorialSerif: return .serif
        case .swissSans: return .default
        case .monoTechnical: return .monospaced
        }
    }

    /// Front card hero title font scaled by `studioFontScale`.
    public func titleFont(scale: ReaderFontScale) -> Font {
        switch self {
        case .editorialSerif:
            return EditorialFonts.scaled(26, weight: .semibold, design: .serif, scale: scale)
        case .swissSans:
            return EditorialFonts.scaled(25, weight: .semibold, design: .default, scale: scale)
        case .monoTechnical:
            return EditorialFonts.scaledCode(22, weight: .semibold, scale: scale)
        }
    }

    /// Back card compact title font scaled by `studioFontScale`.
    public func backTitleFont(scale: ReaderFontScale) -> Font {
        switch self {
        case .editorialSerif:
            return EditorialFonts.scaled(19.5, weight: .semibold, design: .serif, scale: scale)
        case .swissSans:
            return EditorialFonts.scaled(19, weight: .semibold, design: .default, scale: scale)
        case .monoTechnical:
            return EditorialFonts.scaledCode(17, weight: .semibold, scale: scale)
        }
    }

    /// Front prompt lead copy font scaled by `studioFontScale`.
    public func leadFont(scale: ReaderFontScale) -> Font {
        switch self {
        case .editorialSerif:
            return EditorialFonts.scaled(18, weight: .regular, design: .serif, scale: scale)
        case .swissSans:
            return EditorialFonts.scaled(18, weight: .regular, design: .default, scale: scale)
        case .monoTechnical:
            return EditorialFonts.scaledCode(15.5, weight: .regular, scale: scale)
        }
    }

    /// Back answer prose font scaled by `studioFontScale`.
    public func bodyFont(scale: ReaderFontScale) -> Font {
        switch self {
        case .editorialSerif:
            return EditorialFonts.scaled(16.5, weight: .regular, design: .serif, scale: scale)
        case .swissSans:
            return EditorialFonts.scaled(16.5, weight: .regular, design: .default, scale: scale)
        case .monoTechnical:
            return EditorialFonts.scaledCode(14.5, weight: .regular, scale: scale)
        }
    }

    /// Intuition note & supporting copy font scaled by `studioFontScale`.
    public func captionFont(scale: ReaderFontScale) -> Font {
        switch self {
        case .editorialSerif:
            return EditorialFonts.scaled(14.5, weight: .regular, design: .serif, scale: scale)
        case .swissSans:
            return EditorialFonts.scaled(14.5, weight: .regular, design: .default, scale: scale)
        case .monoTechnical:
            return EditorialFonts.scaledCode(13, weight: .regular, scale: scale)
        }
    }

    /// Header & footer label font scaled by `studioFontScale`.
    public func metaFont(scale: ReaderFontScale, weight: Font.Weight = .medium) -> Font {
        switch self {
        case .editorialSerif:
            return EditorialFonts.scaled(13, weight: weight, design: .serif, scale: scale)
        case .swissSans:
            return EditorialFonts.scaled(13, weight: weight, design: .default, scale: scale)
        case .monoTechnical:
            return EditorialFonts.scaledCode(12, weight: weight, scale: scale)
        }
    }
}

/// Curated physical cardstock corner silhouette.
public enum FlashcardCornerStyle: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case sculpted
    case classic
    case sharp

    public var id: String { rawValue }

    public static func fromStored(_ raw: String) -> FlashcardCornerStyle {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "classic": return .classic
        case "sharp": return .sharp
        default: return .sculpted
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? Self.sculpted.rawValue
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .sculpted: return "微圆角"
        case .classic: return "典籍圆角"
        case .sharp: return "锐角"
        }
    }

    public var shortName: String {
        switch self {
        case .sculpted: return "微圆角"
        case .classic: return "典籍"
        case .sharp: return "锐角"
        }
    }

    /// Outer card corner radius (pt).
    public var cornerRadius: CGFloat {
        switch self {
        case .sculpted: return 18
        case .classic: return 26
        case .sharp: return 10
        }
    }

    /// Harmonized inner code well & callout radius (pt).
    public var innerCornerRadius: CGFloat {
        switch self {
        case .sculpted: return 11
        case .classic: return 14
        case .sharp: return 7
        }
    }
}

/// Subtle architectural cardstock surface motif (tasteful 4–7% low-contrast background watermark).
public enum FlashcardSurfaceMotif: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case none
    case lambdaWatermark
    case architecturalGrid
    case cornerTicks

    public var id: String { rawValue }

    public static func fromStored(_ raw: String) -> FlashcardSurfaceMotif {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")

        switch normalized {
        case "lambdawatermark", "lambda":
            return .lambdaWatermark
        case "architecturalgrid", "grid":
            return .architecturalGrid
        case "cornerticks", "ticks":
            return .cornerTicks
        default:
            return .none
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? Self.none.rawValue
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .none: return "纯净"
        case .lambdaWatermark: return "λ 暗纹"
        case .architecturalGrid: return "制图格栅"
        case .cornerTicks: return "瑞士角标"
        }
    }

    public var shortName: String {
        switch self {
        case .none: return "纯净"
        case .lambdaWatermark: return "λ 暗纹"
        case .architecturalGrid: return "格栅"
        case .cornerTicks: return "角标"
        }
    }

    public var iconName: String {
        switch self {
        case .none: return "rectangle"
        case .lambdaWatermark: return "function"
        case .architecturalGrid: return "grid"
        case .cornerTicks: return "viewfinder"
        }
    }
}

/// Complete persisted user customization configuration for concept flashcards.
public struct FlashcardCardStyle: Codable, Equatable, Hashable, Sendable {
    public var preset: FlashcardSurfacePreset
    public var typography: FlashcardTypographyStyle
    public var cornerStyle: FlashcardCornerStyle
    public var motif: FlashcardSurfaceMotif
    public var metalSheenEnabled: Bool

    public init(
        preset: FlashcardSurfacePreset = .atelierPaper,
        typography: FlashcardTypographyStyle = .editorialSerif,
        cornerStyle: FlashcardCornerStyle = .sculpted,
        motif: FlashcardSurfaceMotif = .none,
        metalSheenEnabled: Bool = true
    ) {
        self.preset = preset
        self.typography = typography
        self.cornerStyle = cornerStyle
        self.motif = motif
        self.metalSheenEnabled = metalSheenEnabled
    }

    public static let `default` = FlashcardCardStyle()

    public var isDefault: Bool {
        self == .default
    }

    private enum CodingKeys: String, CodingKey {
        case preset
        case typography
        case cornerStyle
        case motif
        case metalSheenEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.preset = try container.decodeIfPresent(FlashcardSurfacePreset.self, forKey: .preset) ?? .atelierPaper
        self.typography = try container.decodeIfPresent(FlashcardTypographyStyle.self, forKey: .typography) ?? .editorialSerif
        self.cornerStyle = try container.decodeIfPresent(FlashcardCornerStyle.self, forKey: .cornerStyle) ?? .sculpted
        self.motif = try container.decodeIfPresent(FlashcardSurfaceMotif.self, forKey: .motif) ?? .none
        self.metalSheenEnabled = try container.decodeIfPresent(Bool.self, forKey: .metalSheenEnabled) ?? true
    }

    public func resolvedPalette(for appPalette: EditorialPalette) -> FlashcardResolvedPalette {
        preset.resolvedPalette(for: appPalette)
    }

    public func resolvedPalette(for theme: ReaderTheme, highContrast: Bool = false) -> FlashcardResolvedPalette {
        preset.resolvedPalette(for: theme, highContrast: highContrast)
    }
}

/// Concrete WCAG >= 4.5:1 verified color palette for a flashcard surface, independent of whether
/// the enclosing app shell is in Light (`柔白`) or Dark (`墨夜`) appearance.
public struct FlashcardResolvedPalette: Sendable, Equatable {
    public let preset: FlashcardSurfacePreset
    public let isDarkSurface: Bool
    public let isHighContrast: Bool

    // Primary cardstock & subtle physical gradient stops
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

    // Surface motif & calibrated GPU sheen intensity
    public let motifColor: Color
    public let sheenIntensity: Double

    /// Convenience `EditorialPalette` projection for card-internal subviews (`EditorialInlineText`,
    /// `HairlineDivider`, `SpectralSheenOverlay`, `EditorialGhostButtonStyle`) so dark cardstocks like
    /// `墨曜黑金` and `靛蓝星辰` retain crisp >= 4.5:1 inline code and sheen even inside a Light app shell.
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
                let accentHex: UInt32 = highContrast ? 0xAEC3FF : 0x8EA8FF
                let posHex: UInt32 = highContrast ? 0x6EE7B7 : 0x34D399
                let cautHex: UInt32 = highContrast ? 0xFDA4AF : 0xFB7185
                return FlashcardResolvedPalette(
                    preset: .atelierPaper,
                    isDarkSurface: true,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0x141821),
                    surfaceGradientTop: Color(hex: 0x181D28),
                    surfaceGradientBottom: Color(hex: 0x12161E),
                    deckBack1: Color(hex: 0x10141C),
                    deckBack2: Color(hex: 0x0D1017),
                    deckBackBorder: Color(hex: 0xEEF1F7, alpha: highContrast ? 0.24 : 0.085),
                    border: Color(hex: 0xEEF1F7, alpha: highContrast ? 0.30 : 0.11),
                    backBorder: Color(hex: accentHex, alpha: highContrast ? 0.62 : 0.32),
                    topHighlightRim: Color(hex: 0xFFFFFF, alpha: highContrast ? 0.16 : 0.08),
                    hairline: Color(hex: 0xEEF1F7, alpha: highContrast ? 0.24 : 0.095),
                    shadowColor: Color.black.opacity(0.42),
                    ink: Color(hex: 0xEEF1F7),
                    secondaryInk: highContrast ? Color(hex: 0xD6DDE9) : Color(hex: 0xB3BCCB),
                    mutedInk: highContrast ? Color(hex: 0xB3BCCB) : Color(hex: 0x8E98AB),
                    accent: Color(hex: accentHex),
                    accentTint: Color(hex: accentHex, alpha: highContrast ? 0.22 : 0.14),
                    accentForeground: Color(hex: 0x090B10),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.22 : 0.14),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.22 : 0.14),
                    codeWell: Color(hex: 0x0E1117),
                    codeWellBorder: Color(hex: 0xEEF1F7, alpha: highContrast ? 0.24 : 0.09),
                    codeInk: Color(hex: 0xE8ECF4),
                    inlineCodeInk: highContrast ? Color(hex: 0xE5ECFF) : Color(hex: 0xD2DCF5),
                    inlineCodeBackground: Color(hex: 0xEEF1F7, alpha: highContrast ? 0.14 : 0.085),
                    motifColor: Color(hex: 0xC6D3EE, alpha: 0.065),
                    sheenIntensity: 0.68
                )
            } else {
                let accentHex: UInt32 = highContrast ? 0x1A339E : 0x2643B8
                let posHex: UInt32 = highContrast ? 0x0C5B42 : 0x137356
                let cautHex: UInt32 = highContrast ? 0x992D18 : 0xB93B22
                return FlashcardResolvedPalette(
                    preset: .atelierPaper,
                    isDarkSurface: false,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0xFFFFFF),
                    surfaceGradientTop: Color(hex: 0xFFFFFF),
                    surfaceGradientBottom: Color(hex: 0xFAF8F4),
                    deckBack1: Color(hex: 0xF3F0E9),
                    deckBack2: Color(hex: 0xEAE6DC),
                    deckBackBorder: Color(hex: 0x15171C, alpha: highContrast ? 0.24 : 0.10),
                    border: Color(hex: 0x15171C, alpha: highContrast ? 0.30 : 0.11),
                    backBorder: Color(hex: accentHex, alpha: highContrast ? 0.60 : 0.28),
                    topHighlightRim: Color(hex: 0xFFFFFF, alpha: 0.85),
                    hairline: Color(hex: 0x15171C, alpha: highContrast ? 0.24 : 0.095),
                    shadowColor: Color(hex: 0x15171C, alpha: 0.10),
                    ink: Color(hex: 0x15171C),
                    secondaryInk: highContrast ? Color(hex: 0x2A2D36) : Color(hex: 0x454954),
                    mutedInk: highContrast ? Color(hex: 0x454954) : Color(hex: 0x5B606C),
                    accent: Color(hex: accentHex),
                    accentTint: Color(hex: accentHex, alpha: highContrast ? 0.14 : 0.095),
                    accentForeground: Color(hex: 0xFFFFFF),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.14 : 0.095),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.14 : 0.09),
                    codeWell: Color(hex: 0xF2EFE8),
                    codeWellBorder: Color(hex: 0x15171C, alpha: highContrast ? 0.22 : 0.09),
                    codeInk: Color(hex: 0x15171C),
                    inlineCodeInk: highContrast ? Color(hex: 0x1A294E) : Color(hex: 0x26365E),
                    inlineCodeBackground: Color(hex: 0x22201B, alpha: highContrast ? 0.11 : 0.068),
                    motifColor: Color(hex: 0x2643B8, alpha: 0.055),
                    sheenIntensity: 0.58
                )
            }

        case .obsidianGold:
            // Luxury deep obsidian cardstock (#121317) + champagne gold (#E6C27A) + warm ivory ink (#F3EFE6)
            // Always dark museum-collectible cardstock in both Light & Dark app themes!
            let goldHex: UInt32 = highContrast ? 0xF3D492 : 0xE6C27A
            let posHex: UInt32 = highContrast ? 0x74E5BA : 0x52D6A4
            let cautHex: UInt32 = highContrast ? 0xFDA4AF : 0xFB7D8E
            return FlashcardResolvedPalette(
                preset: .obsidianGold,
                isDarkSurface: true,
                isHighContrast: highContrast,
                surface: Color(hex: 0x121317),
                surfaceGradientTop: Color(hex: 0x191B21),
                surfaceGradientBottom: Color(hex: 0x0F1014),
                deckBack1: Color(hex: 0x1A1B20),
                deckBack2: Color(hex: 0x22232A),
                deckBackBorder: Color(hex: goldHex, alpha: highContrast ? 0.36 : 0.18),
                border: Color(hex: goldHex, alpha: highContrast ? 0.56 : 0.28),
                backBorder: Color(hex: goldHex, alpha: highContrast ? 0.72 : 0.44),
                topHighlightRim: Color(hex: goldHex, alpha: highContrast ? 0.32 : 0.18),
                hairline: Color(hex: goldHex, alpha: highContrast ? 0.30 : 0.16),
                shadowColor: Color.black.opacity(appTheme == .dark ? 0.52 : 0.28),
                ink: Color(hex: 0xF3EFE6),
                secondaryInk: highContrast ? Color(hex: 0xDFD9CC) : Color(hex: 0xC8C1B2),
                mutedInk: highContrast ? Color(hex: 0xBFB7A6) : Color(hex: 0x9E9787),
                accent: Color(hex: goldHex),
                accentTint: Color(hex: goldHex, alpha: highContrast ? 0.20 : 0.14),
                accentForeground: Color(hex: 0x121317),
                positive: Color(hex: posHex),
                positiveTint: Color(hex: posHex, alpha: highContrast ? 0.20 : 0.14),
                caution: Color(hex: cautHex),
                cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.20 : 0.14),
                codeWell: Color(hex: 0x0B0C0F),
                codeWellBorder: Color(hex: goldHex, alpha: highContrast ? 0.34 : 0.18),
                codeInk: Color(hex: 0xE8ECF4),
                inlineCodeInk: highContrast ? Color(hex: 0xFAEBCA) : Color(hex: 0xF2DDB0),
                inlineCodeBackground: Color(hex: goldHex, alpha: highContrast ? 0.18 : 0.12),
                motifColor: Color(hex: goldHex, alpha: 0.068),
                sheenIntensity: 0.80
            )

        case .indigoNocturne:
            // Deep twilight indigo (#12182B) + luminous ice-indigo (#93B4FF) + crisp alabaster ink (#EEF2FF)
            // Always twilight nocturnal cardstock in both Light & Dark app themes!
            let indigoHex: UInt32 = highContrast ? 0xB2CBFF : 0x93B4FF
            let posHex: UInt32 = highContrast ? 0x70E8BF : 0x45D9A8
            let cautHex: UInt32 = highContrast ? 0xFDA4B8 : 0xFB7D96
            return FlashcardResolvedPalette(
                preset: .indigoNocturne,
                isDarkSurface: true,
                isHighContrast: highContrast,
                surface: Color(hex: 0x12182B),
                surfaceGradientTop: Color(hex: 0x18213A),
                surfaceGradientBottom: Color(hex: 0x0E1324),
                deckBack1: Color(hex: 0x182038),
                deckBack2: Color(hex: 0x1F2947),
                deckBackBorder: Color(hex: indigoHex, alpha: highContrast ? 0.38 : 0.18),
                border: Color(hex: indigoHex, alpha: highContrast ? 0.56 : 0.26),
                backBorder: Color(hex: indigoHex, alpha: highContrast ? 0.72 : 0.44),
                topHighlightRim: Color(hex: 0xC7DAFF, alpha: highContrast ? 0.28 : 0.14),
                hairline: Color(hex: indigoHex, alpha: highContrast ? 0.30 : 0.16),
                shadowColor: Color(hex: 0x060A18, alpha: appTheme == .dark ? 0.54 : 0.28),
                ink: Color(hex: 0xEEF2FF),
                secondaryInk: highContrast ? Color(hex: 0xD6DFF7) : Color(hex: 0xBCC6E6),
                mutedInk: highContrast ? Color(hex: 0xB5C1E3) : Color(hex: 0x93A0C8),
                accent: Color(hex: indigoHex),
                accentTint: Color(hex: indigoHex, alpha: highContrast ? 0.22 : 0.15),
                accentForeground: Color(hex: 0x0C1020),
                positive: Color(hex: posHex),
                positiveTint: Color(hex: posHex, alpha: highContrast ? 0.22 : 0.14),
                caution: Color(hex: cautHex),
                cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.22 : 0.14),
                codeWell: Color(hex: 0x0C1020),
                codeWellBorder: Color(hex: indigoHex, alpha: highContrast ? 0.36 : 0.18),
                codeInk: Color(hex: 0xE8ECF4),
                inlineCodeInk: highContrast ? Color(hex: 0xE6EEFF) : Color(hex: 0xD2E0FF),
                inlineCodeBackground: Color(hex: indigoHex, alpha: highContrast ? 0.20 : 0.13),
                motifColor: Color(hex: indigoHex, alpha: 0.068),
                sheenIntensity: 0.76
            )

        case .jadeBamboo:
            if appTheme == .dark {
                let jadeHex: UInt32 = highContrast ? 0x6EE7B7 : 0x34D399
                let posHex: UInt32 = highContrast ? 0x99F6E4 : 0x5EEAD4
                let cautHex: UInt32 = highContrast ? 0xFDA4AF : 0xFB8094
                return FlashcardResolvedPalette(
                    preset: .jadeBamboo,
                    isDarkSurface: true,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0x10201C),
                    surfaceGradientTop: Color(hex: 0x142823),
                    surfaceGradientBottom: Color(hex: 0x0D1A17),
                    deckBack1: Color(hex: 0x0D1B17),
                    deckBack2: Color(hex: 0x0A1512),
                    deckBackBorder: Color(hex: jadeHex, alpha: highContrast ? 0.36 : 0.17),
                    border: Color(hex: jadeHex, alpha: highContrast ? 0.54 : 0.25),
                    backBorder: Color(hex: jadeHex, alpha: highContrast ? 0.70 : 0.42),
                    topHighlightRim: Color(hex: 0xA7F3D0, alpha: highContrast ? 0.24 : 0.12),
                    hairline: Color(hex: jadeHex, alpha: highContrast ? 0.28 : 0.15),
                    shadowColor: Color.black.opacity(0.45),
                    ink: Color(hex: 0xE8F5F0),
                    secondaryInk: highContrast ? Color(hex: 0xCFE6DD) : Color(hex: 0xB2CEC3),
                    mutedInk: highContrast ? Color(hex: 0xA9C7BC) : Color(hex: 0x88ACA0),
                    accent: Color(hex: jadeHex),
                    accentTint: Color(hex: jadeHex, alpha: highContrast ? 0.22 : 0.14),
                    accentForeground: Color(hex: 0x081712),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.20 : 0.14),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.22 : 0.14),
                    codeWell: Color(hex: 0x0A1512),
                    codeWellBorder: Color(hex: jadeHex, alpha: highContrast ? 0.34 : 0.18),
                    codeInk: Color(hex: 0xE8ECF4),
                    inlineCodeInk: highContrast ? Color(hex: 0xD8F9EA) : Color(hex: 0xBCEFD9),
                    inlineCodeBackground: Color(hex: jadeHex, alpha: highContrast ? 0.18 : 0.12),
                    motifColor: Color(hex: jadeHex, alpha: 0.065),
                    sheenIntensity: 0.72
                )
            } else {
                let jadeHex: UInt32 = highContrast ? 0x0C5641 : 0x146C53
                let posHex: UInt32 = highContrast ? 0x0A543E : 0x0F6E52
                let cautHex: UInt32 = highContrast ? 0x962C1B : 0xB53D29
                return FlashcardResolvedPalette(
                    preset: .jadeBamboo,
                    isDarkSurface: false,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0xF1F6F3),
                    surfaceGradientTop: Color(hex: 0xF6FAF8),
                    surfaceGradientBottom: Color(hex: 0xEBF3EE),
                    deckBack1: Color(hex: 0xE4EEE8),
                    deckBack2: Color(hex: 0xDAE7DF),
                    deckBackBorder: Color(hex: jadeHex, alpha: highContrast ? 0.34 : 0.16),
                    border: Color(hex: jadeHex, alpha: highContrast ? 0.46 : 0.22),
                    backBorder: Color(hex: jadeHex, alpha: highContrast ? 0.64 : 0.36),
                    topHighlightRim: Color(hex: 0xFFFFFF, alpha: 0.82),
                    hairline: Color(hex: jadeHex, alpha: highContrast ? 0.28 : 0.14),
                    shadowColor: Color(hex: 0x0E2920, alpha: 0.11),
                    ink: Color(hex: 0x10211B),
                    secondaryInk: highContrast ? Color(hex: 0x1F382F) : Color(hex: 0x324D43),
                    mutedInk: highContrast ? Color(hex: 0x324D43) : Color(hex: 0x4A665B),
                    accent: Color(hex: jadeHex),
                    accentTint: Color(hex: jadeHex, alpha: highContrast ? 0.15 : 0.10),
                    accentForeground: Color(hex: 0xFFFFFF),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.15 : 0.10),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.14 : 0.09),
                    codeWell: Color(hex: 0xE4EEE8),
                    codeWellBorder: Color(hex: jadeHex, alpha: highContrast ? 0.30 : 0.16),
                    codeInk: Color(hex: 0x15171C),
                    inlineCodeInk: highContrast ? Color(hex: 0x0A3B2D) : Color(hex: 0x134B3A),
                    inlineCodeBackground: Color(hex: jadeHex, alpha: highContrast ? 0.13 : 0.085),
                    motifColor: Color(hex: jadeHex, alpha: 0.060),
                    sheenIntensity: 0.56
                )
            }

        case .terracottaClay:
            if appTheme == .dark {
                let terraHex: UInt32 = highContrast ? 0xFFA18C : 0xF2846B
                let posHex: UInt32 = highContrast ? 0x73E6BE : 0x4FD6A8
                let cautHex: UInt32 = highContrast ? 0xFDA4AF : 0xFB7A8C
                return FlashcardResolvedPalette(
                    preset: .terracottaClay,
                    isDarkSurface: true,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0x1D1512),
                    surfaceGradientTop: Color(hex: 0x251B17),
                    surfaceGradientBottom: Color(hex: 0x18110E),
                    deckBack1: Color(hex: 0x17110E),
                    deckBack2: Color(hex: 0x120D0B),
                    deckBackBorder: Color(hex: terraHex, alpha: highContrast ? 0.36 : 0.17),
                    border: Color(hex: terraHex, alpha: highContrast ? 0.54 : 0.25),
                    backBorder: Color(hex: terraHex, alpha: highContrast ? 0.72 : 0.42),
                    topHighlightRim: Color(hex: 0xFAD3C5, alpha: highContrast ? 0.24 : 0.12),
                    hairline: Color(hex: terraHex, alpha: highContrast ? 0.30 : 0.16),
                    shadowColor: Color.black.opacity(0.46),
                    ink: Color(hex: 0xF6ECE4),
                    secondaryInk: highContrast ? Color(hex: 0xE3D4C8) : Color(hex: 0xCEBEB2),
                    mutedInk: highContrast ? Color(hex: 0xC4B2A5) : Color(hex: 0xA79588),
                    accent: Color(hex: terraHex),
                    accentTint: Color(hex: terraHex, alpha: highContrast ? 0.22 : 0.14),
                    accentForeground: Color(hex: 0x1B110E),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.20 : 0.14),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.22 : 0.14),
                    codeWell: Color(hex: 0x140E0C),
                    codeWellBorder: Color(hex: terraHex, alpha: highContrast ? 0.34 : 0.18),
                    codeInk: Color(hex: 0xE8ECF4),
                    inlineCodeInk: highContrast ? Color(hex: 0xFDE2DA) : Color(hex: 0xFAD1C5),
                    inlineCodeBackground: Color(hex: terraHex, alpha: highContrast ? 0.20 : 0.13),
                    motifColor: Color(hex: terraHex, alpha: 0.068),
                    sheenIntensity: 0.72
                )
            } else {
                // Warm archival terracotta parchment (#F8F1E7) + kiln terracotta (#B03A22 — 5.39:1 on parchment, 4.75:1 on tint)
                let terraHex: UInt32 = highContrast ? 0x942D17 : 0xB03A22
                let posHex: UInt32 = highContrast ? 0x0D543D : 0x156C51
                let cautHex: UInt32 = highContrast ? 0x942D17 : 0xB03A22
                return FlashcardResolvedPalette(
                    preset: .terracottaClay,
                    isDarkSurface: false,
                    isHighContrast: highContrast,
                    surface: Color(hex: 0xF8F1E7),
                    surfaceGradientTop: Color(hex: 0xFBF6EE),
                    surfaceGradientBottom: Color(hex: 0xF3E9DC),
                    deckBack1: Color(hex: 0xEFE5D6),
                    deckBack2: Color(hex: 0xE6D9C6),
                    deckBackBorder: Color(hex: terraHex, alpha: highContrast ? 0.34 : 0.16),
                    border: Color(hex: terraHex, alpha: highContrast ? 0.46 : 0.22),
                    backBorder: Color(hex: terraHex, alpha: highContrast ? 0.64 : 0.36),
                    topHighlightRim: Color(hex: 0xFFFFFF, alpha: 0.80),
                    hairline: Color(hex: 0x4A3426, alpha: highContrast ? 0.28 : 0.13),
                    shadowColor: Color(hex: 0x3A2418, alpha: 0.12),
                    ink: Color(hex: 0x231914),
                    secondaryInk: highContrast ? Color(hex: 0x3D2E25) : Color(hex: 0x554338),
                    mutedInk: highContrast ? Color(hex: 0x554338) : Color(hex: 0x6B5649),
                    accent: Color(hex: terraHex),
                    accentTint: Color(hex: terraHex, alpha: highContrast ? 0.13 : 0.085),
                    accentForeground: Color(hex: 0xFFFFFF),
                    positive: Color(hex: posHex),
                    positiveTint: Color(hex: posHex, alpha: highContrast ? 0.14 : 0.09),
                    caution: Color(hex: cautHex),
                    cautionTint: Color(hex: cautHex, alpha: highContrast ? 0.13 : 0.085),
                    codeWell: Color(hex: 0xEFE5D6),
                    codeWellBorder: Color(hex: 0x4A3426, alpha: highContrast ? 0.30 : 0.15),
                    codeInk: Color(hex: 0x15171C),
                    inlineCodeInk: highContrast ? Color(hex: 0x562214) : Color(hex: 0x6E2E1E),
                    inlineCodeBackground: Color(hex: 0x8A4A2E, alpha: highContrast ? 0.13 : 0.085),
                    motifColor: Color(hex: terraHex, alpha: 0.058),
                    sheenIntensity: 0.56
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
