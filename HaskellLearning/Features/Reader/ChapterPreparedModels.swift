import SwiftUI
import UIKit

// MARK: - Off-Main-Thread Pre-Rendered Chapter Model & LRU Cache

/// Theme-invariant (`light`/`dark` share ONE cached entry via dynamic adaptive colors!) so switching
/// `柔白` ↔ `墨夜` performs ZERO `PreparedChapterBuilder` work and ZERO scroll reset.
struct PreparedChapterCacheKey: Hashable, Sendable {
    let chapterId: Int
    let isHighContrast: Bool
    let fontScale: ReaderFontScale
    let dynamicTypeBucket: Int

    init(
        chapterId: Int,
        isHighContrast: Bool,
        fontScale: ReaderFontScale,
        dynamicTypeBucket: Int = 100
    ) {
        self.chapterId = chapterId
        self.isHighContrast = isHighContrast
        self.fontScale = fontScale
        self.dynamicTypeBucket = dynamicTypeBucket
    }
}

struct PreparedChapterNavTarget: Equatable, Sendable {
    let id: Int
    let formattedNumber: String
    let title: AttributedString
    let rawTitle: String
}

struct PreparedLearningGoal: Identifiable, Equatable, Sendable {
    let id: String
    let indexLabel: String
    let text: AttributedString
}

struct PreparedOpener: Equatable, Sendable {
    let chapterId: Int
    let formattedNumber: String
    let chapterNumberLabel: String
    let rawTitle: String
    let stageLabel: String
    let difficulty: String
    let readingMinutesLabel: String
    let title: AttributedString
    let subtitle: AttributedString?
    let epigraphQuote: AttributedString?
    let epigraphQuoteWideSurface: PreparedProseSurface?
    let epigraphQuoteNarrowSurface: PreparedProseSurface?
    let epigraphSource: String?
    let epigraphHighlightKey: String
    let learningGoals: [PreparedLearningGoal]
}

struct PreparedSectionMeta: Identifiable, Equatable, Sendable {
    let id: String
    let index: Int
    let indexLabel: String
    let rawHeading: String
    let heading: AttributedString
    let blockFraction: Double
}

struct PreparedSectionHeading: Equatable, Sendable {
    let sectionId: String
    let indexLabel: String
    let index: Int
    let totalSections: Int
    let heading: AttributedString
    let headingSurface: PreparedProseSurface
}

struct PreparedKeyPointItem: Identifiable, Equatable, Sendable {
    let id: String
    let indexLabel: String
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

struct PreparedKeyPoints: Equatable, Sendable {
    let chapterId: Int
    let sectionId: String
    let items: [PreparedKeyPointItem]
}

struct CodeTokenHitRect: Equatable, Sendable {
    let rect: CGRect
    let token: String
}

struct PreparedCodeSurface: Equatable, Sendable {
    let cacheId: String
    let rawCode: String
    let tokens: [HaskellSyntaxHighlighter.SyntaxToken]
    let tokenHitRects: [CodeTokenHitRect]
    let isSyntaxHighlighted: Bool
    let fontSize: CGFloat
    let lineSpacing: CGFloat
    let baseLineHeight: CGFloat
    let lineCount: Int
    let maxVisualColumns: Int
    let contentWidth: CGFloat
    let contentHeight: CGFloat
    let showsLeftRail: Bool
    let showsGutter: Bool
    let gutterWidth: CGFloat
    let leadingPadding: CGFloat
    let trailingPadding: CGFloat
    let topPadding: CGFloat
    let bottomPadding: CGFloat
    let showsScrollIndicators: Bool
    let usesHeaderBackground: Bool

    var totalHeight: CGFloat {
        ceil(topPadding + contentHeight + bottomPadding)
    }

    var codeCanvasWidth: CGFloat {
        ceil(leadingPadding + contentWidth + trailingPadding)
    }

    var fixedLeadingChromeWidth: CGFloat {
        (showsLeftRail ? 7.0 : 0.0) + (showsGutter ? (gutterWidth + 0.5) : 0.0)
    }

    var naturalTotalWidth: CGFloat {
        fixedLeadingChromeWidth + codeCanvasWidth
    }

    var isTinySyncCandidate: Bool {
        lineCount <= 2 && rawCode.utf8.count <= 96
    }

    static func == (lhs: PreparedCodeSurface, rhs: PreparedCodeSurface) -> Bool {
        lhs.cacheId == rhs.cacheId
    }

    private static let skippedSyntaxKeywords: Set<String> = [
        "module", "where", "import", "qualified", "as", "hiding",
        "data", "newtype", "type", "class", "instance", "deriving",
        "stock", "anyclass", "via",
        "let", "in", "case", "of", "if", "then", "else", "do", "forall",
        "infix", "infixl", "infixr", "family", "default"
    ]

    private static let skippedSyntaxOperators: Set<String> = [
        "=", "::", "->", "<-", "=>", "|", "\\", "@", "~", "..", "_", ",", ";", "!", "?", "#"
    ]

