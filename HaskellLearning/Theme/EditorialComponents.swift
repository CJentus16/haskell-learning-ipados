import AVFoundation
import AVKit
import SwiftUI
import UIKit

// MARK: - Cached O(n) Theme-Invariant Inline Markdown Renderer (Zero Raw Backticks)

/// Thread-safe, two-tier cached O(n) inline Markdown parser supporting `` `inline code` `` and `**bold**`.
/// - Tier 1 (`tokenCache`): Parses raw markdown into `[InlineToken]` ONCE per string (independent of theme & font size).
/// - Tier 2 (`attributedCache`): Emits dynamic `UIColor`-backed adaptive `AttributedString` (theme-invariant across Light `柔白` & Dark `墨夜`!).
/// Intentionally leaves single `*` untouched so Haskell kind signatures (`* -> *`) and multiplication stay pristine.
public enum EditorialInlineMarkdown {
    private enum InlineToken: Sendable {
        case plain(String)
        case bold(String)
        case code(
            protectedText: String,
            isBold: Bool,
            needsLeadingHair: Bool,
            needsTrailingHair: Bool
        )
    }

    private struct CacheKey: Hashable, Sendable {
        let text: String
        let isHighContrast: Bool
        let codeSizeBucket: Int
        let showCodeBackground: Bool
    }

    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var tokenEntries: [String: [InlineToken]] = [:]
        var attributedEntries: [CacheKey: AttributedString] = [:]
    }

    private static let cache = CacheBox()
    private static let maxTokenEntries = 2048
    private static let maxAttributedEntries = 2048

    /// Theme-invariant inline markdown renderer using dynamic `UIColor`-backed adaptive inline-code colors.
    /// Switching Light (`柔白`) ↔ Dark (`墨夜`) requires ZERO re-parsing and ZERO cache eviction.
    public static func attributedString(
        _ text: String,
        isHighContrast: Bool = false,
        codePointSize: CGFloat = 14.5,
        showCodeBackground: Bool = true
    ) -> AttributedString {
        guard !text.isEmpty else { return AttributedString("") }

        // Fast path: if text has neither backtick nor `**`, skip tokenization and cache overhead.
        if !text.contains("`") && !text.contains("**") {
            return AttributedString(text)
        }

        let key = CacheKey(
            text: text,
            isHighContrast: isHighContrast,
            codeSizeBucket: Int((codePointSize * 2).rounded()),
            showCodeBackground: showCodeBackground
        )

        cache.lock.lock()
        if let hit = cache.attributedEntries[key] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let tokens = cachedTokens(for: text)
        let built = assembleAttributed(
            tokens: tokens,
            isHighContrast: isHighContrast,
            inlineCodeInk: EditorialAdaptiveColors.inlineCodeInk(highContrast: isHighContrast),
            inlineCodeBackground: .clear,
            codePointSize: codePointSize,
            showCodeBackground: showCodeBackground
        )

        cache.lock.lock()
        if cache.attributedEntries.count >= maxAttributedEntries {
            cache.attributedEntries.removeAll(keepingCapacity: true)
        }
        cache.attributedEntries[key] = built
        cache.lock.unlock()

        return built
    }

    /// Backwards-compatible inline markdown renderer.
    /// When no custom color overrides are provided, routes straight to the dynamic Light/Dark theme-invariant cache.
    public static func render(
        _ text: String,
        palette: EditorialPalette,
        codePointSize: CGFloat = 14.5,
        showCodeBackground: Bool = true,
        inlineCodeInkOverride: Color? = nil,
        inlineCodeBackgroundOverride: Color? = nil
    ) -> AttributedString {
        guard !text.isEmpty else { return AttributedString("") }

        // Fast path: if text has neither backtick nor `**`, skip tokenization and cache overhead.
        if !text.contains("`") && !text.contains("**") {
            return AttributedString(text)
        }

        let hasCustomOverrides = inlineCodeInkOverride != nil
            || inlineCodeBackgroundOverride != nil
            || palette.inlineCodeBackground != .clear

        if !hasCustomOverrides {
            return attributedString(
                text,
                isHighContrast: palette.isHighContrast,
                codePointSize: codePointSize,
                showCodeBackground: showCodeBackground
            )
        }

        let tokens = cachedTokens(for: text)
        return assembleAttributed(
            tokens: tokens,
            isHighContrast: palette.isHighContrast,
            inlineCodeInk: inlineCodeInkOverride ?? palette.inlineCodeInk,
            inlineCodeBackground: inlineCodeBackgroundOverride ?? palette.inlineCodeBackground,
            codePointSize: codePointSize,
            showCodeBackground: showCodeBackground
        )
    }

    private static func cachedTokens(for input: String) -> [InlineToken] {
        cache.lock.lock()
        if let hit = cache.tokenEntries[input] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = tokenize(input)

        cache.lock.lock()
        if cache.tokenEntries.count >= maxTokenEntries {
            cache.tokenEntries.removeAll(keepingCapacity: true)
        }
        cache.tokenEntries[input] = parsed
        cache.lock.unlock()

        return parsed
    }

    private static func tokenize(_ input: String) -> [InlineToken] {
        let chars = Array(input)
        let n = chars.count
        var tokens: [InlineToken] = []
        tokens.reserveCapacity(8)
        var plainBuffer = ""
        var i = 0

        func flushPlain() {
            guard !plainBuffer.isEmpty else { return }
            tokens.append(.plain(plainBuffer))
            plainBuffer.removeAll(keepingCapacity: true)
        }

        func appendCodeToken(
            _ code: String,
            bold: Bool,
            prevChar: Character?,
            nextChar: Character?
        ) {
            // Prevent CoreText from splitting short no-space Haskell operators (e.g. `/=`, `!=`, `>>=`, `<*>`) across lines.
            let protectedCode: String
            if code.count >= 2 && code.count <= 6 && !code.contains(" ") {
                protectedCode = code.map(String.init).joined(separator: "\u{2060}")
            } else {
                protectedCode = code
            }
            tokens.append(
                .code(
                    protectedText: protectedCode,
                    isBold: bold,
                    needsLeadingHair: needsOpticalHairSpace(adjacentTo: prevChar, isLeading: true),
                    needsTrailingHair: needsOpticalHairSpace(adjacentTo: nextChar, isLeading: false)
                )
            )
        }

        while i < n {
            let c = chars[i]

            // Inline code span: supports CommonMark multi-backtick spans (`` ` ``, ``4 `elem` xs``)
            // and single-backtick spans containing Haskell infix operators (`92 `div` 10`, `tx1 `orElse` tx2`).
            if c == "`" {
                if let span = parseCodeSpan(in: chars, from: i, limit: n) {
                    let prevChar = i > 0 ? chars[i - 1] : nil
                    let nextChar = span.nextIndex < n ? chars[span.nextIndex] : nil
                    flushPlain()
                    appendCodeToken(span.code, bold: false, prevChar: prevChar, nextChar: nextChar)
                    i = span.nextIndex
                    continue
                }
            }

            // Bold span: **...** (supports nested `code` inside bold)
            if c == "*", i + 1 < n, chars[i + 1] == "*" {
                var j = i + 2
                var foundClose = false
                while j + 1 < n {
                    if chars[j] == "*" && chars[j + 1] == "*" {
                        foundClose = true
                        break
                    }
                    j += 1
                }
                if foundClose && j > i + 2 {
                    flushPlain()
                    var k = i + 2
                    var boldPlain = ""
                    while k < j {
                        if chars[k] == "`", let span = parseCodeSpan(in: chars, from: k, limit: j) {
                            let prevChar: Character? = k > i + 2 ? chars[k - 1] : (i > 0 ? chars[i - 1] : nil)
                            let nextChar: Character? = span.nextIndex < j
                                ? chars[span.nextIndex]
                                : (j + 2 < n ? chars[j + 2] : nil)
                            if !boldPlain.isEmpty {
                                tokens.append(.bold(boldPlain))
                                boldPlain.removeAll(keepingCapacity: true)
                            }
                            appendCodeToken(span.code, bold: true, prevChar: prevChar, nextChar: nextChar)
                            k = span.nextIndex
                            continue
                        }
                        boldPlain.append(chars[k])
                        k += 1
                    }
                    if !boldPlain.isEmpty {
                        tokens.append(.bold(boldPlain))
                    }
                    i = j + 2
                    continue
                }
            }

            plainBuffer.append(c)
            i += 1
        }

        flushPlain()
        return tokens
    }

    private static func assembleAttributed(
        tokens: [InlineToken],
        isHighContrast: Bool,
        inlineCodeInk: Color,
        inlineCodeBackground: Color,
        codePointSize: CGFloat,
        showCodeBackground: Bool
    ) -> AttributedString {
        var result = AttributedString()
        let usesBackground = showCodeBackground && inlineCodeBackground != .clear
        let regularCodeFont = Font.system(
            size: codePointSize,
            weight: isHighContrast ? .semibold : .medium,
            design: .monospaced
        )
        let boldCodeFont = Font.system(
            size: codePointSize,
            weight: .semibold,
            design: .monospaced
        )

        for token in tokens {
            switch token {
            case .plain(let text):
                result.append(AttributedString(text))
            case .bold(let text):
                var run = AttributedString(text)
                run.inlinePresentationIntent = .stronglyEmphasized
                result.append(run)
            case .code(let protectedText, let isBold, let needsLeadingHair, let needsTrailingHair):
                // Stripe Press / Apple Swift Book fine-press inline code:
                // Crisp monospaced ink with optical hair-space breathing against adjacent CJK/prose characters.
                let leadingHair = usesBackground || needsLeadingHair
                let trailingHair = usesBackground || needsTrailingHair
                let prefix = leadingHair ? "\u{200A}\u{2060}" : ""
                let suffix = trailingHair ? "\u{2060}\u{200A}" : ""
                var run = AttributedString("\(prefix)\(protectedText)\(suffix)")
                run.font = isBold ? boldCodeFont : regularCodeFont
                run.foregroundColor = inlineCodeInk
                if usesBackground {
                    run.backgroundColor = inlineCodeBackground
                }
                result.append(run)
            }
        }
        return result
    }

    private static func parseCodeSpan(
        in chars: [Character],
        from start: Int,
        limit: Int
    ) -> (code: String, nextIndex: Int)? {
        guard start < limit, chars[start] == "`" else { return nil }

        var ticks = 0
        while start + ticks < limit && chars[start + ticks] == "`" {
            ticks += 1
        }
        let bodyStart = start + ticks

        // CommonMark multi-backtick code span (`N >= 2` ticks match exact `N` closing ticks)
        if ticks >= 2 {
            var j = bodyStart
            while j < limit {
                if chars[j] == "`" {
                    var run = 0
                    while j + run < limit && chars[j + run] == "`" {
                        run += 1
                    }
                    if run == ticks {
                        var raw = String(chars[bodyStart..<j])
                        if raw.count >= 2 && raw.first == " " && raw.last == " " && raw.contains(where: { $0 != " " }) {
                            raw.removeFirst()
                            raw.removeLast()
                        }
                        guard !raw.isEmpty else { return nil }
                        return (raw, j + ticks)
                    }
                    j += run
                    continue
                }
                j += 1
            }
            return nil
        }

        // Single-backtick span with embedded Haskell infix backtick awareness (e.g. `92 `div` 10`)
        var j = bodyStart
        while j < limit {
            if chars[j] == "`" {
                if j > bodyStart && chars[j - 1] == " " {
                    let opStart = j + 1
                    if opStart < limit && isHaskellIdentStart(chars[opStart]) {
                        var k = opStart + 1
                        while k < limit && isHaskellIdentContinue(chars[k]) {
                            k += 1
                        }
                        if k < limit && chars[k] == "`" && (k + 1) < limit && chars[k + 1] == " " {
                            var look = k + 2
                            var hasLaterCloser = false
                            while look < limit && !isInlineSpanBarrier(chars[look]) {
                                if chars[look] == "`" {
                                    hasLaterCloser = true
                                    break
                                }
                                look += 1
                            }
                            if hasLaterCloser {
                                j = k + 2
                                continue
                            }
                        }
                    }
                }
                guard j > bodyStart else { return nil }
                return (String(chars[bodyStart..<j]), j + 1)
            }
            j += 1
        }

        return nil
    }

    private static func isHaskellIdentStart(_ c: Character) -> Bool {
        guard c.unicodeScalars.count == 1, let scalar = c.unicodeScalars.first else { return false }
        return (scalar >= "a" && scalar <= "z") || (scalar >= "A" && scalar <= "Z") || scalar == "_"
    }

    private static func isHaskellIdentContinue(_ c: Character) -> Bool {
        guard c.unicodeScalars.count == 1, let scalar = c.unicodeScalars.first else { return false }
        return isHaskellIdentStart(c) || (scalar >= "0" && scalar <= "9") || scalar == "'"
    }

    private static func isInlineSpanBarrier(_ c: Character) -> Bool {
        if c == "\n" || c == "\r" { return true }
        guard let scalar = c.unicodeScalars.first else { return false }
        let v = scalar.value
        if (0x4E00...0x9FFF).contains(v) || (0x3000...0x303F).contains(v) || (0xFF00...0xFFEF).contains(v) {
            return true
        }
        return c == "“" || c == "”" || c == "‘" || c == "’"
    }

    /// Returns true when a fine-press hair space (`\u{200A}`) improves optical separation between
    /// inline monospaced code and adjacent CJK/prose characters without adding awkward gaps beside punctuation.
    private static func needsOpticalHairSpace(adjacentTo char: Character?, isLeading: Bool) -> Bool {
        guard let c = char else { return false }
        if c.isWhitespace || c.isNewline { return false }
        if isLeading {
            switch c {
            case "(", "[", "{", "（", "「", "『", "【", "《", "“", "‘", "、", "，", "。", "：", "；", "·", "/", "-":
                return false
            default:
                return true
            }
        } else {
            switch c {
            case ")", "]", "}", "）", "」", "』", "】", "》", "”", "’", "、", "，", "。", "：", "；", "？", "！", ",", ".", ":", ";", "?", "!", "·", "/":
                return false
            default:
                return true
            }
        }
    }
}

/// Drop-in SwiftUI text component that renders `` `inline code` `` and `**bold**` cleanly with O(n) caching
/// and automatic `@Environment(\.studioFontScale)` typography scaling.
public struct EditorialInlineText: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let text: String
    public var font: Font
    public var color: Color?
    public var codePointSize: CGFloat
    public var lineSpacing: CGFloat
    public var lineLimit: Int?
    public var alignment: TextAlignment
    public var showCodeBackground: Bool
    public var scalesWithEnvironment: Bool
    public var inlineCodeInk: Color?
    public var inlineCodeBackground: Color?

    public init(
        _ text: String,
        font: Font = EditorialFonts.bodyProse,
        color: Color? = nil,
        codePointSize: CGFloat = 14.5,
        lineSpacing: CGFloat = 4,
        lineLimit: Int? = nil,
        alignment: TextAlignment = .leading,
        showCodeBackground: Bool = true,
        scalesWithEnvironment: Bool = true,
        inlineCodeInk: Color? = nil,
        inlineCodeBackground: Color? = nil
    ) {
        self.text = text
        self.font = font
        self.color = color
        self.codePointSize = codePointSize
        self.lineSpacing = lineSpacing
        self.lineLimit = lineLimit
        self.alignment = alignment
        self.showCodeBackground = showCodeBackground
        self.scalesWithEnvironment = scalesWithEnvironment
        self.inlineCodeInk = inlineCodeInk
        self.inlineCodeBackground = inlineCodeBackground
    }

    public var body: some View {
        let resolvedFont = scalesWithEnvironment
            ? EditorialFonts.resolveScaled(font, scale: fontScale)
            : font
        let resolvedCodeSize = scalesWithEnvironment
            ? fontScale.scaledCodePoints(codePointSize)
            : codePointSize
        let resolvedLineSpacing = scalesWithEnvironment
            ? (lineSpacing * fontScale.scaleMultiplier)
            : lineSpacing

        Text(
            EditorialInlineMarkdown.render(
                text,
                palette: palette,
                codePointSize: resolvedCodeSize,
                showCodeBackground: showCodeBackground,
                inlineCodeInkOverride: inlineCodeInk,
                inlineCodeBackgroundOverride: inlineCodeBackground
            )
        )
        .font(resolvedFont)
        .foregroundStyle(color ?? palette.ink)
        .lineSpacing(resolvedLineSpacing)
        .lineLimit(lineLimit)
        .multilineTextAlignment(alignment)
    }
}

// MARK: - Custom Metal Shader Surfaces (iPadOS 17.0+ `StudioShaders.metal`)

/// Static tactile paper / obsidian micro-grain backdrop powered by `studioPaperGrain` in `StudioShaders.metal`.
/// Apply ONCE behind a workspace or `ScrollView` — never inside scrolling list cells.
public struct StudioCanvasBackdrop: View {
    @Environment(\.editorialPalette) private var palette

    public var baseColor: Color?
    public var grainIntensity: Float?

    public init(baseColor: Color? = nil, grainIntensity: Float? = nil) {
        self.baseColor = baseColor
        self.grainIntensity = grainIntensity
    }

    private var resolvedIntensity: Float {
        if let grainIntensity { return grainIntensity }
        if palette.isHighContrast { return 0.0 }
        return 0.016
    }

    public var body: some View {
        let fill = baseColor ?? palette.canvas
        if #available(iOS 17.0, *), resolvedIntensity > 0.0005 {
            fill
                .colorEffect(
                    ShaderLibrary.default.studioPaperGrain(.float(resolvedIntensity))
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            fill
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Clean flat directional architectural wash modifier backed by `architecturalField` in `StudioShaders.metal`.
/// Strictly ring-free: zero concentric circles, zero radial spotlights, zero idle timers.
private struct ArchitecturalFieldModifier: ViewModifier {
    let accent: StudioRGBA
    let secondary: StudioRGBA
    let isDark: Bool

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.visualEffect { effectContent, proxy in
                effectContent.colorEffect(
                    ShaderLibrary.default.architecturalField(
                        .float2(Float(max(proxy.size.width, 1)), Float(max(proxy.size.height, 1))),
                        .float4(accent.r, accent.g, accent.b, accent.a),
                        .float4(secondary.r, secondary.g, secondary.b, secondary.a),
                        .float(isDark ? 1.0 : 0.0)
                    )
                )
            }
        } else {
            content
        }
    }
}

/// Ultra-subtle architectural studio backdrop backed by `architecturalField` in `StudioShaders.metal`.
/// Zero concentric circles, zero target bullseyes, zero idle timers.
public struct ArchitecturalShaderSurface: View {
    @Environment(\.editorialPalette) private var palette

    public let accentColor: Color?
    public let secondaryColor: Color?
    public let baseColor: Color?

    public init(
        accentColor: Color? = nil,
        secondaryColor: Color? = nil,
        baseColor: Color? = nil
    ) {
        self.accentColor = accentColor
        self.secondaryColor = secondaryColor
        self.baseColor = baseColor
    }

    public var body: some View {
        let accent = accentColor?.studioRGBA ?? palette.accentRGBA
        let secondary = secondaryColor?.studioRGBA ?? palette.jadeRGBA

        (baseColor ?? palette.canvas)
            .modifier(
                ArchitecturalFieldModifier(
                    accent: accent,
                    secondary: secondary,
                    isDark: palette.isDark
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Backwards-compatible studio surface delegating strictly to the clean, ring-free `ArchitecturalShaderSurface`.
public struct ConstellationShaderSurface: View {
    public let focus: CGPoint
    public let accentColor: Color?
    public let secondaryColor: Color?
    public let baseColor: Color?
    public let phase: Double

    public init(
        focus: CGPoint = CGPoint(x: 0.5, y: 0.45),
        accentColor: Color? = nil,
        secondaryColor: Color? = nil,
        baseColor: Color? = nil,
        phase: Double = 0.0
    ) {
        self.focus = focus
        self.accentColor = accentColor
        self.secondaryColor = secondaryColor
        self.baseColor = baseColor
        self.phase = phase
    }

    public var body: some View {
        ArchitecturalShaderSurface(
            accentColor: accentColor,
            secondaryColor: secondaryColor,
            baseColor: baseColor
        )
    }
}

// MARK: - Native-Grade Gliding Segmented Control (`matchedGeometryEffect`)

/// Layout style for `StudioSlidingSegmentedControl`.
public enum StudioSegmentedControlStyle: Sendable, Equatable {
    /// Stretches segments evenly across available width (ideal for sidebars & stacked mode bars).
    case fullWidth
    /// Intrinsic-width compact pill capsule (ideal for inline headers & toolbars).
    case compact
}

/// Crisp Apple-studio sliding segmented control with `matchedGeometryEffect` gliding thumb,
/// spring press physics (`EditorialMotion.tactilePress`), and `StudioHaptics.selection()`.
public struct StudioSlidingSegmentedControl<Option: Hashable & Identifiable>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @Namespace private var thumbNamespace

    public let options: [Option]
    @Binding public var selection: Option
    public var style: StudioSegmentedControlStyle
    public var accessibilityTitle: String?
    private let titleProvider: (Option) -> String
    private let systemImageProvider: ((Option) -> String?)?
    private let badgeProvider: ((Option) -> String?)?

    public init(
        options: [Option],
        selection: Binding<Option>,
        style: StudioSegmentedControlStyle = .fullWidth,
        accessibilityTitle: String? = nil,
        title: @escaping (Option) -> String,
        systemImage: ((Option) -> String?)? = nil,
        badge: ((Option) -> String?)? = nil
    ) {
        self.options = options
        self._selection = selection
        self.style = style
        self.accessibilityTitle = accessibilityTitle
        self.titleProvider = title
        self.systemImageProvider = systemImage
        self.badgeProvider = badge
    }

    private var trackFill: Color {
        palette.isDark ? Color(hex: 0x11151D) : palette.linen
    }

    private var thumbFill: Color {
        palette.isDark ? Color(hex: 0x202634) : palette.folio
    }

    private var thumbBorder: Color {
        if palette.isHighContrast {
            return palette.accent
        }
        return palette.isDark ? palette.plateTopRim : palette.hairline
    }

    public var body: some View {
        let visualHeight: CGFloat = style == .fullWidth ? 34 : 30
        let horizontalPadding: CGFloat = style == .fullWidth ? 10 : 12

        HStack(spacing: 2) {
            ForEach(options) { option in
                let isSelected = option == selection
                let labelText = titleProvider(option)
                let iconName = systemImageProvider?(option)
                let badgeText = badgeProvider?(option)

                Button {
                    guard selection != option else { return }
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                        selection = option
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let iconName, !iconName.isEmpty {
                            Image(systemName: iconName)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                .symbolEffect(.bounce.up.byLayer, value: isSelected)
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                        }

                        Text(labelText)
                            .font(
                                EditorialFonts.scaled(
                                    style == .fullWidth ? 13 : 12.5,
                                    weight: EditorialFonts.weight(
                                        for: legibilityWeight,
                                        regular: isSelected ? .semibold : .medium,
                                        bold: .bold
                                    ),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(isSelected ? palette.ink : palette.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)

                        if let badgeText, !badgeText.isEmpty {
                            Text(badgeText)
                                .font(EditorialFonts.monoBadge.monospacedDigit())
                                .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                .contentTransition(.numericText())
                                .animation(
                                    EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                                    value: badgeText
                                )
                        }
                    }
                    .padding(.horizontal, horizontalPadding)
                    .frame(
                        maxWidth: style == .fullWidth ? .infinity : nil,
                        minHeight: visualHeight
                    )
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(thumbFill)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(thumbBorder, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                                )
                                .shadow(
                                    color: Color.black.opacity(palette.isDark ? 0.28 : 0.07),
                                    radius: 3.5,
                                    x: 0,
                                    y: 1
                                )
                                .matchedGeometryEffect(id: "studioSlidingSegmentedThumb", in: thumbNamespace)
                        }
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.92))
                .hoverEffect(.highlight)
                .accessibilityLabel(badgeText.map { "\(labelText)，\($0)" } ?? labelText)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
            value: selection
        )
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(trackFill)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                )
        )
        .frame(maxWidth: style == .fullWidth ? .infinity : nil, minHeight: EditorialMetrics.minTapTarget)
        .fixedSize(horizontal: style == .compact, vertical: false)
        .accessibilityElement(children: .contain)
        .modifier(OptionalAccessibilityLabelModifier(label: accessibilityTitle))
    }
}

private struct OptionalAccessibilityLabelModifier: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label, !label.isEmpty {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

// MARK: - Unified Studio Settings Control (Identical Across All 5 Modules)

/// Single unified Settings button (`设置`) shared across Reader, Reduction, Typeclass, Hackage & Patterns.
/// Styled as a crisp icon-only native iPadOS 26 Liquid Glass toolbar action matching the top-left sidebar toggle
/// and Reader's sibling `涂鸦` (`pencil.tip`) button.
/// Opens the minimal `StudioAppearancePopover` (2 curated surfaces `柔白 / 墨夜` + 1 compact `A- / 标准 / A+` scale + Reader Focus toggle).
public struct StudioAppearanceButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    @State private var isPresented: Bool = false

