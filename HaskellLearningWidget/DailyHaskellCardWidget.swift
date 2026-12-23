import AppIntents
import SwiftUI
import WidgetKit

// MARK: - iPadOS 17 Interactive Widget Intents

/// Toggles the front/back face of today's Haskell concept card directly on the Home Screen.
public struct FlipDailyCardIntent: AppIntent {
    public static let title: LocalizedStringResource = "翻转每日概念卡"
    public static let description: IntentDescription? = IntentDescription("在概念正面与核心解析背面之间切换当前桌面卡片。")
    public static let isDiscoverable: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        _ = DailyCardStore.shared.toggleFlip()
        WidgetCenter.shared.reloadTimelines(ofKind: DailyHaskellCardWidget.widgetKind)
        return .result()
    }
}

/// Cycles to the next non-repeating Haskell concept card for today without opening the app.
/// Automatically resets to the scheduled daily card on the next calendar day.
public struct CycleDailyCardIntent: AppIntent {
    public static let title: LocalizedStringResource = "下一张概念卡"
    public static let description: IntentDescription? = IntentDescription("在桌面小组件上切换到另一张 Haskell 核心概念卡。")
    public static let isDiscoverable: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        _ = DailyCardStore.shared.advanceDailyCard()
        WidgetCenter.shared.reloadTimelines(ofKind: DailyHaskellCardWidget.widgetKind)
        return .result()
    }
}

// MARK: - Timeline Entry

public struct DailyHaskellCardEntry: TimelineEntry, Sendable {
    public let date: Date
    public let card: DailyFlashcard
    public let isFlipped: Bool
    public let cardIndex: Int
    public let totalCards: Int
    public let fullDateText: String
    public let shortDateText: String

    public init(
        date: Date,
        card: DailyFlashcard,
        isFlipped: Bool = false,
        cardIndex: Int = 0,
        totalCards: Int = 64,
        calendar: Calendar = .current
    ) {
        self.date = date
        self.card = card
        self.isFlipped = isFlipped
        self.cardIndex = cardIndex
        self.totalCards = totalCards
        self.fullDateText = DailyCardStore.fullDateStamp(for: date, calendar: calendar)
        self.shortDateText = DailyCardStore.shortDateStamp(for: date, calendar: calendar)
    }

    public init(
        date: Date,
        state: DailyCardState,
        calendar: Calendar = .current
    ) {
        self.init(
            date: date,
            card: state.card,
            isFlipped: state.isFlipped,
            cardIndex: state.cardIndex,
            totalCards: state.totalCards,
            calendar: calendar
        )
    }

    public var relevance: TimelineEntryRelevance? {
        TimelineEntryRelevance(score: 60, duration: 86_400)
    }
}

// MARK: - Timeline Provider

public struct DailyHaskellCardProvider: TimelineProvider {
    public typealias Entry = DailyHaskellCardEntry

    public init() {}

    public func placeholder(in context: Context) -> DailyHaskellCardEntry {
        DailyHaskellCardEntry(
            date: Date(),
            card: DailyCardStore.shared.placeholderCard,
            isFlipped: false,
            cardIndex: 0,
            totalCards: DailyCardStore.shared.cards.count
        )
    }

    public func getSnapshot(
        in context: Context,
        completion: @escaping (DailyHaskellCardEntry) -> Void
    ) {
        let now = Date()
        if context.isPreview {
            let idx = DailyCardStore.shared.cardIndex(for: now)
            let card = DailyCardStore.shared.cards[idx]
            completion(
                DailyHaskellCardEntry(
                    date: now,
                    card: card,
                    isFlipped: false,
                    cardIndex: idx,
                    totalCards: DailyCardStore.shared.cards.count
                )
            )
        } else {
            let state = DailyCardStore.shared.currentState(for: now)
            completion(DailyHaskellCardEntry(date: now, state: state))
        }
    }

    public func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<DailyHaskellCardEntry>) -> Void
    ) {
        let calendar = Calendar.current
        let now = Date()
        let tomorrowMidnight = DailyCardStore.nextMidnight(after: now, calendar: calendar)

        let todayState = DailyCardStore.shared.currentState(for: now, calendar: calendar)
        let tomorrowState = DailyCardStore.shared.currentState(for: tomorrowMidnight, calendar: calendar)

        let todayEntry = DailyHaskellCardEntry(
            date: now,
            state: todayState,
            calendar: calendar
        )
        let tomorrowEntry = DailyHaskellCardEntry(
            date: tomorrowMidnight,
            state: tomorrowState,
            calendar: calendar
        )

        let timeline = Timeline(
            entries: [todayEntry, tomorrowEntry],
            policy: .after(tomorrowMidnight)
        )
        completion(timeline)
    }
}