    private struct TokenHitLayoutCursor {
        let cellWidth: CGFloat
        let measureAttrs: [NSAttributedString.Key: Any]
        let baseLineHeight: CGFloat
        let lineStep: CGFloat
        let leadingPadding: CGFloat
        let topPadding: CGFloat
        let tabInterval: CGFloat
        var lineIdx: Int = 0
        var cursorX: CGFloat = 0
        var rects: [CodeTokenHitRect] = []

        func advanceWidth(for text: String) -> CGFloat {
            var width: CGFloat = 0
            var hasNonAscii = false
            for scalar in text.unicodeScalars {
                if scalar == "\t" {
                    let nextTab = (floor((cursorX + width) / tabInterval) + 1.0) * tabInterval
                    width = nextTab - cursorX
                } else if scalar.value > 0x7F {
                    hasNonAscii = true
                    break
                } else {
                    width += cellWidth
                }
            }
            if !hasNonAscii {
                return width
            }
            return (text as NSString).size(withAttributes: measureAttrs).width
        }

        mutating func appendRect(token: String, x: CGFloat, width: CGFloat, line: Int) {
            guard width >= 2 else { return }
            let rect = CGRect(
                x: leadingPadding + x,
                y: topPadding + CGFloat(line) * lineStep,
                width: width,
                height: baseLineHeight
            )
            rects.append(CodeTokenHitRect(rect: rect, token: token))
        }

        mutating func scanPlainLineSegment(_ segment: String) {
            let chars = Array(segment)
            let count = chars.count
            var i = 0
            var segX = cursorX

            while i < count {
                let c = chars[i]
                if c == "`" {
                    // Backtick infix identifier like `div` or `mod`
                    var j = i + 1
                    while j < count && chars[j] != "`" && !chars[j].isWhitespace {
                        j += 1
                    }
                    if j < count && chars[j] == "`" && j > i + 1 {
                        let inner = String(chars[(i + 1)..<j])
                        let full = String(chars[i...j])
                        let w = advanceWidth(for: full)
                        if inner.count >= 2 && !PreparedCodeSurface.skippedSyntaxKeywords.contains(inner) {
                            appendRect(token: inner, x: segX, width: w, line: lineIdx)
                        }
                        segX += w
                        i = j + 1
                        continue
                    }
                }

                if c.isASCII && (c.isLetter || c == "_") {
                    let start = i
                    i += 1
                    while i < count {
                        let ch = chars[i]
                        if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "'") {
                            i += 1
                        } else {
                            break
                        }
                    }
                    let word = String(chars[start..<i])
                    let w = CGFloat(word.count) * cellWidth
                    // Skip 1-char lowercase variables (x, y, n, f, g...) and keywords
                    let isSingleLower = word.count == 1 && (word.first?.isLowercase == true || word == "_")
                    if !isSingleLower && !PreparedCodeSurface.skippedSyntaxKeywords.contains(word) {
                        appendRect(token: word, x: segX, width: w, line: lineIdx)
                    }
                    segX += w
                    continue
                }

                // Advance single character
                if c == "\t" {
                    segX = (floor(segX / tabInterval) + 1.0) * tabInterval
                } else if c.isASCII {
                    segX += cellWidth
                } else {
                    segX += (String(c) as NSString).size(withAttributes: measureAttrs).width
                }
                i += 1
            }
            cursorX = segX
        }

        mutating func tryConsumeQualifiedIdentifier(
            tokens: [HaskellSyntaxHighlighter.SyntaxToken],
            at idx: Int
        ) -> Bool {
            let token = tokens[idx]
            guard token.kind == .typeName,
                  idx + 2 < tokens.count,
                  tokens[idx + 1].kind == .operator,
                  tokens[idx + 1].text == ".",
                  tokens[idx + 2].kind == .plain,
                  let firstChar = tokens[idx + 2].text.first,
                  firstChar.isASCII && firstChar.isLetter else {
                return false
            }

            let plainChars = Array(tokens[idx + 2].text)
            var wordEnd = 0
            while wordEnd < plainChars.count {
                let ch = plainChars[wordEnd]
                if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "'") {
                    wordEnd += 1
                } else {
                    break
                }
            }
            guard wordEnd >= 2 else { return false }

            let memberName = String(plainChars[0..<wordEnd])
            let combined = "\(token.text).\(memberName)"
            let totalW = CGFloat(combined.count) * cellWidth
            appendRect(token: combined, x: cursorX, width: totalW, line: lineIdx)
            cursorX += totalW

            if wordEnd < plainChars.count {
                let remainder = String(plainChars[wordEnd..<plainChars.count])
                let remLines = remainder.split(separator: "\n", omittingEmptySubsequences: false)
                for (rIdx, sub) in remLines.enumerated() {
                    if rIdx > 0 {
                        lineIdx += 1
                        cursorX = 0
                    }
                    if !sub.isEmpty {
                        scanPlainLineSegment(String(sub))
                    }
                }
            }
            return true
        }