    public init() {}

    public var body: some View {
        Button {
            StudioHaptics.selection()
            isPresented.toggle()
        } label: {
            Image(systemName: "gearshape")
                .font(.body.weight(.medium))
                .foregroundStyle(isPresented ? palette.accent : palette.ink)
                .accessibilityHidden(true)
        }
        .hoverEffect(.highlight)
        .accessibilityLabel("设置")
        .accessibilityValue("\(palette.theme.displayName)，字号\(store.readerFontScale.displayName)")
        .accessibilityHint("切换柔白或墨夜外观、调节全局字号或开启专注阅读")
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            StudioAppearancePopover()
                .environment(store)
                .environment(\.editorialPalette, palette)
                .environment(\.studioFontScale, store.readerFontScale)
                .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                .presentationCompactAdaptation(.popover)
        }
        .onAppear {
            if store.debugShowAppearancePopover {
                store.debugShowAppearancePopover = false
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    isPresented = true
                }
            }
        }
        .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
            if shouldShow {
                store.debugShowAppearancePopover = false
                isPresented = true
            }
        }
    }
}

/// Minimal, cohesive Apple Books-grade Settings popover (`设置`):
///   1. Two sculpted studio surface swatches (`柔白` | `墨夜`) with spring border/checkmark choreography
///      paired with a velvety 240ms GPU window cross-dissolve around the atomic root commit.
///   2. Compact 3-step global font-scale bar (`A-` | `标准` | `A+`) with `matchedGeometryEffect` gliding pill
///      paired with a gentle 160ms GPU window cross-dissolve around the atomic root commit.
///   3. Native `专注阅读（隐藏侧栏）` toggle shown exclusively in Reader mode (`store.activeMode == .reader`).
public struct StudioAppearancePopover: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var displayedAppearance: ReaderAppearance = .light
    @State private var displayedFontScale: ReaderFontScale = .standard
    @Namespace private var fontScaleNamespace

    public init() {}

    private var focusReadingBinding: Binding<Bool> {
        Binding(
            get: { store.isFocusReadingMode },
            set: { newValue in
                guard store.isFocusReadingMode != newValue else { return }
                StudioHaptics.selection()
                store.isFocusReadingMode = newValue
            }
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header: 设置
            HStack(spacing: 8) {
                Image(systemName: "gearshape")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)

                Text("设置")
                    .font(.headline)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                Text("\(displayedAppearance.displayName) · \(displayedFontScale.displayName)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: displayedAppearance
                    )
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                        value: displayedFontScale
                    )
            }

            HairlineDivider()

            // 1. 外观主题: 2 calm sculpted studio swatches (柔白 | 墨夜) with spring border & checkmark pop
            VStack(alignment: .leading, spacing: 8) {
                Text("外观主题")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)

                HStack(spacing: 12) {
                    ForEach(ReaderAppearance.studioSwatches) { swatch in
                        surfaceSwatchButton(swatch)
                    }
                }
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: displayedAppearance
                )
            }

            HairlineDivider()

            // 2. 全局字号: Direct 3-option selector (A- | 标准 | A+) with gliding matchedGeometryEffect pill
            VStack(alignment: .leading, spacing: 8) {
                Text("全局字号")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)

                HStack(spacing: 3) {
                    fontScaleSegmentButton(
                        title: "A-",
                        targetScale: .compact,
                        fontSize: 14,
                        fontDesign: .serif,
                        accessibilityHintText: "切换为紧凑小字号"
                    )

                    fontScaleSegmentButton(
                        title: "标准",
                        targetScale: .standard,
                        fontSize: 13.5,
                        fontDesign: .default,
                        accessibilityHintText: "切换为标准字号"
                    )

                    fontScaleSegmentButton(
                        title: "A+",
                        targetScale: .large,
                        fontSize: 16.5,
                        fontDesign: .serif,
                        accessibilityHintText: "切换为舒适大字号"
                    )
                }
                .animation(
                    EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                    value: displayedFontScale
                )
                .padding(3)
                .background(
                    Capsule(style: .continuous)
                        .fill(palette.linen)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )
            }

            // 3. 专注阅读 (visible exclusively in 精读 Reader mode)
            if store.activeMode == .reader {
                HairlineDivider()

                Toggle(isOn: focusReadingBinding) {
                    Text("专注阅读（隐藏侧栏）")
                        .font(.subheadline)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                }
                .tint(palette.accent)
                .accessibilityLabel("专注阅读（隐藏侧栏）")
            }
        }
        .padding(16)
        .frame(width: 268)
        .background(palette.elevatedSurface)
        .onAppear {
            displayedAppearance = store.readerAppearance
            displayedFontScale = store.readerFontScale
        }
        .onChange(of: store.readerAppearance) { _, newValue in
            guard displayedAppearance != newValue else { return }
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                displayedAppearance = newValue
            }
        }
        .onChange(of: store.readerFontScale) { _, newValue in
            guard displayedFontScale != newValue else { return }
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                displayedFontScale = newValue
            }
        }
    }

    private func fontScaleSegmentButton(
        title: String,
        targetScale: ReaderFontScale,
        fontSize: CGFloat,
        fontDesign: Font.Design,
        accessibilityHintText: String
    ) -> some View {
        let isSelected = displayedFontScale == targetScale
        let thumbFill = palette.isDark ? Color(hex: 0x202634) : palette.folio

        return Button {
            guard store.readerFontScale != targetScale else { return }
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                displayedFontScale = targetScale
            }
            StudioWindowTransition.crossDissolve(duration: 0.16, reduceMotion: reduceMotion) {
                store.readerFontScale = targetScale
            }
        } label: {
            Text(title)
                .font(.system(size: fontSize, weight: isSelected ? .semibold : .medium, design: fontDesign))
                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget - 6)
                .background {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(thumbFill)
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        palette.isHighContrast ? palette.accent : palette.hairline,
                                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                    )
                            )
                            .shadow(
                                color: Color.black.opacity(palette.isDark ? 0.28 : 0.07),
                                radius: 3.5,
                                x: 0,
                                y: 1
                            )
                            .matchedGeometryEffect(id: "studioAppearanceFontScaleThumb", in: fontScaleNamespace)
                    }
                }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.92))
        .hoverEffect(.highlight)
        .accessibilityLabel(title)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func surfaceSwatchButton(_ appearance: ReaderAppearance) -> some View {
        let isSelected = displayedAppearance == appearance
        let spec = swatchVisuals(for: appearance)

        return Button {
            guard store.readerAppearance != appearance else { return }
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                displayedAppearance = appearance
            }
            StudioWindowTransition.crossDissolve(duration: 0.24, reduceMotion: reduceMotion) {
                store.readerAppearance = appearance
            }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(spec.bg)
                            .frame(height: 54)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.accent : spec.border,
                                        lineWidth: isSelected ? 2 : 0.75
                                    )
                            )

                        VStack(spacing: 4) {
                            Text("λ")
                                .font(.system(size: 18, weight: .semibold, design: .serif))
                                .foregroundStyle(spec.fg)
                            HStack(spacing: 3) {
                                Capsule()
                                    .fill(spec.accent)
                                    .frame(width: 14, height: 2.5)
                                Capsule()
                                    .fill(spec.fg.opacity(0.28))
                                    .frame(width: 10, height: 2.5)
                            }
                        }
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .background(Circle().fill(spec.bg).padding(1))
                            .padding(6)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .scale(scale: 0.6).combined(with: .opacity)
                            )
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 4) {
                    Image(systemName: appearance.iconName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                        .accessibilityHidden(true)

                    Text(appearance.displayName)
                        .font(EditorialFonts.footnote)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.92))
        .hoverEffect(.highlight)
        .accessibilityLabel(appearance.displayName)
        .accessibilityHint("切换\(appearance.displayName)外观主题")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatchVisuals(for appearance: ReaderAppearance) -> (bg: Color, fg: Color, accent: Color, border: Color) {
        switch appearance {
        case .light:
            return (Color(hex: 0xFAF9F6), Color(hex: 0x16171B), Color(hex: 0x2B4ACB), Color(hex: 0x16171B, alpha: 0.14))
        case .dark:
            return (Color(hex: 0x0B0D11), Color(hex: 0xECEDF0), Color(hex: 0x7C9BFF), Color(hex: 0xECEDF0, alpha: 0.18))
        }
    }
}

// MARK: - Static Editorial Brand Mark (Zero Idle Animation)

public struct EditorialStaticBrandMark: View {
    @Environment(\.editorialPalette) private var palette

    public var size: CGFloat

    public init(size: CGFloat = 36) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(palette.accentTint)
            Text("λ")
                .font(.system(size: size * 0.56, weight: .semibold, design: .serif))
                .foregroundStyle(palette.accent)
                .offset(y: -size * 0.02)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified Native iPadOS Sidebar Primitives (`.listStyle(.sidebar)`)

public struct StudioSidebarStyleModifier: ViewModifier {
    @Environment(\.editorialPalette) private var palette
    public let title: String?

    public init(title: String? = nil) {
        self.title = title
    }

    public func body(content: Content) -> some View {
        // Deliberately omits `.navigationTitle` so keep-alive sidebars hosted inside
        // RootShellView's persistent ZStack never emit competing UINavigationItem title preferences.
        content
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(palette.sidebarBackground.ignoresSafeArea())
    }
}

public extension View {
    /// Applies the unified native iPadOS sidebar styling used identically across all 5 workspace sidebars.
    func studioSidebarStyle(title: String? = nil) -> some View {
        modifier(StudioSidebarStyleModifier(title: title))
    }
}

/// Lightweight, pinned native Apple-style search field for all 5 workspace sidebars.
/// Replaces `.searchable` / `UISearchController` so keep-alive tab switches never tear down
/// navigation search bars and typing never triggers `List` header relayout.
/// When left idle and unfocused on the active workspace, gently reveals a crisp 16-bit
/// frosted-rink pixel-art easter egg (`StudioPixelSearchEasterEgg`) that melts away
/// immediately on pointer hover, touch-down, focus, typing, or workspace switch.
public struct StudioSidebarSearchField: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppStateStore.self) private var store: AppStateStore?
    @FocusState private var isFocused: Bool

    @State private var isHovered: Bool = false
    @GestureState private var isPointerDown: Bool = false
    @State private var isEasterEggVisible: Bool = false
    @State private var interactionNonce: Int = 0

    @Binding public var text: String
    public let prompt: String
    public let accessibilityIdentifier: String?
    public let isActiveWorkspace: Bool

    public init(
        text: Binding<String>,
        prompt: String,
        accessibilityIdentifier: String? = nil,
        isActiveWorkspace: Bool = true
    ) {
        self._text = text
        self.prompt = prompt
        self.accessibilityIdentifier = accessibilityIdentifier
        self.isActiveWorkspace = isActiveWorkspace
    }

    private struct IdleTriggerKey: Equatable {
        let canShow: Bool
        let isDebugFast: Bool
        let nonce: Int
    }

    private var isDebugFastEasterEgg: Bool {
        #if DEBUG
        return store?.debugShowPixelEasterEgg ?? false
        #else
        return false
        #endif
    }

    private var debugEasterEggScene: String? {
        #if DEBUG
        return store?.debugPixelEasterEggScene
        #else
        return nil
        #endif
    }

    private var canShowEasterEgg: Bool {
        isActiveWorkspace
            && text.isEmpty
            && !isFocused
            && !isHovered
            && !isPointerDown
            && !reduceMotion
            && scenePhase == .active
    }

    private var idleTriggerKey: IdleTriggerKey {
        IdleTriggerKey(
            canShow: canShowEasterEgg,
            isDebugFast: isDebugFastEasterEgg,
            nonce: interactionNonce
        )
    }

    private func dismissEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }
        guard isEasterEggVisible else { return }
        if reduceMotion || !isActiveWorkspace {
            isEasterEggVisible = false
        } else {
            withAnimation(.easeOut(duration: 0.18)) {
                isEasterEggVisible = false
            }
        }
    }

    public var body: some View {
        let fieldShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(isFocused ? palette.accent : palette.mutedInk)
                .accessibilityHidden(true)
                .onTapGesture {
                    dismissEasterEggImmediately()
                    isFocused = true
                }

            TextField(prompt, text: $text)
                .font(EditorialFonts.scaled(13.5, scale: fontScale))
                .foregroundStyle(palette.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityLabel(prompt)
                .modifier(OptionalAccessibilityIdentifierModifier(identifier: accessibilityIdentifier))

            if !text.isEmpty {
                Button {
                    StudioHaptics.selection()
                    dismissEasterEggImmediately()
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(palette.mutedInk)
                        .frame(minWidth: 28, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("清除搜索")
            }
        }
        .blur(radius: isEasterEggVisible ? 1.15 : 0)
        .opacity(isEasterEggVisible ? 0.68 : 1.0)
        .padding(.horizontal, 10)
        .frame(minHeight: 40)
        .background(
            fieldShape
                .fill(palette.linen)
        )
        .overlay {
            if isEasterEggVisible {
                StudioPixelSearchEasterEgg(
                    isDark: palette.isDark,
                    isHighContrast: palette.isHighContrast,
                    debugScene: debugEasterEggScene
                )
                .clipShape(fieldShape)
                .transition(.opacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .overlay(
            fieldShape
                .strokeBorder(
                    isEasterEggVisible
                        ? (palette.isDark
                            ? Color(hex: 0xB6E1FF).opacity(palette.isHighContrast ? 0.94 : 0.78)
                            : Color(hex: 0x7ABAE8).opacity(palette.isHighContrast ? 0.94 : 0.82))
                        : (isFocused
                            ? palette.accent.opacity(0.65)
                            : (palette.isHighContrast ? palette.structuralRule : palette.hairline)),
                    lineWidth: isEasterEggVisible
                        ? 1.0
                        : (isFocused ? 1.0 : (palette.isHighContrast ? 1.0 : 0.5))
                )
                .allowsHitTesting(false)
        )
        .contentShape(fieldShape)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                dismissEasterEggImmediately()
            } else {
                interactionNonce &+= 1
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isPointerDown) { _, state, _ in
                    if !state {
                        state = true
                    }
                }
                .onEnded { _ in
                    interactionNonce &+= 1
                }
        )
        .onChange(of: isPointerDown) { _, down in
            if down {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: canShowEasterEgg) { _, allowed in
            if !allowed {
                dismissEasterEggImmediately(resetTimer: false)
            }
        }
        .task(id: idleTriggerKey) {
            guard idleTriggerKey.canShow else {
                dismissEasterEggImmediately(resetTimer: false)
                return
            }
            guard !isEasterEggVisible else { return }

            let delayNanoseconds: UInt64 = idleTriggerKey.isDebugFast
                ? 150_000_000
                : 45_000_000_000
            do {
                try await Task.sleep(nanoseconds: delayNanoseconds)
            } catch {
                return
            }
            guard !Task.isCancelled, canShowEasterEgg else { return }
            withAnimation(.easeOut(duration: 0.55)) {
                isEasterEggVisible = true
            }
        }
    }
}

// MARK: - 16-Bit Translucent Frosted Glass Winter Diorama Pixel Easter Egg

/// Translucent frosted-glacier glass overlay + silky 24fps 16-bit winter diorama displayed
/// inside an idle `StudioSidebarSearchField`. Mounts its `TimelineView` strictly while visible
/// (0.0% idle CPU/GPU when hidden) and cycles across 3 continuous Left-Enter → Right-Exit
/// scenes (Hockey Chase, Alpine Skiing, Ice Fishing) over translucent frosted ice glass.
private struct StudioPixelSearchEasterEgg: View {
    let isDark: Bool
    let isHighContrast: Bool
    let debugScene: String?

    @State private var startDate: Date = .now

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        ZStack {
            // Static translucent frosted glacier glass + luminous inner-edge frost rim.
            // Cached statically behind the 24fps Canvas so the soft edge glow never re-blurs per frame.
            StudioFrostedIceBackdrop(
                isDark: isDark,
                isHighContrast: isHighContrast,
                shape: shape
            )

            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                    let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
                    PixelWinterDioramaRenderer.draw(
                        in: &context,
                        size: size,
                        elapsed: elapsed,
                        isDark: isDark,
                        isHighContrast: isHighContrast,
                        debugScene: debugScene
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Static translucent frosted glacier glass with soft luminous inner-edge rim glow
/// so softly blurred underlying search text and icons shine cleanly through the ice.
private struct StudioFrostedIceBackdrop: View {
    let isDark: Bool
    let isHighContrast: Bool
    let shape: RoundedRectangle

    var body: some View {
        let centerAlpha: Double = isDark
            ? (isHighContrast ? 0.54 : 0.42)
            : (isHighContrast ? 0.52 : 0.40)
        let edgeAlpha: Double = isDark
            ? (isHighContrast ? 0.68 : 0.58)
            : (isHighContrast ? 0.66 : 0.58)

        let centerTint = isDark ? Color(hex: 0x0E2236) : Color(hex: 0xCBE4FA)
        let edgeTint = isDark ? Color(hex: 0x1C4264) : Color(hex: 0xA5CDEF)

        ZStack {
            // 1. Vertical translucent glacier wash (more open in center so underlying search prompt shines through)
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: edgeTint.opacity(edgeAlpha * 0.94), location: 0.0),
                        .init(color: centerTint.opacity(centerAlpha), location: 0.34),
                        .init(color: centerTint.opacity(centerAlpha + 0.03), location: 0.68),
                        .init(color: edgeTint.opacity(edgeAlpha), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            // 2. Subtle horizontal perimeter frost thickening near left & right rounded caps
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: edgeTint.opacity(isDark ? 0.30 : 0.28), location: 0.0),
                        .init(color: .clear, location: 0.16),
                        .init(color: .clear, location: 0.84),
                        .init(color: edgeTint.opacity(isDark ? 0.30 : 0.28), location: 1.0),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )

            // 3. Delicate frosted mist clinging to top-right & bottom-left corners
            RadialGradient(
                colors: [
                    (isDark ? Color(hex: 0xD8F0FF) : Color(hex: 0xFFFFFF)).opacity(isDark ? 0.22 : 0.46),
                    .clear,
                ],
                center: .topTrailing,
                startRadius: 2,
                endRadius: 42
            )
            RadialGradient(
                colors: [
                    (isDark ? Color(hex: 0x9ED5FF) : Color(hex: 0xFFFFFF)).opacity(isDark ? 0.16 : 0.36),
                    .clear,
                ],
                center: .bottomLeading,
                startRadius: 2,
                endRadius: 34
            )

            // 4. Luminous frosted inner-edge rim glow feathering softly inward along the rounded border
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: isDark
                            ? [
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.56), location: 0.0),
                                .init(color: Color(hex: 0x9ED5FF).opacity(0.30), location: 0.5),
                                .init(color: Color(hex: 0xC6E8FF).opacity(0.46), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.88), location: 0.0),
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.54), location: 0.5),
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.76), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 5.5
                )
                .blur(radius: 2.6)
                .clipShape(shape)

            // 5. Crisp 1px top/perimeter frost specular highlight
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: isDark
                            ? [
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.58), location: 0.0),
                                .init(color: Color(hex: 0x9ED5FF).opacity(0.24), location: 0.55),
                                .init(color: Color(hex: 0xB8E2FF).opacity(0.40), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.86), location: 0.0),
                                .init(color: Color(hex: 0xDCF0FF).opacity(0.42), location: 0.55),
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.68), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )
        }
        .allowsHitTesting(false)
    }
}

/// Pre-compiled multi-tone 16-bit pixel sprite sheets and zero-allocation 24fps winter diorama renderer.
/// Supports 3 rotating continuous Left-Enter → Right-Exit scenes:
///   1. `hockey`  — Two shaded hockey players passing a glowing `λ` puck across the frosted glass
///   2. `skiing`  — Alpine skier carving S-turns with powder rooster tails & mid-bar air hop
///   3. `fishing` — Bundled angler catching a gleaming silver-cyan fish at a shimmering ice-hole
private enum PixelWinterDioramaRenderer {
    /// Crisp sprite pixel unit: `1.5pt` = exact `3×3` physical pixels on `@2x` iPad Pro Retina.
    private static let px: CGFloat = 1.5
    /// Fine etched glass & trail pixel unit: `1.0pt` = exact `2×2` physical pixels on `@2x` Retina.
    private static let finePx: CGFloat = 1.0
    /// Total duration of each scene slot (`10.0s` continuous action + `0.5s` calm snowfall breath).
    private static let sceneDuration: Double = 10.5

    private enum DioramaScene: Int, Sendable {
        case hockey = 0
        case skiing = 1
        case fishing = 2

        static func parseDebug(_ raw: String?) -> DioramaScene? {
            guard let normalized = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  !normalized.isEmpty else {
                return nil
            }
            switch normalized {
            case "hockey", "skate", "skating":
                return .hockey
            case "ski", "skiing", "alpine":
                return .skiing
            case "fish", "fishing", "angler":
                return .fishing
            default:
                return nil
            }
        }

        /// Mid-action start offset so QA `--debug-pixel-scene=<name>` captures peak choreography.
        var debugMidActionOffset: Double {
            switch self {
            case .hockey: return 3.65
            case .skiing: return 3.35
            case .fishing: return 4.35
            }
        }
    }

    private struct PixelSpan: Sendable {
        let x: Int
        let y: Int
        let length: Int
        let colorKey: UInt8
    }

    private struct PixelSprite: Sendable {
        let width: Int
        let height: Int
        let spans: [PixelSpan]

