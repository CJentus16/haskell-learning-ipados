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