        mutating func consumeSyntaxToken(_ token: HaskellSyntaxHighlighter.SyntaxToken) {
            let lines = token.text.split(separator: "\n", omittingEmptySubsequences: false)
            for (lIdx, sub) in lines.enumerated() {
                if lIdx > 0 {
                    lineIdx += 1
                    cursorX = 0
                }
                let text = String(sub)
                guard !text.isEmpty else { continue }

                switch token.kind {
                case .comment, .literal, .keyword:
                    cursorX += advanceWidth(for: text)

                case .typeName:
                    let w = advanceWidth(for: text)
                    if text.count >= 2 && !PreparedCodeSurface.skippedSyntaxKeywords.contains(text) {
                        appendRect(token: text, x: cursorX, width: w, line: lineIdx)
                    }
                    cursorX += w

                case .operator:
                    let w = advanceWidth(for: text)
                    if !PreparedCodeSurface.skippedSyntaxOperators.contains(text) {
                        appendRect(token: text, x: cursorX, width: w, line: lineIdx)
                    }
                    cursorX += w

                case .plain:
                    scanPlainLineSegment(text)
                }
            }
        }
    }

    /// Computes exact hit-test rectangles for meaningful Haskell identifiers, typeclasses, constructors,
    /// and operators off-main-thread during `PreparedChapterBuilder.build` (zero runtime layout cost!).
    private static func buildTokenHitRects(
        tokens: [HaskellSyntaxHighlighter.SyntaxToken],
        regularFont: UIFont,
        baseLineHeight: CGFloat,
        lineSpacing: CGFloat,
        leadingPadding: CGFloat,
        topPadding: CGFloat,
        tabInterval: CGFloat
    ) -> [CodeTokenHitRect] {
        guard !tokens.isEmpty else { return [] }
        let cellWidth = ("M" as NSString).size(withAttributes: [.font: regularFont]).width
        var layout = TokenHitLayoutCursor(
            cellWidth: cellWidth,
            measureAttrs: [.font: regularFont],
            baseLineHeight: baseLineHeight,
            lineStep: baseLineHeight + lineSpacing,
            leadingPadding: leadingPadding,
            topPadding: topPadding,
            tabInterval: tabInterval
        )
        layout.rects.reserveCapacity(min(tokens.count, 48))

        var idx = 0
        while idx < tokens.count {
            // Combine adjacent qualified identifier like `Map.lookup` / `T.pack` into one tap target
            if layout.tryConsumeQualifiedIdentifier(tokens: tokens, at: idx) {
                idx += 3
                continue
            }
            layout.consumeSyntaxToken(tokens[idx])
            idx += 1
        }

        return layout.rects
    }

    static func make(
        rawCode: String,
        isSyntaxHighlighted: Bool,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        showsLeftRail: Bool = false,
        showsGutter: Bool = false,
        leadingPadding: CGFloat = 0,
        trailingPadding: CGFloat = 0,
        topPadding: CGFloat = 0,
        bottomPadding: CGFloat = 0,
        showsScrollIndicators: Bool = true,
        usesHeaderBackground: Bool = false
    ) -> PreparedCodeSurface {
        let tokens = isSyntaxHighlighted ? HaskellSyntaxHighlighter.tokenize(rawCode) : []
        let regularFont = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let baseLineHeight = ceil(regularFont.lineHeight)

        let asciiAdvance = fontSize * 0.615
        let wideAdvance = fontSize * 1.04

        var lineCount = 1
        var maxCols = 0
        var curCols = 0
        var maxWidth: CGFloat = 0
        var curWidth: CGFloat = 0

        for scalar in rawCode.unicodeScalars {
            if scalar == "\n" {
                lineCount += 1
                if curCols > maxCols { maxCols = curCols }
                if curWidth > maxWidth { maxWidth = curWidth }
                curCols = 0
                curWidth = 0
            } else if scalar == "\t" {
                curCols += 4
                curWidth += asciiAdvance * 4.0
            } else if scalar.value >= 0x2E80 {
                curCols += 2
                curWidth += wideAdvance
            } else if scalar.value >= 0x2190 {
                curCols += 2
                curWidth += wideAdvance
            } else {
                curCols += 1
                curWidth += asciiAdvance
            }
        }
        maxCols = max(maxCols, curCols)
        maxWidth = max(maxWidth, curWidth)

        let resolvedShowsGutter = showsGutter && lineCount >= 2
        let digitsCount = resolvedShowsGutter ? String(lineCount).count : 0
        let gutterWidth: CGFloat = resolvedShowsGutter
            ? ceil(20.0 + CGFloat(digitsCount) * (fontSize * 0.63))
            : 0
        let contentWidth = ceil(max(12.0, maxWidth + 6.0))
        let contentHeight = ceil(
            CGFloat(lineCount) * baseLineHeight
                + CGFloat(max(0, lineCount - 1)) * lineSpacing
                + 2.0
        )

        let hitRects: [CodeTokenHitRect] = isSyntaxHighlighted
            ? buildTokenHitRects(
                tokens: tokens,
                regularFont: regularFont,
                baseLineHeight: baseLineHeight,
                lineSpacing: lineSpacing,
                leadingPadding: leadingPadding,
                topPadding: topPadding,
                tabInterval: fontSize * 0.615 * 4.0
            )
            : []

        // Deterministic dual 64-bit FNV-1a fingerprint (zero Hasher random seed, O(1) Equatable)
        var h1: UInt64 = 14_695_981_039_346_656_037
        var h2: UInt64 = 10_995_116_282_11
        for byte in rawCode.utf8 {
            h1 ^= UInt64(byte)
            h1 = h1 &* 1_099_511_628_211
            h2 = ((h2 << 5) &+ h2) ^ UInt64(byte)
        }
        let fsBucket = Int((fontSize * 2).rounded())
        let lsBucket = Int((lineSpacing * 2).rounded())
        let flags = (isSyntaxHighlighted ? 1 : 0)
            | (showsLeftRail ? 2 : 0)
            | (resolvedShowsGutter ? 4 : 0)
            | (showsScrollIndicators ? 8 : 0)
            | (usesHeaderBackground ? 16 : 0)
        let padKey = "\(Int(leadingPadding))_\(Int(trailingPadding))_\(Int(topPadding))_\(Int(bottomPadding))"
        let cacheId = "\(rawCode.utf8.count)_\(String(h1, radix: 16))_\(String(h2, radix: 16))_\(fsBucket)_\(lsBucket)_\(flags)_\(padKey)"

        return PreparedCodeSurface(
            cacheId: cacheId,
            rawCode: rawCode,
            tokens: tokens,
            tokenHitRects: hitRects,
            isSyntaxHighlighted: isSyntaxHighlighted,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            baseLineHeight: baseLineHeight,
            lineCount: lineCount,
            maxVisualColumns: maxCols,
            contentWidth: contentWidth,
            contentHeight: contentHeight,
            showsLeftRail: showsLeftRail,
            showsGutter: resolvedShowsGutter,
            gutterWidth: gutterWidth,
            leadingPadding: leadingPadding,
            trailingPadding: trailingPadding,
            topPadding: topPadding,
            bottomPadding: bottomPadding,
            showsScrollIndicators: showsScrollIndicators,
            usesHeaderBackground: usesHeaderBackground
        )
    }
}