        static func compile(_ rows: [String]) -> PixelSprite {
            let height = rows.count
            let width = rows.first?.count ?? 0
            var spans: [PixelSpan] = []
            spans.reserveCapacity(width * height / 3)

            for (y, row) in rows.enumerated() {
                let bytes = Array(row.utf8)
                var x = 0
                while x < bytes.count {
                    let key = bytes[x]
                    if key == UInt8(ascii: ".") {
                        x += 1
                        continue
                    }
                    var end = x + 1
                    while end < bytes.count && bytes[end] == key {
                        end += 1
                    }
                    spans.append(PixelSpan(x: x, y: y, length: end - x, colorKey: key))
                    x = end
                }
            }
            return PixelSprite(width: width, height: height, spans: spans)
        }
    }

    private struct SnowflakeSeed: Sendable {
        let xPhase: Double
        let yPhase: Double
        let speedY: Double
        let driftX: Double
        let isForeground: Bool
    }

    // MARK: Pre-Compiled 16-Bit Multi-Tone Sprite Sheets

    /// Scene 1 — Hockey Player 1 (18×14): Indigo-white jersey, helmet with visor highlight,
    /// fluttering cyan scarf, curved wooden hockey stick, 6-frame skating stride + stick swing.
    private static let hockeyIndigoFrames: [PixelSprite] = [
        // Frame 0: Wide right-push stride
        .compile([
            "......KKKK........",
            ".....KBBBBK.......",
            "....KBWWWWbK......",
            "....KSSKSsK.......",
            "..CCKCCCCK........",
            ".cc.KWWWWWK.......",
            "...KBBBBbWK.......",
            "...KBBWWbWKU......",
            "...KBBBBbK.KU.....",
            "....KNNNNK..U.....",
            "...KNN..NNK..u....",
            "..KNK....KNK..u...",
            "..KK......KK..uuK.",
            ".MM........MM.KKK.",
        ]),
        // Frame 1: Compact mid-glide
        .compile([
            "......KKKK........",
            ".....KBBBBK.......",
            "....KBWWWWbK......",
            "....KSSKSsK.......",
            ".ccCKCCCCK........",
            "....KWWWWWK.......",
            "...KBBBBbWK.......",
            "...KBBWWbWKU......",
            "...KBBBBbK.KU.....",
            "....KNNNNK..U.....",
            "....KNNNNK...u....",
            "...KNKKNK.....u...",
            "...KK..KK.....uuK.",
            "..MM....MM....KKK.",
        ]),
        // Frame 2: Forward lean & crossover push
        .compile([
            "..................",
            "......KKKK........",
            ".....KBBBBK.......",
            "....KBWWWWbK......",
            "....KSSKSsK.......",
            "..cCKCCCCK........",
            ".cc.KWWWWWK.......",
            "...KBBBBbWKU......",
            "...KBBWWbK.KU.....",
            "...KBBBBbK..U.....",
            "...KNNKNNK...u....",
            "..KNK..KNK...u....",
            "..KK....KK...uuK..",
            ".MM......MM..KKK..",
        ]),
        // Frame 3: Left-push extension
        .compile([
            "......KKKK........",
            ".....KBBBBK.......",
            "....KBWWWWbK......",
            "....KSSKSsK.......",
            ".CCcKCCCCK........",
            "..c.KWWWWWK.......",
            "...KBBBBbWK.......",
            "...KBBWWbWKU......",
            "...KBBBBbK.KU.....",
            "....KNNNNK..U.....",
            "...KNN.KNN...u....",
            "...KNK..KNK..u....",
            "...KK....KK..uuK..",
            "..MM......MM.KKK..",
        ]),
        // Frame 4: Stick wind-up before pass
        .compile([
            "......KKKK........",
            ".....KBBBBK.......",
            "....KBWWWWbK......",
            "....KSSKSsK.......",
            ".CCcKCCCCK........",
            "cc..KWWWWWK.......",
            "...KBBBBbWK.......",
            "...KBBWWbWK.......",
            "...KBBBBbKUK......",
            "....KNNNNKU.......",
            "...KNN..NNuK......",
            "..KNK....KuK......",
            "..KK.....uuK......",
            ".MM......KKK......",
        ]),
        // Frame 5: Stick pass slap follow-through
        .compile([
            "......KKKK........",
            ".....KBBBBK.......",
            "....KBWWWWbK......",
            "....KSSKSsK.......",
            "..CCKCCCCK........",
            ".cc.KWWWWWK.......",
            "...KBBBBbWK.......",
            "...KBBWWbWKU......",
            "...KBBBBbK..KU....",
            "....KNNNNK...U....",
            "...KNN..NNK...u...",
            "..KNK....KNK...uuK",
            "..KK......KK...KKK",
            ".MM........MM.....",
        ]),
    ]

    /// Scene 1 — Hockey Player 2 (18×14): Crimson-white striped jersey, knit helmet with gold pom,
    /// fluttering amber scarf, curved wooden hockey stick, 6-frame skating stride + stick swing.
    private static let hockeyCrimsonFrames: [PixelSprite] = [
        // Frame 0: Wide push stride
        .compile([
            ".......GG.........",
            ".....KRRRRK.......",
            "....KRWWWWrK......",
            "....KSSKSsK.......",
            "..GGKGGGGK........",
            ".gg.KRRRRrK.......",
            "...KWWWWWWK.......",
            "...KRRWWRrKU......",
            "...KWWWWwK.KU.....",
            "....KddddK..U.....",
            "...Kdd..ddK..u....",
            "..KdK....KdK..u...",
            "..KK......KK..uuK.",
            ".MM........MM.KKK.",
        ]),
        // Frame 1: Compact mid-glide
        .compile([
            ".......GG.........",
            ".....KRRRRK.......",
            "....KRWWWWrK......",
            "....KSSKSsK.......",
            ".ggGKGGGGK........",
            "....KRRRRrK.......",
            "...KWWWWWWK.......",
            "...KRRWWRrKU......",
            "...KWWWWwK.KU.....",
            "....KddddK..U.....",
            "....KddddK...u....",
            "...KdKKdK.....u...",
            "...KK..KK.....uuK.",
            "..MM....MM....KKK.",
        ]),
        // Frame 2: Forward crossover push
        .compile([
            "..................",
            ".......GG.........",
            ".....KRRRRK.......",
            "....KRWWWWrK......",
            "....KSSKSsK.......",
            "..gGKGGGGK........",
            ".gg.KRRRRrK.......",
            "...KWWWWWWKU......",
            "...KRRWWRK.KU.....",
            "...KWWWWwK..U.....",
            "...KddKddK...u....",
            "..KdK..KdK...u....",
            "..KK....KK...uuK..",
            ".MM......MM..KKK..",
        ]),
        // Frame 3: Opposite leg extension
        .compile([
            ".......GG.........",
            ".....KRRRRK.......",
            "....KRWWWWrK......",
            "....KSSKSsK.......",
            ".GGgKGGGGK........",
            "..g.KRRRRrK.......",
            "...KWWWWWWK.......",
            "...KRRWWRrKU......",
            "...KWWWWwK.KU.....",
            "....KddddK..U.....",
            "...Kdd.Kdd...u....",
            "...KdK..KdK..u....",
            "...KK....KK..uuK..",
            "..MM......MM.KKK..",
        ]),
        // Frame 4: Stick wind-up before pass
        .compile([
            ".......GG.........",
            ".....KRRRRK.......",
            "....KRWWWWrK......",
            "....KSSKSsK.......",
            ".GGgKGGGGK........",
            "gg..KRRRRrK.......",
            "...KWWWWWWK.......",
            "...KRRWWRrK.......",
            "...KWWWWwKUK......",
            "....KddddKU.......",
            "...Kdd..dduK......",
            "..KdK....KuK......",
            "..KK.....uuK......",
            ".MM......KKK......",
        ]),
        // Frame 5: Stick pass follow-through
        .compile([
            ".......GG.........",
            ".....KRRRRK.......",
            "....KRWWWWrK......",
            "....KSSKSsK.......",
            "..GGKGGGGK........",
            ".gg.KRRRRrK.......",
            "...KWWWWWWK.......",
            "...KRRWWRrKU......",
            "...KWWWWwK..KU....",
            "....KddddK...U....",
            "...Kdd..ddK...u...",
            "..KdK....KdK...uuK",
            "..KK......KK...KKK",
            ".MM........MM.....",
        ]),
    ]

    /// Glowing Pixel `λ` Puck (7×6), 2-frame crystal shimmer.
    private static let lambdaPuckFrames: [PixelSprite] = [
        .compile([
            "..QQQ..",
            ".qLWqq.",
            "QqqLqqQ",
            "QqLqLqQ",
            "QLqqqLQ",
            ".KqqqK.",
        ]),
        .compile([
            "..IQI..",
            ".qLWqq.",
            "IqqLqqI",
            "QqLqLqQ",
            "ILqqqLI",
            ".KqqqK.",
        ]),
    ]

    /// Scene 2 — Alpine Skier (20×15): Teal-white winter jacket, tinted orange-gold ski goggles,
    /// fluttering 2-tone crimson-gold scarf, angled ski poles & curved racing skis, 6-frame carving/hop cycle.
    private static let skierFrames: [PixelSprite] = [
        // Frame 0: Dynamic forward carve (scarf waving high)
        .compile([
            "........KKKK........",
            ".......KTTWWK.......",
            "......KTTKOGK.......",
            "....RRKTTKSsK.......",
            "..RGrrKWWWWK........",
            ".rG...KTTTTtK.......",
            ".....KTTWWTTK.......",
            "....mKTTTTtKK.......",
            "...m..KNNNNK.m......",
            "..m...KNN.KNK.m.....",
            ".m...KNN...KNK.m....",
            ".....KK.....KK..K...",
            "...KKRRWWWWWWWRRKK..",
            "..KMMMMMMMMMMMMMMK..",
            "...KKKKKKKKKKKKKK...",
        ]),
        // Frame 1: Deep aerodynamic speed tuck
        .compile([
            "....................",
            ".........KKKK.......",
            "........KTTWWK......",
            "....RRGKTTKOGK......",
            ".rGrr..KWWKSsK......",
            "......KTTTTtK.......",
            ".....KTTWWTTK.......",
            "...mmKTTTTtKK.......",
            "..m...KNNNNK........",
            ".m...KNN.KNNK.......",
            ".....KNN..KNK.......",
            ".....KK....KK...K...",
            "...KKRRWWWWWWWRRKK..",
            "..KMMMMMMMMMMMMMMK..",
            "...KKKKKKKKKKKKKK...",
        ]),
        // Frame 2: Edge-shift S-carve (front pole planting)
        .compile([
            "........KKKK........",
            ".......KTTWWK.......",
            "......KTTKOGK.......",
            "...rGRKTTKSsK.......",
            ".RG...KWWWWK........",
            "..rr..KTTTTtK.......",
            ".....KTTWWTTK.......",
            "....mKTTTTtKKm......",
            "...m..KNNNNK..m.....",
            "..m...KNN.KNK..m....",
            ".....KNN...KNK..m...",
            ".....KK.....KK..K...",
            "...KKRRWWWWWWWRRKK..",
            "..KMMMMMMMMMMMMMMK..",
            "...KKKKKKKKKKKKKK...",
        ]),
        // Frame 3: Mid-carve glide (scarf rippling)
        .compile([
            "........KKKK........",
            ".......KTTWWK.......",
            "......KTTKOGK.......",
            "....RGKTTKSsK.......",
            ".rRR..KWWWWK........",
            "...g..KTTTTtK.......",
            ".....KTTWWTTK.......",
            "....mKTTTTtKK.......",
            "...m..KNNNNK.m......",
            "..m...KNN.KNK.m.....",
            ".m....KNN.KNK..m....",
            "......KK...KK...K...",
            "...KKRRWWWWWWWRRKK..",
            "..KMMMMMMMMMMMMMMK..",
            "...KKKKKKKKKKKKKK...",
        ]),
        // Frame 4: Playful mid-bar air hop (tips angled up, poles spread for balance!)
        .compile([
            "........KKKK........",
            ".......KTTWWK.......",
            "......KTTKOGK.......",
            "..RRG.KTTKSsK.......",
            "rGrr..KWWWWK........",
            "....m.KTTTTtK.m.....",
            "...m.KTTWWTTK..m....",
            "..m..KTTTTtKK...m...",
            "......KNNNNK........",
            ".....KNN..KNK....K..",
            ".....KK....KK..KKR..",
            "............KKRWWK..",
            ".....KKRRWWWRRMMK...",
            "..KKRMMMMMMMMKK.....",
            "..KKKKKKKKKK........",
        ]),
        // Frame 5: Cushioned landing compression
        .compile([
            "....................",
            "........KKKK........",
            ".......KTTWWK.......",
            "...RRGKTTKOGK.......",
            ".rrG..KWWKSsK.......",
            ".....KTTTTtK........",
            "....mKTTWWTTKm......",
            "...m.KTTTTtKK.m.....",
            "..m...KNNNNK...m....",
            ".....KNN..KNK...m...",
            "....KNN....KNK......",
            "....KK......KK..K...",
            "..KKRRWWWWWWWRRKK...",
            ".KMMMMMMMMMMMMMMK...",
            "..KKKKKKKKKKKKKK....",
        ]),
    ]

    /// Scene 3 — Bundled Pixel Angler Walking (Empty Bucket, 19×14, 4-frame waddling walk).
    private static let anglerWalkEmptyFrames: [PixelSprite] = [
        // Frame 0: Step left-right
        .compile([
            ".U......WW.........",
            "..U....KTTK........",
            "...U..KTTTTK.......",
            "....UKWWWWWK.......",
            "....KFFSSKSK.......",
            "....KFFFFFFK.......",
            "...KRRRRrRRK.......",
            "...KRRRrRRrK.......",
            "...KRRRRrRFK..MM...",
            "...KFFFFFFFK.KMMK..",
            "....KNNNNNK..KUUuK.",
            "...KNN..NNK..KUuuK.",
            "...KK....KK...KKKK.",
            "..Kdd....ddK.......",
        ]),
        // Frame 1: Mid-waddle bob up
        .compile([
            "U.......WW.........",
            ".U.....KTTK........",
            "..U...KTTTTK.......",
            "...U.KWWWWWK.......",
            "....KFFSSKSK.......",
            "....KFFFFFFK.......",
            "...KRRRRrRRK.......",
            "...KRRRrRRrK.......",
            "...KRRRRrRFK..MM...",
            "...KFFFFFFFK.KMMK..",
            "....KNNNNNK..KUUuK.",
            "....KNNNNNK..KUuuK.",
            "....KK..KK....KKKK.",
            "...Kdd..ddK........",
        ]),
        // Frame 2: Step opposite
        .compile([
            "...................",
            ".U......WW.........",
            "..U....KTTK........",
            "...U..KTTTTK.......",
            "....UKWWWWWK.......",
            "....KFFSSKSK.......",
            "....KFFFFFFK.......",
            "...KRRRRrRRK.......",
            "...KRRRrRRrK..MM...",
            "...KRRRRrRFK.KMMK..",
            "...KFFFFFFFK.KUUuK.",
            "...KNN.KNNK..KUuuK.",
            "...KK...KK....KKKK.",
            "..Kdd...ddK........",
        ]),
        // Frame 3: Compact waddle settle
        .compile([
            ".U......WW.........",
            "..U....KTTK........",
            "...U..KTTTTK.......",
            "....UKWWWWWK.......",
            "....KFFSSKSK.......",
            "....KFFFFFFK.......",
            "...KRRRRrRRK.......",
            "...KRRRrRRrK.......",
            "...KRRRRrRFK..MM...",
            "...KFFFFFFFK.KMMK..",
            "....KNNNNNK..KUUuK.",
            "...KNN.KNNK..KUuuK.",
            "...KK...KK....KKKK.",
            "...Kdd..ddK........",
        ]),
    ]

    /// Scene 3 — Bundled Pixel Angler Exit Walk (Fish Tail Peeking Out of Bucket!, 19×14, 4 frames).
    private static let anglerWalkFishFrames: [PixelSprite] = [
        .compile([
            ".U......WW.........",
            "..U....KTTK........",
            "...U..KTTTTK.......",
            "....UKWWWWWK.......",
            "....KFFSSKSK.......",
            "....KFFFFFFK.......",
            "...KRRRRrRRK...C.C.",
            "...KRRRrRRrK...WCC.",
            "...KRRRRrRFK..MCCK.",
            "...KFFFFFFFK.KMMK..",
            "....KNNNNNK..KUUuK.",
            "...KNN..NNK..KUuuK.",
            "...KK....KK...KKKK.",
            "..Kdd....ddK.......",
        ]),
        .compile([
            "U.......WW.........",
            ".U.....KTTK........",
            "..U...KTTTTK.......",
            "...U.KWWWWWK.......",
            "....KFFSSKSK.......",
            "....KFFFFFFK....C..",
            "...KRRRRrRRK...CCW.",
            "...KRRRrRRrK...CC..",
            "...KRRRRrRFK..MCCK.",
            "...KFFFFFFFK.KMMK..",
            "....KNNNNNK..KUUuK.",
            "....KNNNNNK..KUuuK.",
            "....KK..KK....KKKK.",
            "...Kdd..ddK........",
        ]),
        .compile([
            "...................",
            ".U......WW.........",
            "..U....KTTK........",
            "...U..KTTTTK.......",
            "....UKWWWWWK.......",
            "....KFFSSKSK.......",
            "....KFFFFFFK...C.C.",
            "...KRRRRrRRK...WCC.",
            "...KRRRrRRrK..MCCK.",
            "...KRRRRrRFK.KMMK..",
            "...KFFFFFFFK.KUUuK.",
            "...KNN.KNNK..KUuuK.",
            "...KK...KK....KKKK.",
            "..Kdd...ddK........",
        ]),
        .compile([
            ".U......WW.........",
            "..U....KTTK........",
            "...U..KTTTTK.......",
            "....UKWWWWWK.......",
            "....KFFSSKSK.......",
            "....KFFFFFFK....C..",
            "...KRRRRrRRK...CCW.",
            "...KRRRrRRrK...CC..",
            "...KRRRRrRFK..MCCK.",
            "...KFFFFFFFK.KMMK..",
            "....KNNNNNK..KUUuK.",
            "...KNN.KNNK..KUuuK.",
            "...KK...KK....KKKK.",
            "...Kdd..ddK........",
        ]),
    ]

    /// Scene 3 — Angler Fishing / Casting Pose (21×14, extended rod forward-right, tip at col 20, row 4).
    private static let anglerCastSprite: PixelSprite = .compile([
        "....WW...............",
        "...KTTK..............",
        "..KTTTTK.............",
        "..KWWWWWK............",
        "..KFFSSKSK..........U",
        "..KFFFFFFK........UU.",
        ".KRRRRrRRK......UU...",
        ".KRRRrRRrK....UU.....",
        ".KRRRRrRRFK.UU.......",
        ".KFFFFFFFFKu.........",
        "..KNNNNNNK...........",
        "..KNN..NNK...........",
        "..KK....KK...........",
        ".Kdd....ddK..........",
    ])

    /// Scene 3 — Angler Reeling / Tugging Catch Pose (21×14, leaning back with rod arched high, tip at col 19, row 1).
    private static let anglerReelSprite: PixelSprite = .compile([
        "...WW................",
        "..KTTK.............U.",
        ".KTTTTK...........U..",
        ".KWWWWWK.........U...",
        ".KFFSSKSK.......U....",
        ".KFFFFFFK......U.....",
        ".KRRRRrRRK....U......",
        ".KRRRrRRrK...U.......",
        ".KRRRRrRRFK.u........",
        ".KFFFFFFFFK..........",
        "..KNNNNNNK...........",
        ".KNN...NNK...........",
        ".KK.....KK...........",
        "Kdd.....ddK..........",
    ])

    /// Scene 3 — Wooden Bucket (Empty, 6×6) resting on the ice beside the angler.
    private static let bucketEmptySprite: PixelSprite = .compile([
        "..MM..",
        ".KMMK.",
        "KUUuuK",
        "KUuuuK",
        "KuuuuK",
        ".KKKK.",
    ])

    /// Scene 3 — Wooden Bucket with Gleaming Silver-Cyan Fish Tail Peeking Out (6×8, 2 wiggle frames).
    private static let bucketFishFrames: [PixelSprite] = [
        .compile([
            ".C..C.",
            ".CWCC.",
            ".KCCK.",
            ".KMMK.",
            "KUUuuK",
            "KUuuuK",
            "KuuuuK",
            ".KKKK.",
        ]),
        .compile([
            "..C.C.",
            ".CCWC.",
            ".KCCK.",
            ".KMMK.",
            "KUUuuK",
            "KUuuuK",
            "KuuuuK",
            ".KKKK.",
        ]),
    ]

    /// Scene 3 — Gleaming Silver-Cyan Leaping Pixel Fish (9×5, 2 wiggle frames, facing left toward bucket).
    private static let leapingFishFrames: [PixelSprite] = [
        .compile([
            "..CCCC...",
            ".CCWWC.C.",
            "CKWCWWCCK",
            ".CCcCC.C.",
            "..cc.....",
        ]),
        .compile([
            "..CCCC.C.",
            ".CCWWCC..",
            "CKWCWWCCK",
            ".CCcCCC..",
            "..cc...C.",
        ]),
    ]

    /// Scene 3 — Bright Pixel `!` Bite Exclamation Badge (5×7).
    private static let biteExclamationSprite: PixelSprite = .compile([
        ".KKK.",
        "KGWKK",
        "KGWGK",
        "KGGGK",
        ".KKK.",
        "KGWGK",
        ".KKK.",
    ])

    /// Delicate 1px corner frost crystal dendrite patterns (drawn at `finePx = 1.0pt`, Figure 1 signature).
    private static let cornerFrostLarge: PixelSprite = .compile([
        "................FFfFfF",
        ".............f..F.fFF.",
        "...........f.F.f.FFf..",
        "........f.F.f..FFf..f.",
        ".......F.f..fFF...fF..",
        ".....f..f.FFf...fF....",
        "....f..fFF..f.fF......",
        "..f..fFf...F.F........",
        "....f.....f...........",
        "..f...................",
    ])

    private static let cornerFrostSmall: PixelSprite = .compile([
        "FFfFf...",
        "FfF..f..",
        "f..f....",
        "F.f.....",
        "f.......",
    ])

    /// 14 deterministic gentle drifting snow/frost motes (2 parallax depths).
    private static let snowflakeSeeds: [SnowflakeSeed] = [
        SnowflakeSeed(xPhase: 0.04, yPhase: 0.14, speedY: 3.2, driftX: 2.1, isForeground: true),
        SnowflakeSeed(xPhase: 0.11, yPhase: 0.72, speedY: 2.0, driftX: 1.2, isForeground: false),
        SnowflakeSeed(xPhase: 0.19, yPhase: 0.36, speedY: 3.5, driftX: 2.4, isForeground: true),
        SnowflakeSeed(xPhase: 0.27, yPhase: 0.84, speedY: 2.1, driftX: 1.3, isForeground: false),
        SnowflakeSeed(xPhase: 0.35, yPhase: 0.22, speedY: 3.0, driftX: 2.0, isForeground: true),
        SnowflakeSeed(xPhase: 0.43, yPhase: 0.58, speedY: 1.9, driftX: 1.1, isForeground: false),
        SnowflakeSeed(xPhase: 0.51, yPhase: 0.10, speedY: 3.4, driftX: 2.3, isForeground: true),
        SnowflakeSeed(xPhase: 0.59, yPhase: 0.76, speedY: 2.2, driftX: 1.4, isForeground: false),
        SnowflakeSeed(xPhase: 0.67, yPhase: 0.42, speedY: 3.1, driftX: 2.1, isForeground: true),
        SnowflakeSeed(xPhase: 0.75, yPhase: 0.90, speedY: 2.0, driftX: 1.2, isForeground: false),
        SnowflakeSeed(xPhase: 0.83, yPhase: 0.28, speedY: 2.9, driftX: 1.9, isForeground: true),
        SnowflakeSeed(xPhase: 0.90, yPhase: 0.64, speedY: 2.1, driftX: 1.3, isForeground: false),
        SnowflakeSeed(xPhase: 0.47, yPhase: 0.31, speedY: 2.6, driftX: 1.7, isForeground: false),
        SnowflakeSeed(xPhase: 0.79, yPhase: 0.50, speedY: 3.3, driftX: 2.2, isForeground: true),
    ]