// MARK: - 2+1 Editorial Monochrome Widget Palette (Matches App 柔白 / 墨夜)

struct WidgetEditorialPalette: Sendable {
    let canvas: Color
    let codeWell: Color
    let controlFill: Color
    let ink: Color
    let secondaryInk: Color
    let mutedInk: Color
    let accent: Color
    let accentTint: Color
    let accentHairline: Color
    let codeInk: Color
    let codeComment: Color
    let hairline: Color
    let isDark: Bool

    static func resolved(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast
    ) -> WidgetEditorialPalette {
        let isHighContrast = (contrast == .increased)
        if colorScheme == .dark {
            // 墨夜 (#0D0F13) + Signature Studio Indigo (#6D84F6)
            return WidgetEditorialPalette(
                canvas: Color(widgetHex: 0x0D0F13),
                codeWell: Color(widgetHex: 0x151922),
                controlFill: Color(widgetHex: 0x1A1F2B),
                ink: Color(widgetHex: 0xECEDF0),
                secondaryInk: isHighContrast ? Color(widgetHex: 0xD2D8E3) : Color(widgetHex: 0xA2AAB9),
                mutedInk: isHighContrast ? Color(widgetHex: 0xB4BCCB) : Color(widgetHex: 0x848C9E),
                accent: isHighContrast ? Color(widgetHex: 0x99ADFF) : Color(widgetHex: 0x6D84F6),
                accentTint: Color(widgetHex: 0x6D84F6, alpha: isHighContrast ? 0.28 : 0.18),
                accentHairline: Color(widgetHex: 0x6D84F6, alpha: isHighContrast ? 0.60 : 0.36),
                codeInk: Color(widgetHex: 0xE6EAF2),
                codeComment: isHighContrast ? Color(widgetHex: 0xA8B1C4) : Color(widgetHex: 0x7E889C),
                hairline: Color(widgetHex: 0xECEDF0, alpha: isHighContrast ? 0.24 : 0.10),
                isDark: true
            )
        } else {
            // 柔白 (#FAF9F6) + Signature Studio Indigo (#2442A6)
            return WidgetEditorialPalette(
                canvas: Color(widgetHex: 0xFAF9F6),
                codeWell: Color(widgetHex: 0xF2F1EC),
                controlFill: Color(widgetHex: 0xECEBE5),
                ink: Color(widgetHex: 0x16171B),
                secondaryInk: isHighContrast ? Color(widgetHex: 0x2D303A) : Color(widgetHex: 0x545863),
                mutedInk: isHighContrast ? Color(widgetHex: 0x454954) : Color(widgetHex: 0x646975),
                accent: isHighContrast ? Color(widgetHex: 0x1A328A) : Color(widgetHex: 0x2442A6),
                accentTint: Color(widgetHex: 0x2442A6, alpha: isHighContrast ? 0.18 : 0.11),
                accentHairline: Color(widgetHex: 0x2442A6, alpha: isHighContrast ? 0.45 : 0.26),
                codeInk: Color(widgetHex: 0x16171B),
                codeComment: isHighContrast ? Color(widgetHex: 0x434854) : Color(widgetHex: 0x626875),
                hairline: Color(widgetHex: 0x16171B, alpha: isHighContrast ? 0.22 : 0.09),
                isDark: false
            )
        }
    }
}