// MARK: - Pre-Tokenized Off-Main-Thread Prose Surface Model (Zero Main-Thread CoreText During 120Hz Scroll)

enum ProseTypographyStyle: UInt8, Hashable, Sendable {
    case body
    case bodyTight
    case lead
    case sectionHeading
    case keyPoint
    case caption
    case captionAiry
    case footnote
    case footnoteStep
    case cardTitle
    case epigraphWide
    case epigraphNarrow

    func basePointSize(for scale: ReaderFontScale) -> CGFloat {
        switch self {
        case .body, .bodyTight:
            return scale.bodyPointSize
        case .lead:
            return round(18.5 * scale.scaleFactor)
        case .sectionHeading:
            return round(22 * scale.scaleFactor)
        case .keyPoint:
            return scale.scaledPoints(16)
        case .caption, .captionAiry:
            return scale.scaledPoints(14.5)
        case .footnote, .footnoteStep:
            return scale.scaledPoints(13)
        case .cardTitle:
            return scale.scaledPoints(16.5)
        case .epigraphWide:
            return round(16.5 * scale.scaleFactor)
        case .epigraphNarrow:
            return round(16.0 * scale.scaleFactor)
        }
    }

    func lineSpacing(for scale: ReaderFontScale) -> CGFloat {
        switch self {
        case .body:
            return scale.lineSpacing
        case .bodyTight:
            return max(2.0, scale.lineSpacing - 1.5)
        case .lead:
            return scale.lineSpacing + 0.5
        case .sectionHeading:
            return 6.0
        case .keyPoint:
            return 7.0 * scale.scaleMultiplier
        case .caption:
            return 5.0 * scale.scaleMultiplier
        case .captionAiry:
            return 6.5 * scale.scaleMultiplier
        case .footnote:
            return 4.5 * scale.scaleMultiplier
        case .footnoteStep:
            return 5.5 * scale.scaleMultiplier
        case .cardTitle:
            return 6.0 * scale.scaleMultiplier
        case .epigraphWide:
            return 8.0
        case .epigraphNarrow:
            return 7.5
        }
    }
}

enum ProseInkTone: UInt8, Hashable, Sendable {
    case ink
    case secondaryInk
    case codeMuted
}

enum ProseBackgroundKind: UInt8, Hashable, Sendable {
    case canvas
    case folio
    case pitfallBackground
    case codeHeader
}

enum ProseInlineToken: Sendable {
    case plain(String)
    case bold(String)
    case code(
        protectedText: String,
        isBold: Bool,
        needsLeadingHair: Bool,
        needsTrailingHair: Bool
    )
}