    // MARK: Multi-Tone Winter Palette (Calibrated for Dark & Light Translucent Ice Glass)

    private static func resolveColor(_ key: UInt8, isDark: Bool) -> Color {
        switch key {
        case UInt8(ascii: "K"):
            return isDark ? Color(hex: 0x091423) : Color(hex: 0x152236)
        case UInt8(ascii: "d"):
            return isDark ? Color(hex: 0x22364E) : Color(hex: 0x334B69)
        case UInt8(ascii: "W"):
            return Color(hex: 0xFFFFFF)
        case UInt8(ascii: "w"):
            return Color(hex: 0xD8ECFF)
        case UInt8(ascii: "I"):
            return isDark ? Color(hex: 0xA8E8FF) : Color(hex: 0x70C8F2)
        case UInt8(ascii: "S"):
            return Color(hex: 0xFFD9B5)
        case UInt8(ascii: "s"):
            return Color(hex: 0xDF9E72)
        case UInt8(ascii: "B"):
            return Color(hex: 0x6B78FF)
        case UInt8(ascii: "b"):
            return Color(hex: 0x3B44B0)
        case UInt8(ascii: "N"):
            return Color(hex: 0x1F2859)
        case UInt8(ascii: "R"):
            return Color(hex: 0xF24459)
        case UInt8(ascii: "r"):
            return Color(hex: 0xA61C31)
        case UInt8(ascii: "T"):
            return isDark ? Color(hex: 0x2ED6C8) : Color(hex: 0x139B92)
        case UInt8(ascii: "t"):
            return isDark ? Color(hex: 0x137C7E) : Color(hex: 0x0C6064)
        case UInt8(ascii: "G"):
            return Color(hex: 0xFFD654)
        case UInt8(ascii: "g"):
            return Color(hex: 0xC68216)
        case UInt8(ascii: "O"):
            return Color(hex: 0xFF7B26)
        case UInt8(ascii: "U"):
            return Color(hex: 0xD89A58)
        case UInt8(ascii: "u"):
            return Color(hex: 0x8A5226)
        case UInt8(ascii: "F"):
            return Color(hex: 0xF5E7D2)
        case UInt8(ascii: "M"):
            return isDark ? Color(hex: 0xE8F5FF) : Color(hex: 0x4E6A8A)
        case UInt8(ascii: "m"):
            return isDark ? Color(hex: 0x90ADC9) : Color(hex: 0x334C6B)
        case UInt8(ascii: "C"):
            return isDark ? Color(hex: 0x5FF0FF) : Color(hex: 0x0EA5C6)
        case UInt8(ascii: "c"):
            return isDark ? Color(hex: 0x1D98BC) : Color(hex: 0x0B6C8C)
        case UInt8(ascii: "L"):
            return Color(hex: 0xFFFFFF)
        case UInt8(ascii: "Q"):
            return isDark ? Color(hex: 0x45D4FF) : Color(hex: 0x0284C7)
        case UInt8(ascii: "q"):
            return isDark ? Color(hex: 0x1D4ED8) : Color(hex: 0x1E40AF)
        case UInt8(ascii: "f"):
            return isDark ? Color(hex: 0x9ED5FF).opacity(0.32) : Color(hex: 0xFFFFFF).opacity(0.56)
        default:
            return .clear
        }
    }

    /// Separate frost-crystal color resolver so `F`/`f` on corner dendrites stay delicate translucent ice.
    private static func resolveFrostColor(_ key: UInt8, isDark: Bool) -> Color {
        switch key {
        case UInt8(ascii: "F"):
            return isDark ? Color(hex: 0xE4F4FF).opacity(0.46) : Color(hex: 0xFFFFFF).opacity(0.76)
        case UInt8(ascii: "f"):
            return isDark ? Color(hex: 0x9ED5FF).opacity(0.26) : Color(hex: 0xE6F4FF).opacity(0.48)
        default:
            return .clear
        }
    }

    // MARK: Top-Level Frame Entry Point

    static func draw(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: Double,
        isDark: Bool,
        isHighContrast: Bool,
        debugScene: String?
    ) {
        guard size.width >= 96, size.height >= 26 else { return }

        // 1. Etched 1px pixel ice cracks & branching corner frost crystals (Figure 1 texture)
        drawGlassFrostAndCracks(in: &context, size: size, isDark: isDark, isHighContrast: isHighContrast)

        // 2. Background parallax snow motes
        drawSnowflakes(in: &context, size: size, elapsed: elapsed, isDark: isDark, foreground: false)

        // 3. Active rotating scene (continuous Left-Enter → Choreography → Right-Exit)
        let activeScene: DioramaScene
        let localT: Double
        if let forced = DioramaScene.parseDebug(debugScene) {
            activeScene = forced
            localT = (elapsed + forced.debugMidActionOffset).truncatingRemainder(dividingBy: sceneDuration)
        } else {
            let fullCycle = sceneDuration * 3.0
            let cycleT = elapsed.truncatingRemainder(dividingBy: fullCycle)
            let index = min(max(Int(floor(cycleT / sceneDuration)), 0), 2)
            activeScene = DioramaScene(rawValue: index) ?? .hockey
            localT = cycleT - Double(index) * sceneDuration
        }

        switch activeScene {
        case .hockey:
            drawHockeyScene(in: &context, size: size, localT: localT, isDark: isDark)
        case .skiing:
            drawSkiingScene(in: &context, size: size, localT: localT, isDark: isDark)
        case .fishing:
            drawFishingScene(in: &context, size: size, localT: localT, isDark: isDark)
        }

        // 4. Foreground delicate drifting snow motes
        drawSnowflakes(in: &context, size: size, elapsed: elapsed, isDark: isDark, foreground: true)
    }

    // MARK: Etched 1px Ice Cracks & Corner Frost Crystals (Figure 1)