private extension Color {
    init(widgetHex hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

// MARK: - Lightweight Editorial Text & Haskell Syntax Formatting (Zero Heavy Regex)

enum WidgetEditorialText {
    private static let haskellKeywords: Set<String> = [
        "class", "data", "deriving", "do", "else", "if", "import", "in",
        "infix", "infixl", "infixr", "instance", "let", "module", "newtype",
        "of", "qualified", "then", "type", "where", "case"
    ]

    /// Renders inline `` `code` `` spans cleanly as crisp monospace accent runs without raw backticks.
    static func inlineProse(
        _ raw: String,
        codeColor: Color,
        codePointSize: CGFloat
    ) -> AttributedString {
        guard raw.contains("`") else {
            return AttributedString(raw)
        }

        var result = AttributedString()
        var remaining = raw[...]
        var isCode = false

        while let tickIndex = remaining.firstIndex(of: "`") {
            let segment = remaining[..<tickIndex]
            if !segment.isEmpty {
                var part = AttributedString(segment)
                if isCode {
                    part.font = .system(size: codePointSize, weight: .medium, design: .monospaced)
                    part.foregroundColor = codeColor
                }
                result.append(part)
            }
            isCode.toggle()
            remaining = remaining[remaining.index(after: tickIndex)...]
        }

        if !remaining.isEmpty {
            result.append(AttributedString(remaining))
        }
        return result
    }

    /// 2+1 Monochrome syntax highlighting: neutral ink + Studio Indigo keywords/arrows + dimmed comments.
    static func highlightedCode(
        _ code: String,
        palette: WidgetEditorialPalette,
        isFullColor: Bool
    ) -> AttributedString {
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        var result = AttributedString()

        for (index, rawLine) in lines.enumerated() {
            let line = String(rawLine)
            if index > 0 {
                result.append(AttributedString("\n"))
            }

            if let commentRange = line.range(of: "--") {
                let codePart = String(line[..<commentRange.lowerBound])
                let commentPart = line[commentRange.lowerBound...]
                if !codePart.isEmpty {
                    result.append(highlightCodeSegment(codePart, palette: palette, isFullColor: isFullColor))
                }
                var commentAttr = AttributedString(commentPart)
                commentAttr.foregroundColor = isFullColor ? palette.codeComment : .secondary
                result.append(commentAttr)
            } else {
                result.append(highlightCodeSegment(line, palette: palette, isFullColor: isFullColor))
            }
        }
        return result
    }

    private static func highlightCodeSegment(
        _ segment: String,
        palette: WidgetEditorialPalette,
        isFullColor: Bool
    ) -> AttributedString {
        guard isFullColor else {
            var plain = AttributedString(segment)
            plain.foregroundColor = .primary
            return plain
        }

        var result = AttributedString()
        var i = segment.startIndex

        while i < segment.endIndex {
            let ch = segment[i]

            // Multi-character Haskell type/monad operators (::, ->, =>, <-, >>=)
            if let opLen = matchAccentOperator(in: segment, at: i) {
                let end = segment.index(i, offsetBy: opLen)
                var part = AttributedString(segment[i..<end])
                part.foregroundColor = palette.accent
                result.append(part)
                i = end
                continue
            }

            // Identifier / keyword scan
            if ch.isLetter || ch == "_" {
                var end = segment.index(after: i)
                while end < segment.endIndex {
                    let next = segment[end]
                    if next.isLetter || next.isNumber || next == "_" || next == "'" {
                        end = segment.index(after: end)
                    } else {
                        break
                    }
                }
                let word = String(segment[i..<end])
                var part = AttributedString(word)
                part.foregroundColor = haskellKeywords.contains(word) ? palette.accent : palette.codeInk
                result.append(part)
                i = end
                continue
            }

            // Neutral punctuation, literals, and whitespace
            let end = segment.index(after: i)
            var part = AttributedString(segment[i..<end])
            part.foregroundColor = palette.codeInk
            result.append(part)
            i = end
        }

        return result
    }

    private static func matchAccentOperator(in text: String, at index: String.Index) -> Int? {
        let tail = text[index...]
        if tail.hasPrefix(">>=") || tail.hasPrefix("=<<") || tail.hasPrefix("<*>") || tail.hasPrefix("<$>") {
            return 3
        }
        if tail.hasPrefix("::") || tail.hasPrefix("->") || tail.hasPrefix("=>") || tail.hasPrefix("<-") {
            return 2
        }
        return nil
    }
}

// MARK: - Root Widget View (Adapts Cleanly to Small, Medium, Large, and Lock Screen)

public struct DailyHaskellCardWidgetView: View {
    public let entry: DailyHaskellCardEntry
    private let familyOverride: WidgetFamily?

    @Environment(\.widgetFamily) private var environmentFamily
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.widgetRenderingMode) private var renderingMode

    public init(entry: DailyHaskellCardEntry, familyOverride: WidgetFamily? = nil) {
        self.entry = entry
        self.familyOverride = familyOverride
    }

    /// Exposed canvas color (`柔白` `#FAF9F6` / `墨夜` `#0D0F13`) for standalone preview/snapshot harnesses.
    public static func canvasColor(for colorScheme: ColorScheme) -> Color {
        WidgetEditorialPalette.resolved(colorScheme: colorScheme, contrast: .standard).canvas
    }

    private var effectiveFamily: WidgetFamily {
        familyOverride ?? environmentFamily
    }

    private var isFullColor: Bool {
        renderingMode == .fullColor
    }

    private var palette: WidgetEditorialPalette {
        WidgetEditorialPalette.resolved(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast
        )
    }

    public var body: some View {
        Group {
            switch effectiveFamily {
            case .systemSmall:
                SmallDailyCardLayout(
                    entry: entry,
                    palette: palette,
                    isFullColor: isFullColor
                )
            case .systemMedium:
                MediumDailyCardLayout(
                    entry: entry,
                    palette: palette,
                    isFullColor: isFullColor
                )
            case .systemLarge:
                LargeDailyCardLayout(
                    entry: entry,
                    palette: palette,
                    isFullColor: isFullColor
                )
            case .accessoryRectangular:
                AccessoryRectangularDailyCardLayout(
                    entry: entry
                )
            default:
                MediumDailyCardLayout(
                    entry: entry,
                    palette: palette,
                    isFullColor: isFullColor
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(entry.card.chapterURL)
        .containerBackground(for: .widget) {
            if isFullColor && effectiveFamily != .accessoryRectangular {
                palette.canvas
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - Quiet Interactive Widget Controls (Icon-Only Editorial Pills)

struct WidgetFlipButton: View {
    let isFlipped: Bool
    let palette: WidgetEditorialPalette
    let isFullColor: Bool
    let compact: Bool

    var body: some View {
        Button(intent: FlipDailyCardIntent()) {
            Image(systemName: isFlipped ? "arrow.uturn.backward" : "arrow.2.squarepath")
                .font(.system(size: compact ? 9.5 : 10, weight: .semibold))
                .foregroundStyle(iconForeground)
                .frame(width: compact ? 24 : 26, height: compact ? 20 : 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(pillFill)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(pillStroke, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .widgetAccentable(isFlipped)
        .accessibilityLabel(isFlipped ? "翻回概念正面" : "翻转查看核心解析")
    }

    private var iconForeground: Color {
        guard isFullColor else { return .primary }
        return isFlipped ? palette.accent : palette.mutedInk
    }

    private var pillFill: Color {
        guard isFullColor else {
            return Color.primary.opacity(isFlipped ? 0.14 : 0.06)
        }
        return isFlipped ? palette.accentTint : palette.controlFill
    }

    private var pillStroke: Color {
        guard isFullColor else {
            return Color.primary.opacity(isFlipped ? 0.30 : 0.14)
        }
        return isFlipped ? palette.accentHairline : palette.hairline
    }
}

struct WidgetCycleNextButton: View {
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        Button(intent: CycleDailyCardIntent()) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                .frame(width: 22, height: 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(isFullColor ? palette.controlFill : Color.primary.opacity(0.06))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isFullColor ? palette.hairline : Color.primary.opacity(0.14),
                            lineWidth: 0.5
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("切换下一张概念卡")
    }
}

// MARK: - Widget Configuration

public struct DailyHaskellCardWidget: Widget {
    nonisolated public static let widgetKind: String = "DailyHaskellCardWidget"
    public let kind: String = DailyHaskellCardWidget.widgetKind

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DailyHaskellCardProvider()) { entry in
            DailyHaskellCardWidgetView(entry: entry)
        }
        .configurationDisplayName("λ 每日概念")
        .description("每日呈现一张可翻转的 Haskell 核心概念卡片。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

// MARK: - Xcode Canvas Previews

#if DEBUG
#Preview("小尺寸 · 正面 / 背面", as: .systemSmall) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: false)
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: true)
}

#Preview("中尺寸 · 正面 / 背面", as: .systemMedium) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: false)
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: true)
}

#Preview("大尺寸 · 正面 / 背面", as: .systemLarge) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: false)
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: true)
}

#Preview("锁屏 · 每日概念", as: .accessoryRectangular) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: false)
}
#endif