struct PreparedProseSurface: Equatable, Sendable {
    let cacheId: String
    let rawText: String
    let accessibilityText: String
    let tokens: [ProseInlineToken]
    let style: ProseTypographyStyle
    let inkTone: ProseInkTone
    let background: ProseBackgroundKind
    let fontScale: ReaderFontScale
    let dynamicTypeMultiplier: CGFloat
    let codePointSize: CGFloat
    let isHighContrast: Bool
    let isHeaderTrait: Bool
    let usesBreakoutWidth: Bool
    let widthInset: CGFloat
    let defaultWidthHint: CGFloat

    static func == (lhs: PreparedProseSurface, rhs: PreparedProseSurface) -> Bool {
        lhs.cacheId == rhs.cacheId
    }

    var effectivePointSize: CGFloat {
        let base = style.basePointSize(for: fontScale)
        guard dynamicTypeMultiplier != 1.0 else { return base }
        return (base * dynamicTypeMultiplier * 2.0).rounded() / 2.0
    }

    var effectiveLineSpacing: CGFloat {
        let base = style.lineSpacing(for: fontScale)
        guard dynamicTypeMultiplier != 1.0 else { return base }
        return (base * (1.0 + (dynamicTypeMultiplier - 1.0) * 0.65) * 2.0).rounded() / 2.0
    }

    func estimatedHeight(forColumnWidth columnWidth: CGFloat = 700) -> CGFloat {
        let usableWidth = max(160, columnWidth - widthInset)
        let fontSize = effectivePointSize
        let lineSpacing = effectiveLineSpacing
        let avgCharWidth: CGFloat = fontSize * 0.92
        let charsPerLine = max(8.0, Double(usableWidth / avgCharWidth))
        let visualUnits = Self.estimateVisualUnits(accessibilityText)
        let lines = max(1, Int(ceil(visualUnits / charsPerLine)))
        let lineH = ceil(fontSize * 1.32)
        return ceil(CGFloat(lines) * lineH + CGFloat(max(0, lines - 1)) * lineSpacing + 2.0)
    }

    private static func estimateVisualUnits(_ text: String) -> Double {
        var units: Double = 0
        for scalar in text.unicodeScalars {
            if scalar == "\n" {
                units += 28.0
            } else if scalar.value >= 0x2E80 {
                units += 1.0
            } else {
                units += 0.54
            }
        }
        return max(1.0, units)
    }

    static func make(
        rawText: String,
        style: ProseTypographyStyle,
        inkTone: ProseInkTone,
        background: ProseBackgroundKind,
        fontScale: ReaderFontScale,
        dynamicTypeMultiplier: CGFloat = 1.0,
        codePointSize: CGFloat,
        isHighContrast: Bool,
        isHeaderTrait: Bool = false,
        usesBreakoutWidth: Bool = false,
        widthInset: CGFloat = 0,
        defaultWidthHint: CGFloat = 700
    ) -> PreparedProseSurface {
        let tokens = tokenizeInlineMarkdown(rawText)
        let accessibilityText: String
        if rawText.contains("`") || rawText.contains("**") {
            var plain = ""
            plain.reserveCapacity(rawText.count)
            for token in tokens {
                switch token {
                case .plain(let s), .bold(let s):
                    plain.append(s)
                case .code(let protectedText, _, _, _):
                    plain.append(protectedText.replacingOccurrences(of: "\u{2060}", with: ""))
                }
            }
            accessibilityText = plain
        } else {
            accessibilityText = rawText
        }

        // Deterministic dual 64-bit FNV-1a fingerprint (zero Hasher random seed, O(1) Equatable)
        var h1: UInt64 = 14_695_981_039_346_656_037
        var h2: UInt64 = 10_995_116_282_11
        for byte in rawText.utf8 {
            h1 ^= UInt64(byte)
            h1 = h1 &* 1_099_511_628_211
            h2 = ((h2 << 5) &+ h2) ^ UInt64(byte)
        }
        let codeBucket = Int((codePointSize * 2).rounded())
        let dtBucket = Int((dynamicTypeMultiplier * 100.0).rounded())
        let scaleIdx: UInt8 = switch fontScale {
        case .compact: 0
        case .standard: 1
        case .large: 2
        }
        let dtSuffix = dtBucket == 100 ? "" : "_dt\(dtBucket)"
        let cacheId = "p_\(rawText.utf8.count)_\(String(h1, radix: 16))_\(String(h2, radix: 16))_\(style.rawValue)_\(inkTone.rawValue)_\(background.rawValue)_\(scaleIdx)_\(codeBucket)_\(isHighContrast ? 1 : 0)\(dtSuffix)"

        return PreparedProseSurface(
            cacheId: cacheId,
            rawText: rawText,
            accessibilityText: accessibilityText,
            tokens: tokens,
            style: style,
            inkTone: inkTone,
            background: background,
            fontScale: fontScale,
            dynamicTypeMultiplier: dynamicTypeMultiplier,
            codePointSize: codePointSize,
            isHighContrast: isHighContrast,
            isHeaderTrait: isHeaderTrait,
            usesBreakoutWidth: usesBreakoutWidth,
            widthInset: widthInset,
            defaultWidthHint: max(120, defaultWidthHint - widthInset)
        )
    }