    private static func drawGlassFrostAndCracks(
        in context: inout GraphicsContext,
        size: CGSize,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        let w = size.width
        let h = size.height

        // Delicate 1px branching frost crystals hugging the corners (especially top-right like Figure 1)
        drawFrostSprite(
            cornerFrostLarge,
            in: &context,
            originX: snapToRetina(w - CGFloat(cornerFrostLarge.width) * finePx - 2),
            originY: 1,
            flipX: false,
            flipY: false,
            isDark: isDark
        )
        drawFrostSprite(
            cornerFrostSmall,
            in: &context,
            originX: 2,
            originY: 2,
            flipX: false,
            flipY: false,
            isDark: isDark
        )
        drawFrostSprite(
            cornerFrostSmall,
            in: &context,
            originX: 2,
            originY: snapToRetina(h - CGFloat(cornerFrostSmall.height) * finePx - 2),
            flipX: false,
            flipY: true,
            isDark: isDark
        )

        // 3 fine stepped 1px diagonal pixel ice-cracks across the glass surface
        let primaryCrackAlpha: Double = isDark
            ? (isHighContrast ? 0.56 : 0.44)
            : (isHighContrast ? 0.78 : 0.64)
        let secondaryCrackAlpha: Double = primaryCrackAlpha * 0.62
        let crackBase = isDark ? Color(hex: 0xDCF2FF) : Color(hex: 0xFFFFFF)

        // Crack 1: Left-edge shallow fracture angling slightly down-right + tiny upper fork
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: 1, y: h * 0.58),
            to: CGPoint(x: w * 0.21, y: h * 0.76),
            color: crackBase.opacity(primaryCrackAlpha),
            seed: 1
        )
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.08, y: h * 0.64),
            to: CGPoint(x: w * 0.13, y: h * 0.55),
            color: crackBase.opacity(secondaryCrackAlpha),
            seed: 2
        )

        // Crack 2: Mid-left steeper diagonal fracture descending to bottom frost edge
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.36, y: h * 0.46),
            to: CGPoint(x: w * 0.415, y: h - 1),
            color: crackBase.opacity(primaryCrackAlpha * 0.92),
            seed: 3
        )

        // Crack 3: Upper-right long diagonal hairline + companion upper-mid fracture
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.89, y: 1),
            to: CGPoint(x: w * 0.74, y: h * 0.40),
            color: crackBase.opacity(primaryCrackAlpha * 0.95),
            seed: 4
        )
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.59, y: 1),
            to: CGPoint(x: w * 0.645, y: h * 0.52),
            color: crackBase.opacity(secondaryCrackAlpha),
            seed: 5
        )
    }

    // MARK: Scene 1 — Hockey Chase (`hockey`)

    private static func hockeyPlayer1Pose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> (x: CGFloat, y: CGFloat, active: Bool) {
        let margin: CGFloat = 34.0
        guard t >= 0.0 && t <= 8.45 else {
            return (t < 0 ? -margin : width + margin, iceBaseY - 3.6, false)
        }
        let u = clamp01(t / 8.4)
        let s = u + 0.018 * sin(u * 4.0 * .pi)
        let x = -margin + (width + 2.0 * margin) * CGFloat(s)
        let y = (iceBaseY - 3.6) + CGFloat(2.0 * sin(u * 3.0 * .pi))
        return (x, y, true)
    }

    private static func hockeyPlayer2Pose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> (x: CGFloat, y: CGFloat, active: Bool) {
        let margin: CGFloat = 34.0
        guard t >= 1.45 && t <= 9.95 else {
            return (t < 1.45 ? -margin : width + margin, iceBaseY - 0.6, false)
        }
        let u = clamp01((t - 1.45) / 8.45)
        let s = u - 0.018 * sin(u * 4.0 * .pi)
        let x = -margin + (width + 2.0 * margin) * CGFloat(s)
        let y = (iceBaseY - 0.6) - CGFloat(1.8 * sin(u * 3.0 * .pi))
        return (x, y, true)
    }

    private static func drawHockeyScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 10.0 else { return } // Calm 0.5s snowfall breath after full right-exit

        let w = size.width
        let iceBaseY = size.height - 4.5
        let spriteH = CGFloat(hockeyIndigoFrames[0].height) * px

        let p1 = hockeyPlayer1Pose(at: localT, width: w, iceBaseY: iceBaseY)
        let p2 = hockeyPlayer2Pose(at: localT, width: w, iceBaseY: iceBaseY)

        // 1. Delicate 1px analytical curved dual-blade skate wakes behind both skaters
        drawHockeySkateTrail(
            in: &context,
            localT: localT,
            width: w,
            iceBaseY: iceBaseY,
            isDark: isDark,
            pose: hockeyPlayer1Pose
        )
        drawHockeySkateTrail(
            in: &context,
            localT: localT,
            width: w,
            iceBaseY: iceBaseY,
            isDark: isDark,
            pose: hockeyPlayer2Pose
        )

        // 2. Compute `λ` puck passing choreography between Player 1 and Player 2 stick blades
        let p1Blade = CGPoint(x: p1.x + 15.0 * px, y: p1.y - 1.5)
        let p2Blade = CGPoint(x: p2.x + 15.0 * px, y: p2.y - 1.5)

        let puckPos: CGPoint
        let puckVelocityX: CGFloat
        let puckInFlight: Bool
        let p1Swinging: Bool
        let p2Swinging: Bool

        if localT < 1.85 {
            puckPos = p1Blade
            puckVelocityX = 0
            puckInFlight = false
            p1Swinging = localT > 1.65
            p2Swinging = false
        } else if localT < 2.75 {
            let f = easeOutQuad((localT - 1.85) / 0.90)
            puckPos = lerpPoint(p1Blade, p2Blade, CGFloat(f))
            puckVelocityX = p2Blade.x - p1Blade.x
            puckInFlight = true
            p1Swinging = localT < 2.15
            p2Swinging = false
        } else if localT < 3.45 {
            puckPos = p2Blade
            puckVelocityX = 0
            puckInFlight = false
            p1Swinging = false
            p2Swinging = localT > 3.25
        } else if localT < 4.55 {
            let f = easeOutQuad((localT - 3.45) / 1.10)
            puckPos = lerpPoint(p2Blade, p1Blade, CGFloat(f))
            puckVelocityX = p1Blade.x - p2Blade.x
            puckInFlight = true
            p1Swinging = false
            p2Swinging = localT < 3.75
        } else if localT < 5.20 {
            puckPos = p1Blade
            puckVelocityX = 0
            puckInFlight = false
            p1Swinging = localT > 5.00
            p2Swinging = false
        } else if localT < 6.20 {
            let f = easeOutQuad((localT - 5.20) / 1.00)
            puckPos = lerpPoint(p1Blade, p2Blade, CGFloat(f))
            puckVelocityX = p2Blade.x - p1Blade.x
            puckInFlight = true
            p1Swinging = localT < 5.50
            p2Swinging = false
        } else if localT < 6.75 {
            puckPos = p2Blade
            puckVelocityX = 0
            puckInFlight = false
            p1Swinging = false
            p2Swinging = localT > 6.55
        } else if localT < 7.65 {
            let f = easeOutQuad((localT - 6.75) / 0.90)
            puckPos = lerpPoint(p2Blade, p1Blade, CGFloat(f))
            puckVelocityX = p1Blade.x - p2Blade.x
            puckInFlight = true
            p1Swinging = false
            p2Swinging = localT < 7.05
        } else {
            puckPos = p1Blade
            puckVelocityX = 0
            puckInFlight = false
            p1Swinging = false
            p2Swinging = false
        }

        let strideTick = Int(floor(localT * 8.0))
        let p1Frame = p1Swinging ? (localT.truncatingRemainder(dividingBy: 0.4) < 0.2 ? 4 : 5) : (strideTick % 4)
        let p2Frame = p2Swinging ? (localT.truncatingRemainder(dividingBy: 0.4) < 0.2 ? 4 : 5) : ((strideTick + 2) % 4)

        // 3. Draw depth-sorted skaters (back lane first, front lane second) with shadows & ice spray
        func drawP1(in context: inout GraphicsContext) {
            guard p1.active else { return }
            let drawX = snapToRetina(p1.x)
            let drawY = snapToRetina(p1.y - spriteH)
            drawContactShadow(in: &context, centerX: drawX + 8.5 * px, baselineY: p1.y, radiusX: 8.5, isDark: isDark)
            drawSprite(hockeyIndigoFrames[p1Frame], in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
            if strideTick % 2 == 0 {
                drawIceSpraySparks(in: &context, originX: drawX + 1.5, baselineY: p1.y - 1.5, directionX: -1, phase: localT, isDark: isDark)
            }
        }
        func drawP2(in context: inout GraphicsContext) {
            guard p2.active else { return }
            let drawX = snapToRetina(p2.x)
            let drawY = snapToRetina(p2.y - spriteH)
            drawContactShadow(in: &context, centerX: drawX + 8.5 * px, baselineY: p2.y, radiusX: 8.5, isDark: isDark)
            drawSprite(hockeyCrimsonFrames[p2Frame], in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
            if (strideTick + 1) % 2 == 0 {
                drawIceSpraySparks(in: &context, originX: drawX + 1.5, baselineY: p2.y - 1.5, directionX: -1, phase: localT + 0.3, isDark: isDark)
            }
        }

        if p1.y <= p2.y {
            drawP1(in: &context)
            drawP2(in: &context)
        } else {
            drawP2(in: &context)
            drawP1(in: &context)
        }

        // 4. Glowing Pixel `λ` Puck + luminous cyan streak when passing
        if p1.active || p2.active {
            let puckFrame = Int(floor(localT * 5.0)) % 2
            let puckSprite = lambdaPuckFrames[puckFrame]
            let puckW = CGFloat(puckSprite.width) * px
            let puckH = CGFloat(puckSprite.height) * px
            let pxOrigin = snapToRetina(puckPos.x - puckW * 0.5)
            let pyOrigin = snapToRetina(puckPos.y - puckH + 1.0)

            if puckInFlight {
                let dir: CGFloat = puckVelocityX >= 0 ? -1.0 : 1.0
                for step in 1...4 {
                    let tx = snapToRetina(puckPos.x + dir * CGFloat(step) * 3.5)
                    let ty = snapToRetina(puckPos.y - 2.5 - CGFloat(step % 2))
                    if tx >= 0 && tx < w {
                        let alpha = 0.80 - Double(step) * 0.16
                        let trailColor = isDark
                            ? Color(hex: 0x7CE4FF).opacity(alpha)
                            : Color(hex: 0x0EA5E9).opacity(alpha)
                        fillFinePixel(in: &context, x: tx, y: ty, width: 2.0, height: 1.0, color: trailColor)
                    }
                }
            }

            drawContactShadow(in: &context, centerX: puckPos.x, baselineY: puckPos.y + 0.5, radiusX: 4.5, isDark: isDark)
            drawSprite(puckSprite, in: &context, originX: pxOrigin, originY: pyOrigin, maxWidth: w, flipX: false, isDark: isDark)
        }
    }

    private static func drawHockeySkateTrail(
        in context: inout GraphicsContext,
        localT: Double,
        width: CGFloat,
        iceBaseY: CGFloat,
        isDark: Bool,
        pose: (Double, CGFloat, CGFloat) -> (x: CGFloat, y: CGFloat, active: Bool)
    ) {
        let trailColorBase = isDark ? Color(hex: 0xBEE8FF) : Color(hex: 0xFFFFFF)
        let samples = 18
        for i in 1...samples {
            let dt = Double(i) * 0.055
            let sampleT = localT - dt
            guard sampleT > 0 else { break }
            let pt = pose(sampleT, width, iceBaseY)
            guard pt.active else { continue }
            let tx = snapToRetina(pt.x + 6.0 * px)
            guard tx >= 0 && tx < width else { continue }

            let fade = 1.0 - (Double(i) / Double(samples + 1))
            let alpha = fade * (isDark ? 0.44 : 0.66)
            // Delicate twin parallel 1px blade streaks just like Figure 1
            fillFinePixel(in: &context, x: tx, y: snapToRetina(pt.y - 1.0), width: 2.0, height: 1.0, color: trailColorBase.opacity(alpha))
            fillFinePixel(in: &context, x: tx - 2.0, y: snapToRetina(pt.y + 0.5), width: 1.5, height: 1.0, color: trailColorBase.opacity(alpha * 0.72))
        }
    }

    // MARK: Scene 2 — Alpine Skiing (`skiing`)

    private static func skierPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> (x: CGFloat, groundY: CGFloat, hopHeight: CGFloat, active: Bool) {
        let margin: CGFloat = 36.0
        guard t >= 0.0 && t <= 9.85 else {
            return (t < 0 ? -margin : width + margin, iceBaseY - 2.0, 0, false)
        }
        let u = clamp01(t / 9.8)
        let s = u + 0.016 * sin(u * 2.0 * .pi)
        let x = -margin + (width + 2.0 * margin) * CGFloat(s)
        let groundY = (iceBaseY - 2.2) + CGFloat(3.0 * sin(u * 4.5 * .pi))

        // Playful mid-bar air hop during t ∈ [4.20, 5.30]
        let hopHeight: CGFloat
        if t >= 4.20 && t <= 5.30 {
            let phase = (t - 4.20) / 1.10
            hopHeight = CGFloat(7.2 * sin(phase * .pi))
        } else {
            hopHeight = 0
        }
        return (x, groundY, hopHeight, true)
    }

    private static func drawSkiingScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 10.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let pose = skierPose(at: localT, width: w, iceBaseY: iceBaseY)
        guard pose.active else { return }

        // 1. Analytical twin carved ski tracks curving across the ice (breaks cleanly while airborne!)
        let trackBase = isDark ? Color(hex: 0xC8ECFF) : Color(hex: 0xFFFFFF)
        let samples = 24
        for i in 1...samples {
            let sampleT = localT - Double(i) * 0.055
            guard sampleT > 0 else { break }
            let past = skierPose(at: sampleT, width: w, iceBaseY: iceBaseY)
            guard past.active, past.hopHeight < 0.6 else { continue }
            let tx = snapToRetina(past.x + 8.0 * px)
            guard tx >= 0 && tx < w else { continue }

            let fade = 1.0 - (Double(i) / Double(samples + 1))
            let alpha = fade * (isDark ? 0.50 : 0.74)
            fillFinePixel(in: &context, x: tx, y: snapToRetina(past.groundY - 1.5), width: 2.5, height: 1.0, color: trackBase.opacity(alpha))
            fillFinePixel(in: &context, x: tx, y: snapToRetina(past.groundY + 0.5), width: 2.5, height: 1.0, color: trackBase.opacity(alpha * 0.80))
        }

        // 2. Choose dynamic skier frame (carving S-turns, tuck, air-hop, landing compression)
        let frameIndex: Int
        if pose.hopHeight > 1.0 {
            frameIndex = 4 // Airborne spread-ski hop!
        } else if localT >= 5.30 && localT <= 5.68 {
            frameIndex = 5 // Cushioned landing compression
        } else if localT < 1.2 || localT > 8.2 {
            frameIndex = 1 // Aerodynamic downhill entry/exit tuck
        } else {
            let carveTick = Int(floor(localT * 7.5)) % 4
            frameIndex = carveTick
        }

        let sprite = skierFrames[frameIndex]
        let spriteH = CGFloat(sprite.height) * px
        let drawX = snapToRetina(pose.x)
        let drawY = snapToRetina(pose.groundY - spriteH - pose.hopHeight)

        // 3. Ground contact shadow oval (stays on the ice and softly shrinks during the air hop!)
        let shadowScale = max(0.55, 1.0 - Double(pose.hopHeight) * 0.055)
        drawContactShadow(
            in: &context,
            centerX: drawX + 10.0 * px,
            baselineY: pose.groundY,
            radiusX: 10.5 * CGFloat(shadowScale),
            opacityScale: shadowScale,
            isDark: isDark
        )

        // 4. Frothy pixel snow-powder rooster tail behind the skis when carving on ice
        if pose.hopHeight < 0.5 {
            let powderBase = isDark ? Color(hex: 0xE6F7FF) : Color(hex: 0xFFFFFF)
            let tick = localT * 18.0
            for p in 0..<6 {
                let phase = (tick + Double(p) * 1.15).truncatingRemainder(dividingBy: 5.0)
                let dist = CGFloat(phase) * 2.8 + 1.5
                let lift = CGFloat(sin(phase / 5.0 * .pi)) * 4.2 + CGFloat(p % 2) * 1.2
                let sx = snapToRetina(drawX + 3.0 - dist)
                let sy = snapToRetina(pose.groundY - 1.5 - lift)
                if sx >= 0 && sx < w {
                    let alpha = max(0, (1.0 - phase / 5.0) * (isDark ? 0.82 : 0.94))
                    let pSize: CGFloat = (p % 2 == 0) ? 1.5 : 1.0
                    fillFinePixel(in: &context, x: sx, y: sy, width: pSize, height: pSize, color: powderBase.opacity(alpha))
                }
            }
        }

        // 5. Crisp landing snow-powder burst right as the skier touches down at t = 5.30..5.85s
        if localT >= 5.30 && localT <= 5.88 {
            let bp = (localT - 5.30) / 0.58
            let burstBase = isDark ? Color(hex: 0xF0FAFF) : Color(hex: 0xFFFFFF)
            let alpha = max(0, (1.0 - bp) * 0.92)
            let angles: [Double] = [-2.6, -2.1, -1.7, -1.2, -0.7, -0.35]
            for (idx, ang) in angles.enumerated() {
                let radius = CGFloat(bp * 12.0 + Double(idx % 2) * 2.0)
                let bx = snapToRetina(drawX + 9.5 * px + CGFloat(cos(ang)) * radius)
                let by = snapToRetina(pose.groundY - 1.0 + CGFloat(sin(ang)) * radius * 0.65)
                if bx >= 0 && bx < w {
                    fillFinePixel(in: &context, x: bx, y: by, width: 1.5, height: 1.5, color: burstBase.opacity(alpha))
                }
            }
        }

        // 6. Draw Alpine Skier sprite
        drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
    }

    // MARK: Scene 3 — Ice Fishing (`fishing`)

    private static func drawFishingScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 10.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let margin: CGFloat = 34.0

        // Position angler & shimmering ice-hole harmoniously inside the search pill width
        let stopX = snapToRetina(min(max(w * 0.38, 46.0), w - 82.0))
        let holeCenterX = snapToRetina(stopX + 38.0)
        let holeCenterY = snapToRetina(iceBaseY - 1.5)
        let groundedBucketX = snapToRetina(stopX - 11.5)

        // 1. Subtle translucent pixel ice-hole that gently shimmers open & later refrosts
        let holeAlpha: Double
        if localT < 0.85 {
            holeAlpha = 0
        } else if localT < 1.85 {
            holeAlpha = easeOutQuad((localT - 0.85) / 1.0)
        } else if localT < 8.10 {
            holeAlpha = 1.0
        } else if localT < 9.45 {
            holeAlpha = 1.0 - easeOutQuad((localT - 8.10) / 1.35)
        } else {
            holeAlpha = 0
        }

        if holeAlpha > 0.01 {
            drawPixelIceHole(
                in: &context,
                centerX: holeCenterX,
                centerY: holeCenterY,
                alpha: holeAlpha,
                localT: localT,
                isDark: isDark
            )
        }

        let walkTick = Int(floor(localT * 6.5)) % 4
        let fishWiggleTick = Int(floor(localT * 7.0)) % 2

        // 2. Phase choreography: Left-Enter -> Cast & Bob -> Bite & Leap Catch -> Joy Hop -> Right-Exit
        if localT < 2.00 {
            // Phase A: Warm bundled angler waddles smoothly IN from offscreen left
            let p = easeOutQuad(localT / 2.00)
            let x = snapToRetina(-margin + (stopX + margin) * CGFloat(p))
            let sprite = anglerWalkEmptyFrames[walkTick]
            let drawY = snapToRetina(iceBaseY - CGFloat(sprite.height) * px)
            drawBootFootprints(in: &context, upToX: x + 4.0, fromX: max(2.0, x - 34.0), baselineY: iceBaseY, isDark: isDark)
            drawContactShadow(in: &context, centerX: x + 8.5 * px, baselineY: iceBaseY, radiusX: 9.0, isDark: isDark)
            drawSprite(sprite, in: &context, originX: x, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
        } else if localT < 7.10 {
            // Phase B: Fishing beside the ice-hole (2.0..4.3 wait, 4.3..4.95 bite, 4.95..6.20 leap catch, 6.20..7.10 hop)
            let isBite = localT >= 4.30 && localT < 4.95
            let isReeling = localT >= 4.95 && localT < 6.20
            let isCelebrating = localT >= 6.20
            let fishLandedInBucket = localT >= 6.15

            // Joyful celebration hop (2 quick happy bounces!)
            let hopOffset: CGFloat
            if isCelebrating {
                let hp = (localT - 6.20) / 0.90
                hopOffset = CGFloat(abs(sin(hp * 2.0 * .pi)) * 3.4)
            } else {
                hopOffset = 0
            }

            let anglerSprite = (isBite || isReeling) ? anglerReelSprite : anglerCastSprite
            let anglerY = snapToRetina(iceBaseY - CGFloat(anglerSprite.height) * px - hopOffset)

            // Draw grounded wooden bucket beside angler's left boot
            let bucketSprite = fishLandedInBucket ? bucketFishFrames[fishWiggleTick] : bucketEmptySprite
            let bucketY = snapToRetina(iceBaseY - CGFloat(bucketSprite.height) * px)
            drawContactShadow(in: &context, centerX: groundedBucketX + 3.0 * px, baselineY: iceBaseY, radiusX: 4.5, isDark: isDark)
            drawSprite(bucketSprite, in: &context, originX: groundedBucketX, originY: bucketY, maxWidth: w, flipX: false, isDark: isDark)

            // Draw Angler
            drawContactShadow(in: &context, centerX: stopX + 6.5 * px, baselineY: iceBaseY, radiusX: 8.5, isDark: isDark)
            drawSprite(anglerSprite, in: &context, originX: stopX, originY: anglerY, maxWidth: w, flipX: false, isDark: isDark)

            // Fishing line & bobber while casting / waiting / bite
            let rodTipX: CGFloat = (isBite || isReeling) ? (stopX + 19.5 * px) : (stopX + 20.5 * px)
            let rodTipY: CGFloat = (isBite || isReeling) ? (anglerY + 1.5 * px) : (anglerY + 4.5 * px)

            if localT < 4.95 {
                let bobDip: CGFloat = isBite
                    ? CGFloat(2.0 + sin((localT - 4.30) * 32.0) * 1.2)
                    : CGFloat(sin(localT * 4.5) * 0.9)
                let lineEndY = snapToRetina(holeCenterY - 0.5 + bobDip)
                let lineColor = isDark
                    ? Color(hex: 0xD8F2FF).opacity(0.68)
                    : Color(hex: 0x263E59).opacity(0.65)
                drawSteppedLine(
                    in: &context,
                    from: CGPoint(x: rodTipX, y: rodTipY),
                    to: CGPoint(x: holeCenterX, y: lineEndY),
                    color: lineColor
                )

                // Tiny red-and-white pixel bobber floating on water surface
                if !isBite || sin((localT - 4.30) * 28.0) > -0.2 {
                    fillFinePixel(in: &context, x: holeCenterX - 1.0, y: lineEndY - 2.0, width: 2.0, height: 1.5, color: Color(hex: 0xF24459))
                    fillFinePixel(in: &context, x: holeCenterX - 1.0, y: lineEndY - 0.5, width: 2.0, height: 1.0, color: Color(hex: 0xFFFFFF))
                }
            }

            // Bright `!` exclamation flash above angler's beanie on bite & start of reel!
            if localT >= 4.30 && localT < 5.35 {
                let popY = CGFloat(sin(min(1.0, (localT - 4.30) / 0.25) * .pi * 0.5)) * 2.0
                let exX = snapToRetina(stopX + 2.5 * px)
                let exY = snapToRetina(max(1.5, anglerY - 7.5 * px - popY + 3.0))
                drawSprite(biteExclamationSprite, in: &context, originX: exX, originY: exY, maxWidth: w, flipX: false, isDark: isDark)
            }

            // Gleaming silver-cyan pixel fish leaping out of the ice-hole into the wooden bucket!
            if isReeling {
                let lp = clamp01((localT - 4.95) / 1.20)
                let startPt = CGPoint(x: holeCenterX, y: holeCenterY - 1.0)
                let endPt = CGPoint(x: groundedBucketX + 3.0 * px, y: iceBaseY - 7.5)
                let fishX = snapToRetina(startPt.x + (endPt.x - startPt.x) * CGFloat(lp))
                let arcLift = CGFloat(sin(lp * .pi) * 14.5)
                let fishY = snapToRetina(startPt.y + (endPt.y - startPt.y) * CGFloat(lp) - arcLift)

                // Taut curved fishing line following the leaping fish
                let lineColor = isDark
                    ? Color(hex: 0xD8F2FF).opacity(0.62)
                    : Color(hex: 0x263E59).opacity(0.58)
                drawSteppedLine(
                    in: &context,
                    from: CGPoint(x: rodTipX, y: rodTipY),
                    to: CGPoint(x: fishX + 2.0, y: fishY + 2.0),
                    color: lineColor
                )

                // Leaping pixel water droplets bursting from the ice-hole!
                if lp < 0.72 {
                    let dropPhase = lp / 0.72
                    let dropColor = isDark
                        ? Color(hex: 0x9EEBFF).opacity(max(0, 1.0 - dropPhase))
                        : Color(hex: 0x38BDF8).opacity(max(0, 1.0 - dropPhase))
                    let offsets: [(CGFloat, CGFloat)] = [(-8, -7), (-4, -10), (1, -11), (5, -9), (9, -6)]
                    for (dx, dy) in offsets {
                        let dpx = snapToRetina(holeCenterX + dx * CGFloat(dropPhase))
                        let dpy = snapToRetina(holeCenterY + dy * CGFloat(sin(dropPhase * .pi)))
                        fillFinePixel(in: &context, x: dpx, y: dpy, width: 1.5, height: 1.5, color: dropColor)
                    }
                }

                // Draw gleaming silver-cyan fish sprite
                let fishSprite = leapingFishFrames[fishWiggleTick]
                let fx = snapToRetina(fishX - CGFloat(fishSprite.width) * px * 0.5)
                let fy = snapToRetina(fishY - CGFloat(fishSprite.height) * px * 0.5)
                drawSprite(fishSprite, in: &context, originX: fx, originY: fy, maxWidth: w, flipX: false, isDark: isDark)
            }
        } else {
            // Phase C: Angler shoulders rod & fish-filled bucket (tail peeking out!) and walks merrily OUT right!
            let p = easeInQuad(clamp01((localT - 7.10) / 2.75))
            let x = snapToRetina(stopX + (w + margin - stopX) * CGFloat(p))
            let sprite = anglerWalkFishFrames[walkTick]
            let drawY = snapToRetina(iceBaseY - CGFloat(sprite.height) * px)
            drawBootFootprints(in: &context, upToX: min(w - 2.0, x + 2.0), fromX: max(stopX, x - 34.0), baselineY: iceBaseY, isDark: isDark)
            drawContactShadow(in: &context, centerX: x + 8.5 * px, baselineY: iceBaseY, radiusX: 9.0, isDark: isDark)
            drawSprite(sprite, in: &context, originX: x, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
        }
    }

    private static func drawPixelIceHole(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        alpha: Double,
        localT: Double,
        isDark: Bool
    ) {
        // Outer frosty ice rim
        let rimColor = (isDark ? Color(hex: 0xB8E6FF) : Color(hex: 0xFFFFFF)).opacity(0.62 * alpha)
        let waterOuter = (isDark ? Color(hex: 0x0A2440) : Color(hex: 0x255B8A)).opacity(0.76 * alpha)
        let waterCore = (isDark ? Color(hex: 0x051529) : Color(hex: 0x133B61)).opacity(0.86 * alpha)

        fillFinePixel(in: &context, x: centerX - 9.0, y: centerY - 2.5, width: 18.0, height: 5.0, color: rimColor)
        fillFinePixel(in: &context, x: centerX - 11.0, y: centerY - 1.5, width: 22.0, height: 3.0, color: rimColor)

        fillFinePixel(in: &context, x: centerX - 8.0, y: centerY - 2.0, width: 16.0, height: 4.0, color: waterOuter)
        fillFinePixel(in: &context, x: centerX - 9.5, y: centerY - 1.0, width: 19.0, height: 2.0, color: waterOuter)
        fillFinePixel(in: &context, x: centerX - 6.5, y: centerY - 1.0, width: 13.0, height: 2.0, color: waterCore)

        // Subtle shimmering water ripple pixel glint inside the hole
        let rippleOffset = CGFloat(sin(localT * 5.0) * 2.0)
        let glintColor = Color(hex: 0x7CE6FF).opacity(0.65 * alpha)
        fillFinePixel(in: &context, x: snapToRetina(centerX - 3.5 + rippleOffset), y: centerY - 0.5, width: 3.0, height: 1.0, color: glintColor)
    }

    private static func drawBootFootprints(
        in context: inout GraphicsContext,
        upToX: CGFloat,
        fromX: CGFloat,
        baselineY: CGFloat,
        isDark: Bool
    ) {
        guard upToX > fromX + 4.0 else { return }
        let printColor = isDark
            ? Color(hex: 0x9CD6F7).opacity(0.24)
            : Color(hex: 0x6B9AC4).opacity(0.28)
        var x = fromX
        var step = 0
        while x < upToX {
            let py = snapToRetina(baselineY - (step % 2 == 0 ? 0.5 : -0.5))
            fillFinePixel(in: &context, x: snapToRetina(x), y: py, width: 2.0, height: 1.0, color: printColor)
            x += 5.5
            step += 1
        }
    }

    // MARK: Shared Grounding, Particles & Pixel Drawing Primitives

    private static func drawContactShadow(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        baselineY: CGFloat,
        radiusX: CGFloat,
        opacityScale: Double = 1.0,
        isDark: Bool
    ) {
        let shadowAlpha = (isDark ? 0.48 : 0.30) * opacityScale
        let shadowColor = isDark
            ? Color(hex: 0x05101D).opacity(shadowAlpha)
            : Color(hex: 0x4573A0).opacity(shadowAlpha)
        let oval = CGRect(
            x: snapToRetina(centerX - radiusX),
            y: snapToRetina(baselineY - 1.2),
            width: radiusX * 2.0,
            height: 2.8
        )
        context.fill(Path(ellipseIn: oval), with: .color(shadowColor))

        // Subtle icy mirror sheen glint right underneath the shadow on the frozen glass
        let glintAlpha = (isDark ? 0.16 : 0.32) * opacityScale
        let glintColor = isDark
            ? Color(hex: 0xB6E4FF).opacity(glintAlpha)
            : Color(hex: 0xFFFFFF).opacity(glintAlpha)
        fillFinePixel(
            in: &context,
            x: snapToRetina(centerX - radiusX * 0.55),
            y: snapToRetina(baselineY + 1.5),
            width: radiusX * 1.1,
            height: 1.0,
            color: glintColor
        )
    }

    private static func drawIceSpraySparks(
        in context: inout GraphicsContext,
        originX: CGFloat,
        baselineY: CGFloat,
        directionX: CGFloat,
        phase: Double,
        isDark: Bool
    ) {
        let sparkBase = isDark ? Color(hex: 0xD4F3FF) : Color(hex: 0xFFFFFF)
        for i in 0..<3 {
            let p = (phase * 3.0 + Double(i) * 0.35).truncatingRemainder(dividingBy: 1.0)
            let sx = snapToRetina(originX + directionX * CGFloat(p * 6.5 + Double(i) * 1.5))
            let sy = snapToRetina(baselineY - CGFloat(sin(p * .pi) * 3.5 + Double(i)))
            let alpha = max(0, (1.0 - p) * (isDark ? 0.78 : 0.90))
            fillFinePixel(in: &context, x: sx, y: sy, width: 1.0, height: 1.0, color: sparkBase.opacity(alpha))
        }
    }

    private static func drawSnowflakes(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: Double,
        isDark: Bool,
        foreground: Bool
    ) {
        let color = foreground
            ? (isDark ? Color(hex: 0xF0FAFF).opacity(0.84) : Color(hex: 0xFFFFFF).opacity(0.92))
            : (isDark ? Color(hex: 0x9ED5FF).opacity(0.42) : Color(hex: 0xE6F4FF).opacity(0.64))
        let w = Double(size.width)
        let h = Double(size.height)
        let flakeSize: CGFloat = foreground ? 1.5 : 1.0

        for seed in snowflakeSeeds where seed.isForeground == foreground {
            let rawX = (seed.xPhase * w + elapsed * seed.driftX * 3.2).truncatingRemainder(dividingBy: w)
            let rawY = (seed.yPhase * h + elapsed * seed.speedY * 2.8).truncatingRemainder(dividingBy: h)
            let gx = snapToRetina(CGFloat(rawX < 0 ? rawX + w : rawX))
            let gy = snapToRetina(CGFloat(rawY < 0 ? rawY + h : rawY))
            fillFinePixel(in: &context, x: gx, y: gy, width: flakeSize, height: flakeSize, color: color)
        }
    }

    private static func drawSteppedPixelCrack(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color,
        seed: Int
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let steps = max(Int(max(abs(dx), abs(dy))), 1)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            // Tiny deterministic crystalline jag (1px lateral offset) so fractures look organically cracked
            let jag = ((i + seed * 3) % 7 == 0) ? CGFloat((seed % 2 == 0) ? 1.0 : -1.0) : 0
            let gx = floor(start.x + dx * t + jag)
            let gy = floor(start.y + dy * t)
            let taper = 1.0 - Double(t) * 0.45
            fillFinePixel(in: &context, x: gx, y: gy, width: finePx, height: finePx, color: color.opacity(taper))
        }
    }

    private static func drawSteppedLine(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let steps = max(Int(max(abs(dx), abs(dy))), 1)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let gx = snapToRetina(start.x + dx * t)
            let gy = snapToRetina(start.y + dy * t)
            fillFinePixel(in: &context, x: gx, y: gy, width: finePx, height: finePx, color: color)
        }
    }

    private static func drawSprite(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        originY: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool
    ) {
        for span in sprite.spans {
            let localX = flipX ? (sprite.width - span.x - span.length) : span.x
            let rx = originX + CGFloat(localX) * px
            let rw = CGFloat(span.length) * px
            if rx + rw < 0 || rx > maxWidth { continue }
            let ry = originY + CGFloat(span.y) * px
            context.fill(
                Path(CGRect(x: rx, y: ry, width: rw, height: px)),
                with: .color(resolveColor(span.colorKey, isDark: isDark))
            )
        }
    }

    private static func drawFrostSprite(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        originY: CGFloat,
        flipX: Bool,
        flipY: Bool,
        isDark: Bool
    ) {
        for span in sprite.spans {
            let localX = flipX ? (sprite.width - span.x - span.length) : span.x
            let localY = flipY ? (sprite.height - 1 - span.y) : span.y
            let rx = originX + CGFloat(localX) * finePx
            let ry = originY + CGFloat(localY) * finePx
            context.fill(
                Path(CGRect(x: rx, y: ry, width: CGFloat(span.length) * finePx, height: finePx)),
                with: .color(resolveFrostColor(span.colorKey, isDark: isDark))
            )
        }
    }

    private static func fillFinePixel(
        in context: inout GraphicsContext,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat,
        color: Color
    ) {
        context.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
    }

    private static func snapToRetina(_ value: CGFloat) -> CGFloat {
        (value * 2.0).rounded() * 0.5
    }

    private static func clamp01(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }

    private static func easeOutQuad(_ t: Double) -> Double {
        let u = clamp01(t)
        return 1.0 - (1.0 - u) * (1.0 - u)
    }

    private static func easeInQuad(_ t: Double) -> Double {
        let u = clamp01(t)
        return u * u
    }

    private static func lerpPoint(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}

private struct OptionalAccessibilityIdentifierModifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier, !identifier.isEmpty {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

/// Compact summary/controls header block placed in the first ungrouped section of a unified native sidebar.
public struct StudioSidebarHeader<Accessory: View, Controls: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let subtitle: String?
    public let progress: Double?
    private let accessory: Accessory
    private let controls: Controls

    public init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder controls: () -> Controls
    ) {
        self.subtitle = subtitle
        self.progress = progress
        self.accessory = accessory()
        self.controls = controls()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if subtitle != nil || Accessory.self != EmptyView.self {
                HStack(alignment: .center, spacing: 8) {
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    accessory
                }
            }

            if let progress {
                let clamped = min(max(progress, 0.0), 1.0)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.linen)
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: max(0, proxy.size.width * clamped))
                    }
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                        value: clamped
                    )
                }
                .frame(height: 3)
                .accessibilityHidden(true)
            }

            controls
        }
        .padding(.vertical, 2)
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView, Controls == EmptyView {
    init(subtitle: String? = nil, progress: Double? = nil) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Controls == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: accessory, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder controls: () -> Controls
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: controls)
    }
}

/// Filter option descriptor for `StudioSidebarFilterStrip`.
public struct StudioSidebarFilterOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let count: Int?
    public let systemImage: String?

    public init(id: String, title: String, count: Int? = nil, systemImage: String? = nil) {
        self.id = id
        self.title = title
        self.count = count
        self.systemImage = systemImage
    }
}

/// Borderless Apple-native tonal filter chip supporting optional `matchedGeometryEffect` pill glide.
public struct StudioSidebarFilterChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let count: Int?
    public let systemImage: String?
    public let isSelected: Bool
    public let action: () -> Void
    private let glideNamespace: Namespace.ID?
    private let glideID: String

    public init(
        title: String,
        count: Int? = nil,
        systemImage: String? = nil,
        isSelected: Bool,
        glideNamespace: Namespace.ID? = nil,
        glideID: String = "studioSidebarFilterActivePill",
        action: @escaping () -> Void
    ) {
        self.title = title
        self.count = count
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.glideNamespace = glideNamespace
        self.glideID = glideID
        self.action = action
    }

    public var body: some View {
        Button {
            if !isSelected {
                StudioHaptics.selection()
            }
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                action()
            }
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption2.weight(.semibold))
                        .symbolEffect(.bounce.up.byLayer, value: isSelected)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(EditorialFonts.footnote)
                    .fontWeight(EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(EditorialFonts.monoBadge.monospacedDigit())
                        .opacity(isSelected ? 0.92 : 0.78)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                            value: count
                        )
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(palette.linen)
                    if isSelected {
                        if let glideNamespace {
                            Capsule(style: .continuous)
                                .fill(palette.accent)
                                .matchedGeometryEffect(id: glideID, in: glideNamespace)
                        } else {
                            Capsule(style: .continuous)
                                .fill(palette.accent)
                        }
                    }
                }
            }
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.clear : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Horizontal scrollable strip of unified sidebar filter chips with `matchedGeometryEffect` gliding active pill.
public struct StudioSidebarFilterStrip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var activeFilterNamespace

    public let options: [StudioSidebarFilterOption]
    @Binding public var selection: String

    public init(options: [StudioSidebarFilterOption], selection: Binding<String>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options) { option in
                    StudioSidebarFilterChip(
                        title: option.title,
                        count: option.count,
                        systemImage: option.systemImage,
                        isSelected: selection == option.id,
                        glideNamespace: activeFilterNamespace
                    ) {
                        selection = option.id
                    }
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: selection
            )
            .padding(.vertical, 1)
        }
    }
}

/// Unified native section header inside every sidebar `List`.
public struct StudioSidebarSectionHeader: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let title: String
    public let countText: String?

    public init(_ title: String, countText: String? = nil) {
        self.title = title
        self.countText = countText
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.86)

            Spacer(minLength: 4)

            if let countText, !countText.isEmpty {
                Text(countText)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .textCase(nil)
    }
}

/// Unified native iPadOS sidebar row shared identically across all 5 workspace sidebars.
/// Soft tonal selection highlight, inline-markdown title (zero raw backticks), concise 1-line subtitle,
/// automatic `@Environment(\.studioFontScale)` typography scaling, zero CSS borders, zero shadows, zero blur layers.
public struct StudioSidebarRow<Leading: View, Trailing: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let subtitle: String?
    public let isSelected: Bool
    public let isMonospacedTitle: Bool
    public let titleLineLimit: Int?
    public let action: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.isMonospacedTitle = isMonospacedTitle
        self.titleLineLimit = titleLineLimit
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                leading

                VStack(alignment: .leading, spacing: 2.5) {
                    if isMonospacedTitle {
                        Text(title)
                            .font(EditorialFonts.scaledCode(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ))
                            .foregroundStyle(isSelected ? palette.accent : palette.ink)
                            .lineLimit(1)
                    } else {
                        EditorialInlineText(
                            title,
                            font: EditorialFonts.scaled(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ),
                            color: isSelected ? palette.accent : palette.ink,
                            codePointSize: 12.5,
                            lineSpacing: 1.5,
                            lineLimit: titleLineLimit,
                            showCodeBackground: false
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    if let subtitle, !subtitle.isEmpty {
                        EditorialInlineText(
                            subtitle,
                            font: EditorialFonts.scaled(12, scale: fontScale),
                            color: isSelected ? palette.secondaryInk : palette.mutedInk,
                            codePointSize: 11.5,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                        .minimumScaleFactor(0.90)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(alignment: .leading) {
                if isSelected {
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: 2.5, height: 18)
                        .padding(.leading, 2.5)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

public extension StudioSidebarRow where Leading == EmptyView, Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: { EmptyView() },
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Leading == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: { EmptyView() },
            trailing: trailing
        )
    }
}

/// Compact tabular monospace index badge for `StudioSidebarRow` (e.g., "01", "P1", "λ").
public struct StudioSidebarIndexBadge: View {
    @Environment(\.editorialPalette) private var palette

    public let text: String
    public let isSelected: Bool
    public let isCompleted: Bool

    public init(_ text: String, isSelected: Bool = false, isCompleted: Bool = false) {
        self.text = text
        self.isSelected = isSelected
        self.isCompleted = isCompleted
    }

    public var body: some View {
        Text(text)
            .font(EditorialFonts.monoNumeral)
            .fontWeight(.semibold)
            .foregroundStyle(
                isSelected
                    ? palette.accentForeground
                    : (isCompleted ? palette.verified : palette.mutedInk)
            )
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent
                            : (isCompleted ? palette.verifiedTint : palette.linen)
                    )
            )
    }
}

/// Unified empty state for sidebar search/filter misses.
public struct StudioSidebarEmptyState: View {
    @Environment(\.editorialPalette) private var palette

    public let systemImage: String
    public let title: String
    public let message: String
    public let resetLabel: String?
    public let onReset: (() -> Void)?

    public init(
        systemImage: String = "magnifyingglass",
        title: String,
        message: String,
        resetLabel: String? = "重置筛选",
        onReset: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.resetLabel = resetLabel
        self.onReset = onReset
    }

    public var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.captionProse)
                .fontWeight(.semibold)
                .foregroundStyle(palette.ink)

            Text(message)
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            if let resetLabel, let onReset {
                Button(resetLabel, action: onReset)
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

// MARK: - Quiet 3-Tone Editorial Monograph Haskell Syntax Palette & Highlighter
// Inspired by Linear / Stripe / Apple Developer Docs / iA Writer (every token verified >= 4.8:1 WCAG AA).

public struct EditorialSyntaxPalette: Sendable, Equatable {
    /// Identifiers & punctuation (primary ink).
    public let ink: Color
    /// Language keywords (`let`, `in`, `where`, `data`, `newtype`, `class`, `instance`, `case`, `of`, `deriving`).
    public let keyword: Color
    /// Types & data constructors (`Maybe`, `Int`, `Functor`, `Just`, `String`).
    public let typeName: Color
    /// Strings, characters & numeric literals (quiet cohesive warm umber/sand).
    public let literal: Color
    /// Symbolic Haskell operators (`::`, `->`, `=>`, `>>=`, `<$>`, `<*>`).
    public let `operator`: Color
    /// Line/block comments & GHC pragmas (calm muted slate).
    public let comment: Color

    public init(
        ink: Color,
        keyword: Color,
        typeName: Color,
        literal: Color,
        operator: Color,
        comment: Color
    ) {
        self.ink = ink
        self.keyword = keyword
        self.typeName = typeName
        self.literal = literal
        self.operator = `operator`
        self.comment = comment
    }

    /// Quiet 3-Tone Monograph Syntax for Light alabaster code wells (`#F2F1EC`).
    /// Verified WCAG contrast on `#F2F1EC`: ink 15.8:1, keyword 6.3:1, type 5.5:1, literal 5.5:1, operator 6.7:1, comment 5.0:1.
    public static let light = EditorialSyntaxPalette(
        ink: Color(hex: 0x16171B),
        keyword: Color(hex: 0x2B4ACB),
        typeName: Color(hex: 0x1F6A73),
        literal: Color(hex: 0x7D5A38),
        operator: Color(hex: 0x475470),
        comment: Color(hex: 0x616773)
    )

    /// Quiet 3-Tone Monograph Syntax for Dark obsidian code wells (`#0E1117`).
    /// Verified WCAG contrast on `#0E1117`: ink 15.7:1, keyword 8.3:1, type 9.6:1, literal 9.1:1, operator 7.9:1, comment 5.1:1.
    public static let dark = EditorialSyntaxPalette(
        ink: Color(hex: 0xE6EAF2),
        keyword: Color(hex: 0x8FA8FF),
        typeName: Color(hex: 0x7CC4CF),
        literal: Color(hex: 0xCFAF82),
        operator: Color(hex: 0x9AA8C7),
        comment: Color(hex: 0x7D8699)
    )

    /// Dynamic Light/Dark & High-Contrast adaptive syntax palette backed by `EditorialAdaptiveColors`.
    /// Resolved natively by UIKit/CoreAnimation in < 1 frame with ZERO `AttributedString` rebuilds.
    public static let adaptive = EditorialSyntaxPalette(
        ink: EditorialAdaptiveColors.codeInk,
        keyword: EditorialAdaptiveColors.syntaxKeyword,
        typeName: EditorialAdaptiveColors.syntaxType,
        literal: EditorialAdaptiveColors.syntaxLiteral,
        operator: EditorialAdaptiveColors.syntaxOperator,
        comment: EditorialAdaptiveColors.syntaxComment
    )

    public static func resolved(onDarkWell: Bool) -> EditorialSyntaxPalette {
        onDarkWell ? .dark : .light
    }
}

public enum HaskellSyntaxHighlighter {
    public enum SyntaxTokenKind: Hashable, Sendable {
        case plain
        case keyword
        case typeName
        case literal
        case `operator`
        case comment
    }

    public struct SyntaxToken: Hashable, Sendable {
        public let kind: SyntaxTokenKind
        public let text: String

        public init(kind: SyntaxTokenKind, text: String) {
            self.kind = kind
            self.text = text
        }
    }

    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var tokenCache: [String: [SyntaxToken]] = [:]
        var adaptiveCache: [String: AttributedString] = [:]
    }

    private static let cache = CacheBox()
    private static let maxEntries = 1024

    /// Returns the calibrated Quiet 3-Tone Editorial Monograph syntax palette for the given well polarity.
    public static func syntaxPalette(onDarkWell: Bool) -> EditorialSyntaxPalette {
        EditorialSyntaxPalette.resolved(onDarkWell: onDarkWell)
    }

    /// Returns the dynamic Light/Dark theme-invariant syntax palette.
    public static var adaptiveSyntaxPalette: EditorialSyntaxPalette {
        .adaptive
    }

    private static let keywords: Set<String> = [
        "module", "where", "import", "qualified", "as", "hiding",
        "data", "newtype", "type", "class", "instance", "deriving",
        "stock", "anyclass", "via",
        "let", "in", "case", "of", "if", "then", "else", "do", "forall",
        "infix", "infixl", "infixr", "family", "default"
    ]

    private static let operatorScalars: Set<Character> = [
        ":", "!", "#", "$", "%", "&", "*", "+", ".", "/",
        "<", "=", ">", "?", "@", "\\", "^", "|", "-", "~"
    ]

    /// Lexes Haskell source into cached `[SyntaxToken]` ONCE per unique snippet (independent of theme & font size).
    public static func tokenize(_ code: String) -> [SyntaxToken] {
        guard !code.isEmpty else { return [] }

        cache.lock.lock()
        if let hit = cache.tokenCache[code] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = lexTokens(code)

        cache.lock.lock()
        if cache.tokenCache.count >= maxEntries {
            cache.tokenCache.removeAll(keepingCapacity: true)
        }
        cache.tokenCache[code] = parsed
        cache.lock.unlock()

        return parsed
    }

    /// Returns a dynamic Light/Dark & font-scale invariant `AttributedString` for Haskell source.
    /// - Uses dynamic `UIColor`-backed `EditorialSyntaxPalette.adaptive` (0ms Light ↔ Dark switch, zero cache eviction).
    /// - Never bakes a fixed `.font` size into token runs so enclosing `Text.font(...)` scales instantaneously on `A- / 标准 / A+`.
    public static func highlight(_ code: String, onDarkWell _: Bool = true) -> AttributedString {
        guard !code.isEmpty else { return AttributedString("") }

        cache.lock.lock()
        if let hit = cache.adaptiveCache[code] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let tokens = tokenize(code)
        let rendered = assembleAdaptiveAttributed(tokens: tokens)

        cache.lock.lock()
        if cache.adaptiveCache.count >= maxEntries {
            cache.adaptiveCache.removeAll(keepingCapacity: true)
        }
        cache.adaptiveCache[code] = rendered
        cache.lock.unlock()

        return rendered
    }

    private static func assembleAdaptiveAttributed(tokens: [SyntaxToken]) -> AttributedString {
        let syntax = EditorialSyntaxPalette.adaptive
        var result = AttributedString()

        for token in tokens {
            var run = AttributedString(token.text)
            switch token.kind {
            case .plain:
                run.foregroundColor = syntax.ink
            case .keyword:
                run.foregroundColor = syntax.keyword
                run.inlinePresentationIntent = .stronglyEmphasized
            case .typeName:
                run.foregroundColor = syntax.typeName
            case .literal:
                run.foregroundColor = syntax.literal
            case .operator:
                run.foregroundColor = syntax.operator
            case .comment:
                run.foregroundColor = syntax.comment
            }
            result.append(run)
        }

        return result
    }

    private static func lexTokens(_ code: String) -> [SyntaxToken] {
        let chars = Array(code)
        let n = chars.count
        var tokens: [SyntaxToken] = []
        tokens.reserveCapacity(max(8, n / 6))
        var plainStart: Int? = nil
        var i = 0

        func flushPlain(upTo end: Int) {
            guard let start = plainStart, start < end else {
                plainStart = nil
                return
            }
            tokens.append(SyntaxToken(kind: .plain, text: String(chars[start..<end])))
            plainStart = nil
        }

        while i < n {
            let c = chars[i]

            // Line comment `-- ...`
            if c == "-", i + 1 < n, chars[i + 1] == "-" {
                flushPlain(upTo: i)
                let start = i
                while i < n && chars[i] != "\n" { i += 1 }
                tokens.append(SyntaxToken(kind: .comment, text: String(chars[start..<i])))
                continue
            }

            // Nested block comment `{- ... -}` or GHC pragma `{-# ... #-}`
            if c == "{", i + 1 < n, chars[i + 1] == "-" {
                flushPlain(upTo: i)
                let start = i
                var depth = 1
                i += 2
                while i < n && depth > 0 {
                    if chars[i] == "{", i + 1 < n, chars[i + 1] == "-" {
                        depth += 1
                        i += 2
                    } else if chars[i] == "-", i + 1 < n, chars[i + 1] == "}" {
                        depth -= 1
                        i += 2
                    } else {
                        i += 1
                    }
                }
                tokens.append(SyntaxToken(kind: .comment, text: String(chars[start..<i])))
                continue
            }

            // String literal `"..."`
            if c == "\"" {
                flushPlain(upTo: i)
                let start = i
                i += 1
                while i < n {
                    if chars[i] == "\\", i + 1 < n {
                        i += 2
                        continue
                    }
                    if chars[i] == "\"" {
                        i += 1
                        break
                    }
                    i += 1
                }
                tokens.append(SyntaxToken(kind: .literal, text: String(chars[start..<i])))
                continue
            }

            // Character literal `'a'`, `'@'`, `'\n'` (safe for DataKinds promoted constructors like `'True`)
            if c == "'" {
                if i + 2 < n, chars[i + 1] != "'", chars[i + 1] != "\n", chars[i + 1] != "\\", chars[i + 2] == "'" {
                    flushPlain(upTo: i)
                    tokens.append(SyntaxToken(kind: .literal, text: String(chars[i..<(i + 3)])))
                    i += 3
                    continue
                }
                if i + 3 < n, chars[i + 1] == "\\", chars[i + 2] != "\n", chars[i + 3] == "'" {
                    flushPlain(upTo: i)
                    tokens.append(SyntaxToken(kind: .literal, text: String(chars[i..<(i + 4)])))
                    i += 4
                    continue
                }
            }

            // Identifier / Keyword / Type constructor
            if c.isLetter || c == "_" {
                let start = i
                i += 1
                while i < n && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let word = String(chars[start..<i])
                if keywords.contains(word) {
                    flushPlain(upTo: start)
                    tokens.append(SyntaxToken(kind: .keyword, text: word))
                } else if let first = word.first, first.isUppercase {
                    flushPlain(upTo: start)
                    tokens.append(SyntaxToken(kind: .typeName, text: word))
                } else if plainStart == nil {
                    plainStart = start
                }
                continue
            }

            // Numeric literal
            if c.isNumber {
                flushPlain(upTo: i)
                let start = i
                i += 1
                while i < n && (chars[i].isNumber || chars[i] == ".") {
                    i += 1
                }
                tokens.append(SyntaxToken(kind: .literal, text: String(chars[start..<i])))
                continue
            }

            // Symbolic Haskell operators (`::`, `->`, `=>`, `<-`, `>>=`, `<$>`, `<*>`, `<|>`, `++`, `|`, `\`, etc.)
            if operatorScalars.contains(c) {
                flushPlain(upTo: i)
                let start = i
                i += 1
                while i < n && operatorScalars.contains(chars[i]) {
                    if chars[i] == "-", i + 1 < n, chars[i + 1] == "-" {
                        break
                    }
                    i += 1
                }
                tokens.append(SyntaxToken(kind: .operator, text: String(chars[start..<i])))
                continue
            }

            if plainStart == nil {
                plainStart = i
            }
            i += 1
        }

        flushPlain(upTo: n)
        return tokens
    }
}

// MARK: - Editorial Badge (Calm Monochrome Neutral by Default, Functional Semantics Only on Request)

public enum EditorialBadgeTone: Sendable {
    case neutral
    case accent
    case warn
    case fault
    case verified
}

public struct EditorialBadge: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let text: String
    public var tone: EditorialBadgeTone
    public var systemImage: String?

    public init(_ text: String, tone: EditorialBadgeTone = .neutral, systemImage: String? = nil) {
        self.text = text
        self.tone = tone
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2)
            }
            Text(text)
                .font(EditorialFonts.monoBadge)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                .lineLimit(1)
        }
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 8.5)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill(backgroundColor)
        )
        .overlay(
            Capsule()
                .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
    }

    private var foregroundColor: Color {
        switch tone {
        case .neutral: return palette.secondaryInk
        case .accent: return palette.accent
        case .warn: return palette.warn
        case .fault: return palette.fault
        case .verified: return palette.verified
        }
    }

    private var backgroundColor: Color {
        switch tone {
        case .neutral: return palette.folio
        case .accent: return palette.accentTint
        case .warn: return palette.warnTint
        case .fault: return palette.faultTint
        case .verified: return palette.verifiedTint
        }
    }

    private var borderColor: Color {
        if palette.isHighContrast {
            return foregroundColor.opacity(0.55)
        }
        switch tone {
        case .neutral: return palette.hairline
        case .accent: return palette.accent.opacity(0.22)
        case .warn: return palette.warn.opacity(0.24)
        case .fault: return palette.fault.opacity(0.24)
        case .verified: return palette.verified.opacity(0.24)
        }
    }
}

// MARK: - Delicate 0.5pt Apple Hairline Divider

public struct HairlineDivider: View {
    @Environment(\.editorialPalette) private var palette

    public var structural: Bool
    public var color: Color?

    public init(structural: Bool = false, color: Color? = nil) {
        self.structural = structural
        self.color = color
    }

    public var body: some View {
        Rectangle()
            .fill(color ?? (structural ? palette.structuralRule : palette.hairline))
            .frame(height: palette.isHighContrast ? 1.0 : 0.5)
            .accessibilityHidden(true)
    }
}

// MARK: - Editorial Section Header

public struct EditorialSectionHeader<Accessory: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let eyebrow: String?
    public let title: String
    public let subtitle: String?
    private let accessory: Accessory

    public init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let eyebrow, !eyebrow.isEmpty {
                        Text(eyebrow)
                            .font(EditorialFonts.scaledCode(
                                11,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ))
                            .foregroundStyle(palette.accent)
                            .textCase(.uppercase)
                    }

                    EditorialInlineText(
                        title,
                        font: EditorialFonts.scaledHeading(fontScale),
                        color: palette.ink,
                        codePointSize: 18,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }

                Spacer(minLength: 8)

                accessory
            }

            if let subtitle, !subtitle.isEmpty {
                EditorialInlineText(
                    subtitle,
                    font: EditorialFonts.scaledCaption(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 13.5,
                    lineSpacing: 3
                )
            }

            HairlineDivider()
                .padding(.top, 4)
        }
    }
}

public extension EditorialSectionHeader where Accessory == EmptyView {
    init(eyebrow: String? = nil, title: String, subtitle: String? = nil) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle) {
            EmptyView()
        }
    }
}

// MARK: - Code Plate View (Sculpted Architectural Code Well — Zero Copy-Button Clutter)

public struct CodePlateView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String?
    public let code: String
    public let displayCode: String?
    public let description: String?
    public let expectedOutput: String?
    public let typeQuery: String?
    public let languageLabel: String
    public let codeFont: Font?
    public let showLineNumbers: Bool
    public let railColor: Color?

    public init(
        title: String? = nil,
        code: String,
        displayCode: String? = nil,
        description: String? = nil,
        expectedOutput: String? = nil,
        typeQuery: String? = nil,
        languageLabel: String = "Haskell",
        codeFont: Font? = nil,
        showLineNumbers: Bool = true,
        railColor: Color? = nil
    ) {
        self.title = title
        self.code = code
        self.displayCode = displayCode
        self.description = description
        self.expectedOutput = expectedOutput
        self.typeQuery = typeQuery
        self.languageLabel = languageLabel
        self.codeFont = codeFont
        self.showLineNumbers = showLineNumbers
        self.railColor = railColor
    }

    public init(
        snippet: CodeSnippet,
        codeFont: Font? = nil,
        showLineNumbers: Bool = true,
        railColor: Color? = nil
    ) {
        self.init(
            title: snippet.title,
            code: snippet.code,
            displayCode: snippet.displayCode,
            description: snippet.description,
            expectedOutput: snippet.expectedOutput,
            typeQuery: snippet.typeQuery,
            languageLabel: "Haskell",
            codeFont: codeFont,
            showLineNumbers: showLineNumbers,
            railColor: railColor
        )
    }

    private var visibleCode: String {
        if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return displayCode
        }
        return code
    }

    private var lineCount: Int {
        var count = 1
        for scalar in visibleCode.unicodeScalars where scalar == "\n" {
            count += 1
        }
        return count
    }

    private var lineNumberText: String {
        (1...lineCount).map(String.init).joined(separator: "\n")
    }

    public var body: some View {
        let resolvedFont = codeFont ?? EditorialFonts.scaledCodeBody(fontScale)
        let resolvedLineSpacing = 4.5 * fontScale.codeScaleMultiplier
        let resolvedRail = railColor ?? (palette.isDark ? Color(hex: 0xECEDF0, alpha: 0.14) : Color(hex: 0x16171B, alpha: 0.12))
        let shouldShowGutter = showLineNumbers && lineCount >= 2
        let highlighted = languageLabel.lowercased().contains("haskell")
            ? HaskellSyntaxHighlighter.highlight(visibleCode)
            : AttributedString(visibleCode)

        HStack(alignment: .top, spacing: 0) {
            // Sculptural architectural left accent rail
            Rectangle()
                .fill(resolvedRail)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                // Quiet architectural title bar (shown only when a title or non-default language label adds meaning)
                if (title != nil && !(title?.isEmpty ?? true)) || !languageLabel.lowercased().contains("haskell") {
                    HStack(spacing: 8) {
                        if let title, !title.isEmpty {
                            EditorialInlineText(
                                title,
                                font: EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                                    scale: fontScale
                                ),
                                color: palette.secondaryInk,
                                codePointSize: 12,
                                lineSpacing: 1,
                                lineLimit: 1,
                                showCodeBackground: false
                            )
                        } else {
                            Text(languageLabel)
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.codeMuted)
                        }

                        Spacer(minLength: 8)

                        if !languageLabel.isEmpty, title != nil && !(title?.isEmpty ?? true) {
                            Text(languageLabel)
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.codeMuted)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(palette.codeHeader)

                    HairlineDivider()
                }

                // Code surface with optional fixed monospace line-number margin (keeps .textSelection pure)
                HStack(alignment: .top, spacing: 0) {
                    if shouldShowGutter {
                        Text(lineNumberText)
                            .font(resolvedFont.monospacedDigit())
                            .foregroundStyle(palette.codeMuted.opacity(palette.isHighContrast ? 1.0 : 0.78))
                            .lineSpacing(resolvedLineSpacing)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.leading, 14)
                            .padding(.trailing, 10)
                            .padding(.vertical, 15)
                            .frame(maxHeight: .infinity, alignment: .topTrailing)
                            .background(palette.codeGutterBackground)
                            .accessibilityHidden(true)

                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                            .accessibilityHidden(true)
                    }

                    // Horizontally scrollable code well (text remains selectable on long-press)
                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(highlighted)
                            .font(resolvedFont)
                            .foregroundStyle(palette.codeInk)
                            .lineSpacing(resolvedLineSpacing)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.leading, shouldShowGutter ? 14 : 18)
                            .padding(.trailing, 18)
                            .padding(.vertical, 15)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)

                // Optional expected output or concise description footer
                if (expectedOutput != nil && !(expectedOutput?.isEmpty ?? true)) ||
                    (description != nil && !(description?.isEmpty ?? true)) {
                    HairlineDivider()

                    VStack(alignment: .leading, spacing: 6) {
                        if let expectedOutput, !expectedOutput.isEmpty {
                            HStack(alignment: .top, spacing: 8) {
                                Text("输出")
                                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)
                                    .padding(.top, 2)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(expectedOutput)
                                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                                        .foregroundStyle(palette.codeInk.opacity(0.92))
                                        .textSelection(.enabled)
                                }
                            }
                        }

                        if let description, !description.isEmpty {
                            EditorialInlineText(
                                description,
                                font: EditorialFonts.scaledFootnote(fontScale),
                                color: palette.codeMuted,
                                codePointSize: 12.5,
                                lineSpacing: 3
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(palette.codeHeader.opacity(0.38))
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [palette.isDark ? palette.plateTopRim : palette.hairline, palette.hairline],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                )
        )
        .shadow(
            color: palette.isDark ? Color.black.opacity(0.28) : Color.clear,
            radius: 12,
            x: 0,
            y: 5
        )
        .draggable(code)
    }
}