    /// Mirrors `EditorialInlineMarkdown.tokenize` with 100% parity (CommonMark multi-backtick spans,
    /// Haskell infix backticks like `` `92 `div` 10` ``, `**bold**`, nested `**`code`**`, and optical hair spaces).
    private static func tokenizeInlineMarkdown(_ input: String) -> [ProseInlineToken] {
        guard !input.isEmpty else { return [] }
        if !input.contains("`") && !input.contains("**") {
            return [.plain(input)]
        }

        let chars = Array(input)
        let n = chars.count
        var tokens: [ProseInlineToken] = []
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
            if c == "`", let span = parseCodeSpan(in: chars, from: i, limit: n) {
                let prevChar = i > 0 ? chars[i - 1] : nil
                let nextChar = span.nextIndex < n ? chars[span.nextIndex] : nil
                flushPlain()
                appendCodeToken(span.code, bold: false, prevChar: prevChar, nextChar: nextChar)
                i = span.nextIndex
                continue
            }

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

struct PreparedContrast: Equatable, Sendable {
    let title: AttributedString
    let imperativeLabel: String
    let imperativeSurface: PreparedCodeSurface
    let haskellSurface: PreparedCodeSurface
    let insight: AttributedString
    let insightSurface: PreparedProseSurface
}

struct PreparedDerivationHeader: Equatable, Sendable {
    let title: AttributedString
}

struct PreparedDerivationStepRow: Equatable, Sendable {
    let indexLabel: String
    let expressionSurface: PreparedCodeSurface
    let rawExpression: String
    let note: AttributedString
    let noteSurface: PreparedProseSurface
    let rawNote: String
    let isLast: Bool
}

struct PreparedPitfall: Equatable, Sendable {
    let title: AttributedString
    let body: AttributedString
    let bodySurface: PreparedProseSurface
    let wrongSurface: PreparedCodeSurface?
    let rightSurface: PreparedCodeSurface?
}

struct PreparedCodePlate: Equatable, Sendable {
    let title: AttributedString?
    let codeSurface: PreparedCodeSurface
    let lineCount: Int
    let outputSurface: PreparedCodeSurface?
    let description: AttributedString?
    let descriptionSurface: PreparedProseSurface?
    let typeQuery: String?
}

struct PreparedReductionHandoff: Equatable, Sendable {
    let scenarioId: String
    let num: String
    let totalSteps: Int
    let title: AttributedString
    let rawTitle: String
    let tagline: AttributedString?
    let expressionSurface: PreparedCodeSurface?
}

struct PreparedPlaygroundBridge: Equatable, Sendable {
    let kind: InteractivePlaygroundKind
    let badgeText: String
    let subtitleTag: String
    let title: String
    let description: String
    let highlightedSample: AttributedString
    let ctaLabel: String
    let iconName: String
}

struct PreparedCrossLinkItem: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let target: String
}

struct PreparedPlaygroundCrossLink: Identifiable, Equatable, Sendable {
    let id: String
    let kind: InteractivePlaygroundKind
    let label: String
    let iconName: String
}

struct PreparedCrossLinks: Equatable, Sendable {
    let chapterId: Int
    let reductions: [PreparedCrossLinkItem]
    let advancedReductions: [PreparedCrossLinkItem]
    let typeclasses: [PreparedCrossLinkItem]
    let typedHoles: [PreparedCrossLinkItem]
    let playgrounds: [PreparedPlaygroundCrossLink]
    let hackageRefs: [PreparedCrossLinkItem]
    let collapsedGhcExtensions: [PreparedGhcExtension]
}

struct PreparedGhcExtension: Equatable, Sendable {
    let name: String
    let status: String
    let since: String
    let isDefault: Bool
    let pragma: String
    let summary: AttributedString
    let summarySurface: PreparedProseSurface
    let example: PreparedCodePlate
}

struct PreparedDeepInsight: Equatable, Sendable {
    let tag: String
    let source: String
    let title: AttributedString
    let body: AttributedString
    let bodySurface: PreparedProseSurface
    let code: PreparedCodePlate?
}

struct PreparedPitfallSummaryItem: Equatable, Sendable {
    let indexLabel: String
    let title: AttributedString
    let detail: AttributedString
    let detailSurface: PreparedProseSurface
}

struct PreparedTakeawayItem: Identifiable, Equatable, Sendable {
    let id: String
    let index: Int
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

struct PreparedTakeaways: Equatable, Sendable {
    let chapterId: Int
    let items: [PreparedTakeawayItem]
}

struct PreparedQuizOption: Identifiable, Equatable, Sendable {
    let id: Int
    let letter: String
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

struct PreparedQuiz: Equatable, Sendable {
    let chapterId: Int
    let quizId: String
    let quizIndex: Int
    let chapterQuizIds: [String]
    let numberLabel: String
    let isInlinePulse: Bool
    let nextScrollAnchorId: String?
    let nextScrollLabel: String?
    let question: AttributedString
    let questionSurface: PreparedProseSurface
    let options: [PreparedQuizOption]
    let correctIndex: Int
    let hint: AttributedString
    let explanation: AttributedString
    let codeCheckSurface: PreparedCodeSurface?
}

struct PreparedQuizHeader: Equatable, Sendable {
    let chapterId: Int
    let chapterQuizIds: [String]
    let quizAnswerMap: [String: Int]
    let hasInlinePreCheckpoint: Bool
}

struct PreparedExerciseBlankSegment: Identifiable, Equatable, Sendable {
    let id: Int
    let text: String
    let blankIndex: Int?
}

struct PreparedExercisePracticeLine: Identifiable, Equatable, Sendable {
    let id: Int
    let segments: [PreparedExerciseBlankSegment]
}

struct PreparedExerciseTokenChoice: Identifiable, Equatable, Sendable {
    let id: String
    let text: String
    let isDistractor: Bool
}

struct PreparedExercisePractice: Equatable, Sendable {
    let lines: [PreparedExercisePracticeLine]
    let expectedTokens: [String]
    let choices: [PreparedExerciseTokenChoice]
}

struct PreparedExercise: Equatable, Sendable {
    let exerciseId: String
    let numberLabel: String
    let prompt: AttributedString
    let promptSurface: PreparedProseSurface
    let hint: AttributedString
    let solutionPlate: PreparedCodePlate
    let practice: PreparedExercisePractice
}

struct PreparedNextPreview: Equatable, Sendable {
    let nextNumber: String?
    let nextTitle: AttributedString?
    let previewText: AttributedString
    let previewSurface: PreparedProseSurface
}

struct PreparedChapterFooter: Equatable, Sendable {
    let chapterId: Int
    let chapterTitle: String
    let previous: PreparedChapterNavTarget?
    let next: PreparedChapterNavTarget?
    let preview: PreparedNextPreview?
}

struct PreparedConceptMediaItem: Identifiable, Equatable, Sendable {
    let id: String
    let item: AnimationManifestItem
    let mediaURL: URL?
}

struct PreparedConceptMedia: Equatable, Sendable {
    let chapterId: Int
    let items: [PreparedConceptMediaItem]
}

enum PreparedReaderBlockKind: Equatable, Sendable {
    case topAnchor(chapterId: Int)
    case opener(PreparedOpener)
    case conceptMedia(PreparedConceptMedia)
    case sectionHeading(PreparedSectionHeading)
    case leadParagraph(PreparedProseSurface)
    case bodyParagraph(PreparedProseSurface)
    case keyPoints(PreparedKeyPoints)
    case imperativeContrast(PreparedContrast)
    case derivationHeader(PreparedDerivationHeader)
    case derivationStep(PreparedDerivationStepRow)
    case pitfall(PreparedPitfall)
    case codePlate(PreparedCodePlate)
    case reductionHandoff(PreparedReductionHandoff)
    case playgroundBridge(PreparedPlaygroundBridge)
    case monographDivision(anchorId: String, indexLabel: String, title: String, subtitle: String?)
    case crossLinks(PreparedCrossLinks)
    case minorSubheading(String)
    case ghcExtension(PreparedGhcExtension)
    case deepInsight(PreparedDeepInsight)
    case pitfallSummaryItem(PreparedPitfallSummaryItem)
    case takeaways(PreparedTakeaways)
    case quizzesHeader(PreparedQuizHeader)
    case quiz(PreparedQuiz)
    case exercise(PreparedExercise)
    case notes(chapterId: Int)
    case footer(PreparedChapterFooter)
}

struct PreparedReaderBlock: Identifiable, Equatable, Sendable {
    let id: String
    let isBreakout: Bool
    let topSpacing: CGFloat
    let kind: PreparedReaderBlockKind
    var blockIndex: Int = 0
    var estimatedHeight: CGFloat = 96
    var cacheKey: PreparedChapterCacheKey = PreparedChapterCacheKey(
        chapterId: 0,
        isHighContrast: false,
        fontScale: .standard
    )

    /// O(1) structural identity comparison (zero deep `AttributedString` equality overhead during scroll/font-scale!)
    static func == (lhs: PreparedReaderBlock, rhs: PreparedReaderBlock) -> Bool {
        lhs.id == rhs.id
            && lhs.blockIndex == rhs.blockIndex
            && lhs.cacheKey == rhs.cacheKey
    }

    init(
        id: String,
        isBreakout: Bool = false,
        topSpacing: CGFloat = 18,
        scrollAnchorId: String? = nil,
        kind: PreparedReaderBlockKind
    ) {
        // Assign anchor ID directly as Identifiable `id` so ForEach serves ScrollViewReader natively with 0 extra `.id()` wrappers
        self.id = scrollAnchorId ?? id
        self.isBreakout = isBreakout
        self.topSpacing = topSpacing
        self.kind = kind
    }

    static func estimateHeight(for kind: PreparedReaderBlockKind, scaleFactor: CGFloat) -> CGFloat {
        let s = scaleFactor
        switch kind {
        case .topAnchor:
            return 1
        case .opener(let o):
            return round((o.epigraphQuote != nil ? 390 : 270) * s)
        case .conceptMedia(let m):
            return CGFloat(max(m.items.count, 1)) * 280
        case .sectionHeading(let h):
            return round(32 * s + h.headingSurface.estimatedHeight())
        case .leadParagraph(let surface):
            return surface.estimatedHeight()
        case .bodyParagraph(let surface):
            return surface.estimatedHeight()
        case .keyPoints(let kp):
            let itemsH = kp.items.reduce(CGFloat(0)) { $0 + $1.surface.estimatedHeight() + 18 }
            return round((54 * s) + itemsH)
        case .imperativeContrast(let c):
            let codeH = max(c.imperativeSurface.totalHeight, c.haskellSurface.totalHeight)
            return round((170 * s) + codeH)
        case .derivationHeader:
            return round(64 * s)
        case .derivationStep(let step):
            return round(step.expressionSurface.totalHeight + (52 * s))
        case .pitfall(let p):
            let codeH = max(p.wrongSurface?.totalHeight ?? 0, p.rightSurface?.totalHeight ?? 0)
            let extra: CGFloat = codeH > 0 ? (codeH + 54) : 0
            return round((148 * s) + extra)
        case .codePlate(let plate):
            let headerH: CGFloat = plate.title != nil ? 40 : 0
            let outputH: CGFloat = plate.outputSurface.map { $0.totalHeight + 24 } ?? 0
            let descH: CGFloat = plate.description != nil ? 44 : 0
            return round(headerH + plate.codeSurface.totalHeight + outputH + descH)
        case .reductionHandoff:
            return round(220 * s)
        case .playgroundBridge:
            return round(185 * s)
        case .monographDivision(_, _, _, let sub):
            return round((sub != nil ? 96 : 64) * s)
        case .crossLinks:
            return round(160 * s)
        case .minorSubheading:
            return round(36 * s)
        case .ghcExtension(let ext):
            return round((150 * s) + ext.example.codeSurface.totalHeight)
        case .deepInsight(let ins):
            let codeH: CGFloat = ins.code.map { 44 + $0.codeSurface.totalHeight } ?? 0
            return round((170 * s) + codeH)
        case .pitfallSummaryItem:
            return round(88 * s)
        case .takeaways(let t):
            return round((84 + CGFloat(t.items.count) * 64) * s)
        case .quizzesHeader:
            return round(82 * s)
        case .quiz(let q):
            return round((160 + CGFloat(q.options.count) * 62) * s)
        case .exercise:
            return round(154 * s)
        case .notes:
            return round(260 * s)
        case .footer:
            return round(280 * s)
        }
    }
}

struct PreparedChapterContent: Equatable, Sendable {
    let key: PreparedChapterCacheKey
    let chapterId: Int
    let formattedNumber: String
    let rawTitle: String
    let title: AttributedString
    let readingMinutes: Int
    let sectionsMeta: [PreparedSectionMeta]
    let sectionFractions: [Double]
    let checkpointAnchorId: String?
    let totalCheckpoints: Int
    let hasAppendix: Bool
    let blocks: [PreparedReaderBlock]
    let blockIndexById: [String: Int]
    let cumulativeEstimatedOffsets: [CGFloat]
    let codeSurfaces: [PreparedCodeSurface]
    let proseSurfaces: [PreparedProseSurface]