// MARK: - Pitfall Callout View (Editorial 3pt Vermilion Rail — Zero Copy-Button Clutter)

public struct PitfallCalloutView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let bodyText: String
    public let wrongCode: String?
    public let rightCode: String?

    public init(
        title: String,
        body: String,
        wrongCode: String? = nil,
        rightCode: String? = nil
    ) {
        self.title = title
        self.bodyText = body
        self.wrongCode = wrongCode
        self.rightCode = rightCode
    }

    public init(pitfall: PitfallCallout) {
        self.init(
            title: pitfall.title,
            body: pitfall.body,
            wrongCode: pitfall.wrongCode,
            rightCode: pitfall.rightCode
        )
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.vermilion)
                .frame(width: 2.5)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.vermilion)
                        .accessibilityHidden(true)

                    EditorialInlineText(
                        "易错点 · \(title)",
                        font: EditorialFonts.scaled(
                            16.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ),
                        color: palette.ink,
                        codePointSize: 14,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }

                EditorialInlineText(
                    bodyText,
                    font: EditorialFonts.scaledBody(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 14.5,
                    lineSpacing: 5
                )

                if hasContrastCode {
                    contrastCodeSection
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.antiPatternSurface)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.antiPatternBorder, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }

    private var hasContrastCode: Bool {
        let hasWrong = !(wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasRight = !(rightCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasWrong || hasRight
    }

    @ViewBuilder
    private var contrastCodeSection: some View {
        if horizontalSizeClass == .regular,
           let wrongCode, !wrongCode.isEmpty,
           let rightCode, !rightCode.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                contrastBlock(label: "常见误写", code: wrongCode, isWrong: true)
                contrastBlock(label: "地道写法", code: rightCode, isWrong: false)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if let wrongCode, !wrongCode.isEmpty {
                    contrastBlock(label: "常见误写", code: wrongCode, isWrong: true)
                }
                if let rightCode, !rightCode.isEmpty {
                    contrastBlock(label: "地道写法", code: rightCode, isWrong: false)
                }
            }
        }
    }

    private func contrastBlock(label: String, code: String, isWrong: Bool) -> some View {
        let accent = isWrong ? palette.vermilion : palette.jade

        return VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(accent)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(accent.opacity(palette.isHighContrast ? 0.55 : 0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .draggable(code)
    }
}

// MARK: - Silky Fluid Disclosure Choreography (Reduce-Motion Safe)

/// Smoothly rotating disclosure chevron calibrated to `EditorialMotion.disclosure`.
public struct EditorialDisclosureChevron: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let isExpanded: Bool
    public var tint: Color?

    public init(isExpanded: Bool, tint: Color? = nil) {
        self.isExpanded = isExpanded
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: "chevron.down")
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint ?? palette.mutedInk)
            .rotationEffect(.degrees(isExpanded ? 180 : 0))
            .animation(
                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                value: isExpanded
            )
            .accessibilityHidden(true)
    }
}

/// Standalone masked fluid reveal container for custom headers, sidebar outlines, and quiz explanations.
/// Uses `.clipped()` + weighted `EditorialMotion.disclosure` spring for silky height/opacity/offset reveals.
public struct EditorialFluidReveal<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let isExpanded: Bool
    private let content: () -> Content

    public init(
        isExpanded: Bool,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isExpanded = isExpanded
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isExpanded {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .opacity
                                    .combined(with: .offset(y: -8))
                                    .combined(with: .scale(scale: 0.985, anchor: .top)),
                                removal: .opacity
                                    .combined(with: .offset(y: -6))
                            )
                    )
            }
        }
        .clipped()
        .animation(
            EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
            value: isExpanded
        )
    }
}

/// Reusable Apple-grade fluid disclosure combining a tactile >=44pt header button, smoothly rotating chevron,
/// and masked `.clipped()` spring height/opacity/offset reveal (zero jarring pop inside scrolling containers).
public struct EditorialFluidDisclosure<Header: View, Content: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding public var isExpanded: Bool
    public var showChevron: Bool
    public var chevronTint: Color?
    public var headerPadding: EdgeInsets
    public var contentSpacing: CGFloat
    public var showDividerWhenExpanded: Bool
    public var accessibilityExpandLabel: String?
    public var accessibilityCollapseLabel: String?

    private let header: (Bool) -> Header
    private let content: () -> Content

    public init(
        isExpanded: Binding<Bool>,
        showChevron: Bool = true,
        chevronTint: Color? = nil,
        headerPadding: EdgeInsets = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
        contentSpacing: CGFloat = 0,
        showDividerWhenExpanded: Bool = false,
        accessibilityExpandLabel: String? = nil,
        accessibilityCollapseLabel: String? = nil,
        @ViewBuilder header: @escaping (Bool) -> Header,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._isExpanded = isExpanded
        self.showChevron = showChevron
        self.chevronTint = chevronTint
        self.headerPadding = headerPadding
        self.contentSpacing = contentSpacing
        self.showDividerWhenExpanded = showDividerWhenExpanded
        self.accessibilityExpandLabel = accessibilityExpandLabel
        self.accessibilityCollapseLabel = accessibilityCollapseLabel
        self.header = header
        self.content = content
    }

    public init(
        isExpanded: Binding<Bool>,
        showChevron: Bool = true,
        chevronTint: Color? = nil,
        headerPadding: EdgeInsets = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
        contentSpacing: CGFloat = 0,
        showDividerWhenExpanded: Bool = false,
        accessibilityExpandLabel: String? = nil,
        accessibilityCollapseLabel: String? = nil,
        @ViewBuilder header: @escaping () -> Header,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            isExpanded: isExpanded,
            showChevron: showChevron,
            chevronTint: chevronTint,
            headerPadding: headerPadding,
            contentSpacing: contentSpacing,
            showDividerWhenExpanded: showDividerWhenExpanded,
            accessibilityExpandLabel: accessibilityExpandLabel,
            accessibilityCollapseLabel: accessibilityCollapseLabel,
            header: { _ in header() },
            content: content
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: contentSpacing) {
            Button {
                if reduceMotion {
                    isExpanded.toggle()
                } else {
                    withAnimation(EditorialMotion.disclosure) {
                        isExpanded.toggle()
                    }
                }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    header(isExpanded)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if showChevron {
                        EditorialDisclosureChevron(
                            isExpanded: isExpanded,
                            tint: chevronTint ?? palette.mutedInk
                        )
                    }
                }
                .padding(headerPadding)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.88))
            .hoverEffect(.highlight)
            .modifier(DisclosureAccessibilityLabelModifier(
                isExpanded: isExpanded,
                expandLabel: accessibilityExpandLabel,
                collapseLabel: accessibilityCollapseLabel
            ))

            EditorialFluidReveal(isExpanded: isExpanded) {
                VStack(alignment: .leading, spacing: 0) {
                    if showDividerWhenExpanded {
                        HairlineDivider()
                    }
                    content()
                }
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
            value: isExpanded
        )
    }
}

private struct DisclosureAccessibilityLabelModifier: ViewModifier {
    let isExpanded: Bool
    let expandLabel: String?
    let collapseLabel: String?

    func body(content: Content) -> some View {
        if let label = isExpanded ? collapseLabel : expandLabel {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

// MARK: - Paused-By-Default Museum-Grade Concept Media Card (Lottie + Manim HD Video)

/// Thread-safe async thumbnail cache for Manim HD videos.
/// Generates crisp static preview frames off-main-thread so `AVPlayer` is NEVER mounted during scrolling.
private enum ManimVideoPosterCache {
    private final class CacheBox: @unchecked Sendable {
        let cache: NSCache<NSString, UIImage> = {
            let c = NSCache<NSString, UIImage>()
            c.countLimit = 16
            return c
        }()
    }

    private static let box = CacheBox()

    static func cachedPoster(for url: URL) -> UIImage? {
        box.cache.object(forKey: url.path as NSString)
    }

    static func generatePoster(for url: URL) async -> UIImage? {
        let key = url.path as NSString
        if let existing = box.cache.object(forKey: key) {
            return existing
        }

        let generated: UIImage? = await Task.detached(priority: .utility) {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1920, height: 1080)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

            let durationSeconds: Double
            if let duration = try? await asset.load(.duration), duration.isNumeric, duration.seconds.isFinite {
                durationSeconds = max(duration.seconds, 1.0)
            } else {
                durationSeconds = 36.0
            }

            // Sample ~21% into the 3-act 36s explainer video (~7.6s, right when Act 1's diagram and
            // numbered ① ② ③ callout badges are fully visible) so the static poster explains at a glance.
            let sampleSeconds = min(max(durationSeconds * 0.21, 3.0), max(durationSeconds - 1.0, 0.5))
            let targetTime = CMTime(seconds: sampleSeconds, preferredTimescale: 600)

            if let cg = try? await generator.image(at: targetTime).image {
                return UIImage(cgImage: cg)
            }
            if let fallback = try? await generator.image(at: .zero).image {
                return UIImage(cgImage: fallback)
            }
            return nil
        }.value

        if let generated {
            box.cache.setObject(generated, forKey: key)
        }
        return generated
    }
}

/// Calm, paused-by-default Swiss-Japanese monograph figure card rendering BOTH:
/// - Interactive Lottie concept diagrams (zero `TimelineView` when paused, play/pause + scrubber on demand)
/// - Manim HD concept videos (off-main-thread static poster thumbnail when idle; mounts `AVPlayer`/`VideoPlayer`
///   ONLY when tapped and releases it immediately on pause, `.onDisappear`, `!isWorkspaceActive`, or backgrounding).
public struct EditorialConceptMediaCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isWorkspaceActive) private var isWorkspaceActive
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let item: AnimationManifestItem
    public var mediaURL: URL?
    public var showDescription: Bool
    public var compact: Bool

    // Lottie interactive playback state (paused by default -> 0 idle CPU/GPU)
    @State private var isLottiePlaying: Bool = false
    @State private var lottieProgress: Double = 0.56
    @State private var lottieSpeedIndex: Int = 1
    @State private var wasLottiePlayingBeforeScrub: Bool = false
    @State private var lottieMeta: LottieAnimationData?
    @State private var lottieJumpTask: Task<Void, Never>?

    // Video lazy-mount state (AVPlayer is strictly nil unless actively playing!)
    @State private var videoPoster: UIImage?
    @State private var activePlayer: AVPlayer?
    @State private var videoEndTask: Task<Void, Never>?
    @State private var videoTimeObserver: Any?
    @State private var activeStoryBeatId: String?
    @State private var videoSessionToken: Int = 0

    // Calm educational playback speeds defaulting to 0.65× so learners can read each moving step unhurriedly
    private static let speedOptions: [Double] = [0.5, 0.65, 1.0]