    /// O(1) deterministic equality via immutable cache key (eliminates `Array<PreparedReaderBlock>.==` / `AttributedString.==`!)
    static func == (lhs: PreparedChapterContent, rhs: PreparedChapterContent) -> Bool {
        lhs.key == rhs.key
    }
}

/// Bounded in-memory LRU cache keeping up to 48 theme-invariant prepared chapters (full 20-chapter book + multi-scale warm entries).
@MainActor
final class ReaderChapterPreparationCache {
    static let shared = ReaderChapterPreparationCache()

    private let maxEntries = 48
    private var entries: [PreparedChapterCacheKey: PreparedChapterContent] = [:]
    private var order: [PreparedChapterCacheKey] = []

    func contains(_ key: PreparedChapterCacheKey) -> Bool {
        entries[key] != nil
    }

    func get(_ key: PreparedChapterCacheKey) -> PreparedChapterContent? {
        guard let hit = entries[key] else { return nil }
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
            order.append(key)
        }
        return hit
    }

    func set(_ content: PreparedChapterContent, for key: PreparedChapterCacheKey) {
        entries[key] = content
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
        }
        order.append(key)
        while order.count > maxEntries {
            let evicted = order.removeFirst()
            entries.removeValue(forKey: evicted)
        }
    }
}