    public init(
        item: AnimationManifestItem,
        mediaURL: URL? = nil,
        showDescription: Bool = true,
        compact: Bool = false
    ) {
        self.item = item
        self.mediaURL = mediaURL
        self.showDescription = showDescription
        self.compact = compact
        if item.isLottie {
            let loop: LottieLoopMode = item.resourceName.contains("seal") ? .playOnce : .loop
            _lottieProgress = State(initialValue: LottieAnimationView.representativeStaticProgress(
                for: item.resourceName,
                loopMode: loop
            ))
            if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                _lottieMeta = State(initialValue: cached)
            }
        }
    }

    private var resolvedVideoURL: URL? {
        if let mediaURL { return mediaURL }
        guard item.isVideo else { return nil }
        return CurriculumRepository.resolveMediaURL(forResource: item.resourceName)
    }

    private var lottieLoopMode: LottieLoopMode {
        item.resourceName.contains("seal") ? .playOnce : .loop
    }

    private var lottieSpeed: Double {
        Self.speedOptions[lottieSpeedIndex % Self.speedOptions.count]
    }

    private var lottieSpeedLabel: String {
        Self.speedLabel(for: lottieSpeed)
    }

    private static func speedLabel(for speed: Double) -> String {
        if abs(speed - 0.5) < 0.01 { return "0.5×" }
        if abs(speed - 0.65) < 0.01 { return "0.65×" }
        return "1.0×"
    }

    private func activeLottieBeatIndex(in beats: [ConceptStoryBeat]) -> Int {
        guard !beats.isEmpty else { return 0 }
        let clamped = min(max(lottieProgress, 0.0), 1.0)
        var matched = 0
        for (idx, beat) in beats.enumerated() where clamped + 0.005 >= beat.startSeconds {
            matched = idx
        }
        return matched
    }

    private var lottieAspectRatio: CGFloat {
        guard let meta = lottieMeta, meta.height > 0 else { return 16.0 / 9.0 }
        return CGFloat(meta.width / meta.height)
    }

    private var isActivelyPlaying: Bool {
        item.isVideo ? (activePlayer != nil) : isLottiePlaying
    }

    private var railAccent: Color {
        isActivelyPlaying
            ? palette.accent
            : (palette.isDark ? Color(hex: 0xECEDF0, alpha: 0.14) : Color(hex: 0x16171B, alpha: 0.12))
    }

    public var body: some View {
        if item.isMastheadOrChromeAsset {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: compact ? 12 : 14) {
                headerSection

                if item.isVideo {
                    manimVideoStage
                } else {
                    lottieFigureStage
                    if let beats = item.storyBeats, !beats.isEmpty {
                        lottieSynchronizedCaptionStrip(beats)
                    }
                    lottieControlsBar
                }

                if let takeaway = item.keyTakeaway, !takeaway.isEmpty {
                    keyTakeawaySection(takeaway)
                }

                if let beats = item.storyBeats, !beats.isEmpty {
                    storyBeatsSection(beats)
                } else if showDescription && !item.description.isEmpty {
                    EditorialInlineText(
                        item.description,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12.5,
                        lineSpacing: 4,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }

                if !item.concepts.isEmpty {
                    conceptTagsStrip
                }
            }
            .padding(compact ? 14 : 18)
            .padding(.leading, 2.5)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(railAccent)
                    .frame(width: 2.5)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                        value: isActivelyPlaying
                    )
                    .accessibilityHidden(true)
            }
            .background(palette.folio)
            .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
            )
            .task(id: item.id) {
                lottieJumpTask?.cancel()
                lottieJumpTask = nil
                isLottiePlaying = false
                teardownVideoPlayer()

                if item.isLottie {
                    if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                        lottieMeta = cached
                    } else {
                        lottieMeta = await LottieCache.shared.animationAsync(named: item.resourceName)
                    }
                    lottieProgress = LottieAnimationView.representativeStaticProgress(
                        for: item.resourceName,
                        loopMode: lottieLoopMode
                    )
                } else if item.isVideo, let url = resolvedVideoURL {
                    if let cached = ManimVideoPosterCache.cachedPoster(for: url) {
                        videoPoster = cached
                    } else {
                        videoPoster = await ManimVideoPosterCache.generatePoster(for: url)
                    }
                }
            }
            .onDisappear {
                lottieJumpTask?.cancel()
                lottieJumpTask = nil
                isLottiePlaying = false
                teardownVideoPlayer()
            }
            .onChange(of: isWorkspaceActive) { _, active in
                if !active {
                    lottieJumpTask?.cancel()
                    lottieJumpTask = nil
                    isLottiePlaying = false
                    teardownVideoPlayer()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    lottieJumpTask?.cancel()
                    lottieJumpTask = nil
                    isLottiePlaying = false
                    teardownVideoPlayer()
                }
            }
            .accessibilityElement(children: .contain)
        }
    }

    // MARK: Header

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    EditorialBadge(
                        item.isVideo ? "概念精讲短片" : "交互动态图解",
                        tone: .neutral,
                        systemImage: item.isVideo ? "film" : "waveform.path.ecg"
                    )

                    if !item.durationLabel.isEmpty {
                        Text(item.durationLabel)
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                EditorialInlineText(
                    item.title,
                    font: EditorialFonts.scaled(
                        compact ? 15.5 : 17,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        design: .serif,
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: compact ? 14 : 15,
                    lineSpacing: 2,
                    showCodeBackground: false
                )

                if !item.subtitle.isEmpty {
                    EditorialInlineText(
                        item.subtitle,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }
            }

            Spacer(minLength: 8)

            if item.isVideo && activePlayer != nil {
                Button {
                    teardownVideoPlayer()
                } label: {
                    Label("暂停收起", systemImage: "stop.circle")
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(palette.linen, in: Capsule())
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("停止并释放视频播放器")
            }
        }
    }

    // MARK: Manim HD Video Stage (Zero AVPlayer Until Tapped, Strictly Locked 16:9)

    private var manimVideoStage: some View {
        Color.clear
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                if let player = activePlayer {
                    VideoPlayer(player: player)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Button {
                        startVideoPlayback()
                    } label: {
                        ZStack {
                            Color(hex: 0x0B0E14)

                            if let poster = videoPoster {
                                Image(uiImage: poster)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .clipped()
                            } else {
                                VStack(spacing: 8) {
                                    Image(systemName: "film")
                                        .font(.title2)
                                        .foregroundStyle(Color.white.opacity(0.45))
                                    Text(item.subtitle)
                                        .font(EditorialFonts.scaledCode(12, scale: fontScale))
                                        .foregroundStyle(Color.white.opacity(0.65))
                                        .lineLimit(1)
                                }
                                .padding(20)
                            }

                            // Subtle dark vignette at bottom edge for crisp contrast on duration pill
                            LinearGradient(
                                colors: [.clear, Color.black.opacity(0.42)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                            .allowsHitTesting(false)

                            // Sculpted center Play medallion
                            ZStack {
                                Circle()
                                    .fill(Color.black.opacity(0.56))
                                    .frame(width: compact ? 50 : 58, height: compact ? 50 : 58)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                                    )
                                Image(systemName: "play.fill")
                                    .font(.system(size: compact ? 19 : 22, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .offset(x: 2)
                            }
                            .accessibilityHidden(true)

                            // Bottom-right calm metadata pill
                            VStack {
                                Spacer()
                                HStack {
                                    Spacer()
                                    Label("轻点播放 · \(item.durationLabel)", systemImage: "play.circle")
                                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                                        .foregroundStyle(Color.white.opacity(0.92))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.black.opacity(0.58), in: Capsule())
                                        .overlay(
                                            Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                                        )
                                }
                                .padding(10)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
                    .hoverEffect(.highlight)
                    .disabled(resolvedVideoURL == nil)
                    .accessibilityLabel("播放 \(item.title)，时长 \(item.durationLabel)")
                    .accessibilityHint("轻点开始播放 Manim 高清概念短片")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .frame(maxWidth: compact ? .infinity : 676)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Lottie Concept Stage (Zero TimelineView When Paused)

    private var lottieFigureStage: some View {
        Color.clear
            .aspectRatio(lottieAspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                ZStack(alignment: .bottomTrailing) {
                    LottieAnimationView(
                        name: item.resourceName,
                        loopMode: lottieLoopMode,
                        speed: lottieSpeed,
                        isPlaying: isLottiePlaying,
                        isDarkTheme: palette.isDark,
                        progress: $lottieProgress
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        toggleLottiePlayback()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.title) 交互动效图解")
                    .accessibilityValue(item.subtitle)
                    .accessibilityHint(isLottiePlaying ? "轻点暂停动效" : "轻点播放动效")

                    if reduceMotion {
                        Label("减弱动态 · 拖动滑块步进", systemImage: "hand.draw")
                            .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(palette.folio.opacity(0.92), in: Capsule())
                            .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                            .padding(10)
                            .allowsHitTesting(false)
                    } else if !isLottiePlaying {
                        HStack(spacing: 5) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.accent)
                            Text("轻点播放")
                                .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.ink)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.folio.opacity(0.94), in: Capsule())
                        .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                        .padding(10)
                        .allowsHitTesting(false)
                    }
                }
            }
            .background(palette.codeWell)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .frame(maxWidth: compact ? .infinity : 676)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func lottieSynchronizedCaptionStrip(_ beats: [ConceptStoryBeat]) -> some View {
        let activeIdx = activeLottieBeatIndex(in: beats)
        let activeBeat = beats[activeIdx]

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(palette.accent)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)

                    Text("\(activeBeat.timeRange) / \(beats.count)")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.folio.opacity(palette.isDark ? 0.65 : 0.92), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.5)
                )

                Text(isLottiePlaying ? "同步解说中" : "当前画面解说")
                    .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text("\(Int((lottieProgress * 100).rounded()))%")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialInlineText(
                activeBeat.title,
                font: EditorialFonts.scaled(
                    compact ? 13 : 13.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ),
                color: palette.accent,
                codePointSize: compact ? 12.5 : 13,
                lineSpacing: 2,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)

            EditorialInlineText(
                activeBeat.explanation,
                font: EditorialFonts.scaled(compact ? 12 : 12.5, scale: fontScale),
                color: palette.ink,
                codePointSize: compact ? 11.5 : 12,
                lineSpacing: 3,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(palette.accent)
                .frame(width: 3)
                .padding(.vertical, 8)
                .padding(.leading, 4)
                .accessibilityHidden(true)
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(palette.accentTint.opacity(palette.isDark ? 0.92 : 0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.accent.opacity(palette.isDark ? 0.28 : 0.20), lineWidth: 0.75)
        )
        .frame(maxWidth: compact ? .infinity : 676)
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("当前动态解说，\(activeBeat.timeRange)，\(activeBeat.title)，\(activeBeat.explanation)")
    }

    private var lottieControlsBar: some View {
        HStack(spacing: 8) {
            Button(action: toggleLottiePlayback) {
                Image(systemName: isLottiePlaying && !reduceMotion ? "pause.fill" : "play.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentForeground)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: 34, height: 34)
                    .background(palette.accent, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.90))
            .hoverEffect(.highlight)
            .disabled(reduceMotion)
            .accessibilityLabel(isLottiePlaying ? "暂停动态图解" : "播放动态图解")

            Button {
                StudioHaptics.selection()
                stepLottieFrame(delta: -12)
            } label: {
                Image(systemName: "backward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .hoverEffect(.highlight)
            .accessibilityLabel("后退步进")

            Button {
                StudioHaptics.selection()
                stepLottieFrame(delta: 12)
            } label: {
                Image(systemName: "forward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .hoverEffect(.highlight)
            .accessibilityLabel("前进步进")

            Slider(
                value: $lottieProgress,
                in: 0.0...1.0,
                onEditingChanged: { editing in
                    if editing {
                        lottieJumpTask?.cancel()
                        lottieJumpTask = nil
                        wasLottiePlayingBeforeScrub = isLottiePlaying
                        isLottiePlaying = false
                    } else if wasLottiePlayingBeforeScrub && !reduceMotion {
                        isLottiePlaying = true
                    }
                }
            )
            .tint(palette.accent)
            .accessibilityLabel("动态图解时间轴")
            .accessibilityValue("\(Int((lottieProgress * 100).rounded()))%")

            ViewThatFits(in: .horizontal) {
                lottieSpeedSelector
                lottieCompactSpeedPill
            }
        }
        .frame(maxWidth: compact ? .infinity : 676)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var lottieCompactSpeedPill: some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                lottieSpeedIndex = (lottieSpeedIndex + 1) % Self.speedOptions.count
            }
        } label: {
            Text(lottieSpeedLabel)
                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.accent)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.linen, in: Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("切换倍速，当前 \(lottieSpeedLabel)")
    }

    private var lottieSpeedSelector: some View {
        HStack(spacing: 2) {
            ForEach(Array(Self.speedOptions.enumerated()), id: \.offset) { idx, option in
                let isSelected = (lottieSpeedIndex % Self.speedOptions.count) == idx
                let label = Self.speedLabel(for: option)

                Button {
                    guard lottieSpeedIndex != idx else { return }
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                        lottieSpeedIndex = idx
                    }
                } label: {
                    Text(label)
                        .font(
                            EditorialFonts.scaledCode(
                                compact ? 10.5 : 11,
                                weight: isSelected ? .semibold : .medium,
                                scale: fontScale
                            ).monospacedDigit()
                        )
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .lineLimit(1)
                        .padding(.horizontal, compact ? 6 : 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.folio : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(isSelected ? palette.accent.opacity(0.32) : Color.clear, lineWidth: 0.5)
                        )
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("播放速度 \(label)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(palette.linen, in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: Synchronized Chinese Key Takeaway & Interactive 3-Act Breakdown

    private func keyTakeawaySection(_ takeaway: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("看懂要点")
                .font(
                    EditorialFonts.scaled(
                        11.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .foregroundStyle(item.isVideo ? palette.accent : palette.jade)
                .tracking(0.4)

            EditorialInlineText(
                takeaway,
                font: EditorialFonts.scaled(compact ? 13 : 13.5, weight: .medium, scale: fontScale),
                color: palette.ink,
                codePointSize: compact ? 12.5 : 13,
                lineSpacing: 3.5,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 11)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(item.isVideo ? palette.accent : palette.jade)
                .frame(width: 2.5)
                .padding(.vertical, 3)
                .accessibilityHidden(true)
        }
    }

    private func storyBeatsSection(_ beats: [ConceptStoryBeat]) -> some View {
        let activeVideoIndex = beats.firstIndex { $0.id == activeStoryBeatId }
        let activeLottieIndex = activeLottieBeatIndex(in: beats)

        return VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()
                .padding(.bottom, 10)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: item.isVideo ? "text.alignleft" : "list.number")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .accessibilityHidden(true)

                    Text(item.isVideo ? "分幕文字讲解" : "分阶段同步讲解")
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer(minLength: 8)

                if item.isVideo {
                    if let activeVideoIndex, activePlayer != nil {
                        Text("播放中 · 第 \(activeVideoIndex + 1)/\(beats.count) 幕")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.accent)
                            .lineLimit(1)
                    } else {
                        Text("轻点任一幕跳转")
                            .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }
                } else {
                    Text(isLottiePlaying ? "演示中 · 阶段 \(activeLottieIndex + 1)/\(beats.count)" : "轻点任一阶段定格查看")
                        .font(EditorialFonts.scaledCode(11, weight: isLottiePlaying ? .semibold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isLottiePlaying ? palette.accent : palette.mutedInk)
                        .lineLimit(1)
                }
            }
            .padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(beats.enumerated()), id: \.element.id) { idx, beat in
                    let isActive = item.isVideo
                        ? ((activePlayer != nil) && (activeStoryBeatId == beat.id))
                        : (idx == activeLottieIndex)

                    if idx > 0 {
                        HairlineDivider()
                    }

                    Button {
                        if item.isVideo {
                            seekAndPlayVideo(to: beat.startSeconds)
                        } else {
                            jumpLottie(to: beat)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .center, spacing: 6) {
                                Text(beat.timeRange)
                                    .font(
                                        EditorialFonts.scaledCode(
                                            11,
                                            weight: isActive ? .semibold : .medium,
                                            scale: fontScale
                                        ).monospacedDigit()
                                    )
                                    .foregroundStyle(isActive ? palette.accent : palette.mutedInk)

                                Spacer(minLength: 6)

                                Image(systemName: isActive ? (item.isVideo || isLottiePlaying ? "waveform" : "scope") : (item.isVideo ? "play.circle" : "arrow.right.circle"))
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(isActive ? palette.accent : palette.mutedInk.opacity(0.8))
                                    .accessibilityHidden(true)
                            }

                            EditorialInlineText(
                                beat.title,
                                font: EditorialFonts.scaled(
                                    compact ? 13 : 13.5,
                                    weight: EditorialFonts.weight(
                                        for: legibilityWeight,
                                        regular: .semibold,
                                        bold: .bold
                                    ),
                                    scale: fontScale
                                ),
                                color: isActive ? palette.accent : palette.ink,
                                codePointSize: compact ? 12.5 : 13,
                                lineSpacing: 2.5,
                                alignment: .leading,
                                showCodeBackground: false
                            )
                            .fixedSize(horizontal: false, vertical: true)

                            if let formula = beat.formula, !formula.isEmpty {
                                Text(formula)
                                    .font(
                                        EditorialFonts.scaledCode(
                                            compact ? 11.5 : 12,
                                            weight: .medium,
                                            scale: fontScale
                                        )
                                    )
                                    .foregroundStyle(isActive ? palette.accent : palette.codeAccent)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            EditorialInlineText(
                                beat.explanation,
                                font: EditorialFonts.scaled(compact ? 12.5 : 13, scale: fontScale),
                                color: isActive ? palette.ink : palette.secondaryInk,
                                codePointSize: compact ? 12 : 12.5,
                                lineSpacing: 3.5,
                                alignment: .leading,
                                showCodeBackground: false
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, 13)
                        .padding(.trailing, 8)
                        .padding(.vertical, compact ? 10 : 11)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(isActive ? palette.accent : Color.clear)
                                .frame(width: 2.5)
                                .padding(.vertical, 9)
                                .padding(.leading, 3)
                                .accessibilityHidden(true)
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isActive ? palette.accentTint.opacity(palette.isDark ? 0.85 : 0.72) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.99, pressedOpacity: 0.90))
                    .hoverEffect(.highlight)
                    .disabled(item.isVideo && resolvedVideoURL == nil)
                    .accessibilityLabel("\(beat.timeRange)，\(beat.title)")
                    .accessibilityValue(isActive ? (item.isVideo ? "正在播放" : "当前阶段") : beat.explanation)
                    .accessibilityHint(item.isVideo ? "轻点从 \(beat.timeRange) 开始播放本幕" : "轻点跳转到\(beat.timeRange)对应画面")
                }
            }
        }
    }

    private var conceptTagsStrip: some View {
        EditorialFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(item.concepts, id: \.self) { concept in
                Text(concept)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.canvas, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Playback Actions

    private func toggleLottiePlayback() {
        guard !reduceMotion else { return }
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        StudioHaptics.tap()
        if !isLottiePlaying && lottieLoopMode == .playOnce && lottieProgress >= 0.995 {
            lottieProgress = 0.0
        }
        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
            isLottiePlaying.toggle()
        }
    }

    private func stepLottieFrame(delta: Double) {
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        isLottiePlaying = false
        let total = max(1.0, lottieMeta?.totalFrames ?? 240.0)
        let next = lottieProgress + (delta / total)
        if lottieLoopMode == .playOnce {
            lottieProgress = min(1.0, max(0.0, next))
        } else {
            var wrapped = next.truncatingRemainder(dividingBy: 1.0)
            if wrapped < 0.0 { wrapped += 1.0 }
            lottieProgress = wrapped
        }
    }

    private func jumpLottie(to beat: ConceptStoryBeat) {
        guard item.isLottie else { return }
        StudioHaptics.selection()
        lottieJumpTask?.cancel()
        lottieJumpTask = nil

        let wasPlaying = isLottiePlaying && !reduceMotion
        if wasPlaying {
            let playStart = min(max(beat.startSeconds, 0.0), 0.96)
            isLottiePlaying = false
            lottieJumpTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled else { return }
                lottieProgress = playStart
                await Task.yield()
                guard !Task.isCancelled else { return }
                isLottiePlaying = true
                lottieJumpTask = nil
            }
        } else {
            // Land cleanly inside the peak visual showcase moment of the selected stage while staying paused.
            let showcaseOffset = 0.14
            lottieProgress = min(max(beat.startSeconds + showcaseOffset, 0.0), 0.96)
        }
    }

    private func resolvedStoryBeatId(for seconds: Double) -> String? {
        guard let beats = item.storyBeats, !beats.isEmpty else { return nil }
        guard seconds.isFinite else { return beats.first?.id }
        var matched = beats[0]
        for beat in beats where seconds + 0.15 >= beat.startSeconds {
            matched = beat
        }
        return matched.id
    }

    private func seekAndPlayVideo(to startSeconds: Double) {
        guard item.isVideo, resolvedVideoURL != nil else { return }
        StudioHaptics.selection()
        let clamped = max(0.0, startSeconds)
        if let player = activePlayer {
            activeStoryBeatId = resolvedStoryBeatId(for: clamped)
            let target = CMTime(seconds: clamped, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        } else {
            startVideoPlayback(initialSeekSeconds: clamped)
        }
    }

    private func startVideoPlayback(initialSeekSeconds: Double? = nil) {
        guard let url = resolvedVideoURL else { return }
        teardownVideoPlayer()

        videoSessionToken &+= 1
        let sessionToken = videoSessionToken

        let playerItem = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: playerItem)
        player.actionAtItemEnd = .pause
        activePlayer = player

        let initialSeconds = max(0.0, initialSeekSeconds ?? 0.0)
        activeStoryBeatId = resolvedStoryBeatId(for: initialSeconds)

        if let beats = item.storyBeats, !beats.isEmpty {
            let beatsSnapshot = beats
            videoTimeObserver = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                queue: .main
            ) { time in
                let sec = time.seconds
                guard sec.isFinite else { return }
                var matched = beatsSnapshot[0]
                for beat in beatsSnapshot where sec + 0.15 >= beat.startSeconds {
                    matched = beat
                }
                let matchedId = matched.id
                Task { @MainActor in
                    guard videoSessionToken == sessionToken, activePlayer != nil else { return }
                    if activeStoryBeatId != matchedId {
                        activeStoryBeatId = matchedId
                    }
                }
            }
        }

        if initialSeconds > 0.05 {
            let target = CMTime(seconds: initialSeconds, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()

        videoEndTask = Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(
                named: .AVPlayerItemDidPlayToEndTime,
                object: playerItem
            ) {
                guard !Task.isCancelled, videoSessionToken == sessionToken else { return }
                teardownVideoPlayer()
                break
            }
        }
    }

    private func teardownVideoPlayer() {
        videoSessionToken &+= 1
        videoEndTask?.cancel()
        videoEndTask = nil
        if let player = activePlayer {
            if let observer = videoTimeObserver {
                player.removeTimeObserver(observer)
            }
            videoTimeObserver = nil
            player.pause()
            player.replaceCurrentItem(with: nil)
            activePlayer = nil
        } else {
            videoTimeObserver = nil
        }
        activeStoryBeatId = nil
    }
}

// MARK: - Responsive Wrapping Flow Layout (Zero Tag Clipping)

public struct EditorialFlowLayout: Layout {
    public var horizontalSpacing: CGFloat
    public var verticalSpacing: CGFloat

    public init(horizontalSpacing: CGFloat = 6, verticalSpacing: CGFloat = 6) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var measuredWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(
                ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil)
            )
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            measuredWidth = max(measuredWidth, currentX + size.width)
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }

        let totalHeight = subviews.isEmpty ? 0 : (currentY + rowHeight)
        let finalWidth = maxWidth.isFinite ? maxWidth : measuredWidth
        return CGSize(width: finalWidth, height: totalHeight)
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if currentX > bounds.minX && currentX + size.width > bounds.maxX + 0.5 {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: min(size.width, maxWidth), height: size.height)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }
    }
}

// MARK: - Raycast Floating Bottom HUD Toast (Non-Blocking Tactile Pill)

public struct StudioHudToastView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let toast: StudioHudToast

    @State private var didAppear: Bool = false

    public init(toast: StudioHudToast) {
        self.toast = toast
    }

    private var toneColor: Color {
        switch toast.tone {
        case .neutral: return palette.ink
        case .accent: return palette.accent
        case .jade: return palette.jade
        case .vermilion: return palette.vermilion
        }
    }

    private var iconWash: Color {
        switch toast.tone {
        case .neutral: return palette.linen
        case .accent: return palette.accentTint
        case .jade: return palette.jadeTint
        case .vermilion: return palette.vermilionTint
        }
    }

    private var badgeForeground: Color {
        switch toast.tone {
        case .jade: return palette.jade
        case .vermilion: return palette.vermilion
        case .accent: return palette.accent
        case .neutral: return palette.secondaryInk
        }
    }

    private var badgeBackground: Color {
        switch toast.tone {
        case .jade: return palette.jadeTint
        case .vermilion: return palette.vermilionTint
        case .accent: return palette.accentTint
        case .neutral: return palette.linen
        }
    }

    public var body: some View {
        let pillContent = HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(iconWash)
                    .frame(width: 24, height: 24)
                Image(systemName: toast.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(toneColor)
                    .symbolEffect(.bounce.up, value: didAppear)
                    .symbolEffectsRemoved(reduceMotion)
            }
            .accessibilityHidden(true)

            Text(toast.message)
                .font(EditorialFonts.captionProse)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            if let badge = toast.badge, !badge.isEmpty {
                Text(badge)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(badgeForeground)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(badgeBackground, in: Capsule())
                    .lineLimit(1)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, toast.badge == nil ? 16 : 11)
        .padding(.vertical, 8)

        Group {
            if #available(iOS 26.0, *) {
                pillContent
                    .background(
                        palette.elevatedSurface.opacity(palette.isDark ? 0.62 : 0.72),
                        in: Capsule()
                    )
                    .glassEffect(.regular, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            } else {
                pillContent
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .shadow(
            color: Color.black.opacity(palette.isDark ? 0.42 : 0.14),
            radius: 16,
            x: 0,
            y: 8
        )
        .allowsHitTesting(false)
        .transition(
            reduceMotion
                ? .opacity
                : .asymmetric(
                    insertion: .move(edge: .bottom)
                        .combined(with: .opacity)
                        .combined(with: .scale(scale: 0.94)),
                    removal: .opacity
                        .combined(with: .scale(scale: 0.97))
                )
        )
        .onAppear {
            didAppear = true
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(toast.badge.map { "\(toast.message)，\($0)" } ?? toast.message)
    }
}

// MARK: - Raycast-Inspired Native iPadOS Tactile Haptic Engine

@MainActor
public enum StudioHaptics {
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    /// Crisp light physical tap (bookmark ribbon, highlight, card flip, control toggle).
    public static func tap() {
        lightImpact.impactOccurred(intensity: 0.72)
    }

    /// Slightly fuller tactile confirmation (chapter jump, mode shift, drawer expansion).
    public static func impact() {
        mediumImpact.impactOccurred(intensity: 0.65)
    }

    /// Subtle detent tick (segmented toggle, filter chip, scrubber tick, step advance).
    public static func selection() {
        selectionGenerator.selectionChanged()
    }

    /// Celebratory tactile feedback (checkpoint solved, prediction correct, Typed Hole unified, card mastered).
    public static func success() {
        notificationGenerator.notificationOccurred(.success)
    }

    /// Gentle non-punitive tactile nudge paired with `EditorialShakeEffect` on an incorrect guess.
    public static func softError() {
        notificationGenerator.notificationOccurred(.warning)
    }
}

// MARK: - Brilliant Gentle Horizontal Shake Effect (Respects Reduce Motion)

public struct EditorialShakeEffect: GeometryEffect {
    public var animatableData: CGFloat
    public var amplitude: CGFloat
    public var shakesPerUnit: CGFloat

    public init(trigger: Int, amplitude: CGFloat = 7, shakesPerUnit: CGFloat = 3) {
        self.animatableData = CGFloat(trigger)
        self.amplitude = amplitude
        self.shakesPerUnit = shakesPerUnit
    }

    public init(animatableData: CGFloat, amplitude: CGFloat = 7, shakesPerUnit: CGFloat = 3) {
        self.animatableData = animatableData
        self.amplitude = amplitude
        self.shakesPerUnit = shakesPerUnit
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        let translation = amplitude * sin(animatableData * .pi * 2 * shakesPerUnit)
        return ProjectionTransform(CGAffineTransform(translationX: translation, y: 0))
    }
}

private struct EditorialShakeModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let trigger: Int
    let amplitude: CGFloat

    func body(content: Content) -> some View {
        content
            .modifier(
                EditorialShakeEffect(
                    trigger: reduceMotion ? 0 : trigger,
                    amplitude: amplitude
                )
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.gentleShake, reduceMotion: reduceMotion),
                value: trigger
            )
    }
}

public extension View {
    /// Applies a gentle, non-punitive Brilliant-style horizontal spring shake when `trigger` increments.
    /// Automatically disables motion when `@Environment(\.accessibilityReduceMotion)` is enabled.
    func editorialShake(trigger: Int, amplitude: CGFloat = 7) -> some View {
        modifier(EditorialShakeModifier(trigger: trigger, amplitude: amplitude))
    }
}

// MARK: - Studio Architectural Motion Primitives (GPU-Composited, 60/120fps, Reduce-Motion Aware)

/// Subtle GPU-composited content-change settle modifier driven by `EditorialMotion.heroMorph`.
/// Makes switching chapters, patterns, Hackage symbols, scenarios, or cards feel weightlessly choreographed
/// without ever slowing down rapid browsing. Automatically degrades to an instant swap under Reduce Motion.
public struct StudioArchitecturalSettle<Key: Hashable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let key: Key
    public let offsetY: CGFloat
    public let animation: Animation

    public init(
        key: Key,
        offsetY: CGFloat = 6,
        animation: Animation = EditorialMotion.heroMorph
    ) {
        self.key = key
        self.offsetY = offsetY
        self.animation = animation
    }

    public func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: offsetY)),
                            removal: .opacity
                        )
                )
        }
        .animation(
            EditorialMotion.resolve(animation, reduceMotion: reduceMotion),
            value: key
        )
    }
}

/// Crisp GPU-composited directional slide transition (`±14pt` + opacity) for stepping forward (`direction >= 0`)
/// or backward (`direction < 0`) in Reduction Lab expressions and Flashcard decks.
/// Falls back to a calm opacity crossfade when `reduceMotion` is enabled.
public struct StudioDirectionalSlideTransition: Transition {
    public let direction: Int
    public let distance: CGFloat
    public let reduceMotion: Bool

    public init(
        direction: Int,
        distance: CGFloat = 14,
        reduceMotion: Bool = false
    ) {
        self.direction = direction
        self.distance = distance
        self.reduceMotion = reduceMotion
    }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        let xOffset: CGFloat = {
            guard !reduceMotion else { return 0 }
            switch phase {
            case .willAppear:
                return sign * distance
            case .identity:
                return 0
            case .didDisappear:
                return -sign * distance
            }
        }()

        content
            .offset(x: xOffset)
            .opacity(phase.isIdentity ? 1.0 : 0.0)
    }

    /// Convenience `AnyTransition` bridge for contexts that compose with `AnyTransition`.
    public static func anyTransition(
        direction: Int,
        distance: CGFloat = 14,
        reduceMotion: Bool = false
    ) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: sign * distance)),
            removal: .opacity.combined(with: .offset(x: -sign * distance))
        )
    }
}

/// Modifier pairing `.id(key)` + `StudioDirectionalSlideTransition` inside a top-leading `ZStack`,
/// reading `@Environment(\.accessibilityReduceMotion)` automatically.
public struct StudioDirectionalSlideModifier<Key: Hashable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let key: Key
    public let direction: Int
    public let distance: CGFloat
    public let animation: Animation

    public init(
        key: Key,
        direction: Int,
        distance: CGFloat = 14,
        animation: Animation = EditorialMotion.heroMorph
    ) {
        self.key = key
        self.direction = direction
        self.distance = distance
        self.animation = animation
    }

    public func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    StudioDirectionalSlideTransition(
                        direction: direction,
                        distance: distance,
                        reduceMotion: reduceMotion
                    )
                )
        }
        .animation(
            EditorialMotion.resolve(animation, reduceMotion: reduceMotion),
            value: key
        )
    }
}

public extension View {
    /// Applies a subtle GPU-composited architectural settle (`+6pt` vertical fade-in, pure fade-out)
    /// driven by `EditorialMotion.heroMorph` whenever `key` changes.
    func studioArchitecturalSettle<Key: Hashable>(
        _ key: Key,
        offsetY: CGFloat = 6,
        animation: Animation = EditorialMotion.heroMorph
    ) -> some View {
        modifier(StudioArchitecturalSettle(key: key, offsetY: offsetY, animation: animation))
    }

    /// Applies a crisp GPU-composited directional slide (`±14pt` + opacity) whenever `key` changes.
    /// Pass `direction >= 0` (`+1`) for forward motion (right-to-left) and `direction < 0` (`-1`) for backward motion.
    func studioDirectionalSlide<Key: Hashable>(
        _ key: Key,
        direction: Int,
        distance: CGFloat = 14,
        animation: Animation = EditorialMotion.heroMorph
    ) -> some View {
        modifier(
            StudioDirectionalSlideModifier(
                key: key,
                direction: direction,
                distance: distance,
                animation: animation
            )
        )
    }
}

// MARK: - Brilliant Segmented Progress Track

public struct EditorialSegmentedProgressTrack: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let total: Int
    public let completedIndices: Set<Int>
    public let activeIndex: Int?
    public let compact: Bool

    public init(
        total: Int,
        completedIndices: Set<Int>,
        activeIndex: Int? = nil,
        compact: Bool = false
    ) {
        self.total = max(total, 0)
        self.completedIndices = completedIndices
        self.activeIndex = activeIndex
        self.compact = compact
    }

    public var body: some View {
        if total > 0 {
            let segmentSpacing: CGFloat = total > 10 ? 3 : (compact ? 4 : 5)
            let segmentHeight: CGFloat = compact ? 5 : 6

            HStack(spacing: segmentSpacing) {
                ForEach(0..<total, id: \.self) { index in
                    let isCompleted = completedIndices.contains(index)
                    let isActive = activeIndex == index

                    Capsule(style: .continuous)
                        .fill(segmentFill(isCompleted: isCompleted, isActive: isActive))
                        .frame(maxWidth: .infinity)
                        .frame(height: segmentHeight)
                        .scaleEffect(y: (!reduceMotion && isActive) ? 1.24 : 1.0, anchor: .center)
                        .overlay {
                            if isActive && !isCompleted {
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.accent.opacity(0.45), lineWidth: 0.75)
                            } else if !isCompleted && !isActive && palette.isHighContrast {
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.structuralRule, lineWidth: 0.75)
                            }
                        }
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: completedIndices
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: activeIndex
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("分段学习进度")
            .accessibilityValue("已完成 \(completedIndices.count) / \(total)")
        }
    }

    private func segmentFill(isCompleted: Bool, isActive: Bool) -> Color {
        if isCompleted {
            return palette.jade
        }
        if isActive {
            return palette.accent
        }
        return palette.linen
    }
}

// MARK: - SwiftUI Path Helpers for Precomputed Typeclass DAG Edges

public extension PrecomputedTypeclassEdge {
    var curvePath: Path {
        var path = Path()
        path.move(to: start)
        path.addCurve(to: end, control1: control1, control2: control2)
        return path
    }

    var arrowPath: Path {
        var path = Path()
        path.move(to: arrowTip)
        path.addLine(to: arrowLeft)
        path.addLine(to: arrowRight)
        path.closeSubpath()
        return path
    }
}
