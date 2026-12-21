import SwiftUI
import WidgetKit

// MARK: - Timeline Entry

public struct DailyHaskellCardEntry: TimelineEntry, Sendable {
    public let date: Date
    public let card: DailyFlashcard
    public let fullDateText: String
    public let shortDateText: String

    public init(
        date: Date,
        card: DailyFlashcard,
        calendar: Calendar = .current
    ) {
        self.date = date
        self.card = card
        self.fullDateText = DailyCardStore.fullDateStamp(for: date, calendar: calendar)
        self.shortDateText = DailyCardStore.shortDateStamp(for: date, calendar: calendar)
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
            card: DailyCardStore.shared.placeholderCard
        )
    }

    public func getSnapshot(
        in context: Context,
        completion: @escaping (DailyHaskellCardEntry) -> Void
    ) {
        let now = Date()
        let card = DailyCardStore.shared.card(for: now)
        completion(DailyHaskellCardEntry(date: now, card: card))
    }

    public func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<DailyHaskellCardEntry>) -> Void
    ) {
        let calendar = Calendar.current
        let now = Date()
        let tomorrowMidnight = DailyCardStore.nextMidnight(after: now, calendar: calendar)

        let todayEntry = DailyHaskellCardEntry(
            date: now,
            card: DailyCardStore.shared.card(for: now, calendar: calendar),
            calendar: calendar
        )
        let tomorrowEntry = DailyHaskellCardEntry(
            date: tomorrowMidnight,
            card: DailyCardStore.shared.card(for: tomorrowMidnight, calendar: calendar),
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

private struct WidgetEditorialPalette: Sendable {
    let canvas: Color
    let codeWell: Color
    let ink: Color
    let secondaryInk: Color
    let mutedInk: Color
    let accent: Color
    let accentTint: Color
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
                ink: Color(widgetHex: 0xECEDF0),
                secondaryInk: isHighContrast ? Color(widgetHex: 0xD2D8E3) : Color(widgetHex: 0xA2AAB9),
                mutedInk: isHighContrast ? Color(widgetHex: 0xB4BCCB) : Color(widgetHex: 0x848C9E),
                accent: isHighContrast ? Color(widgetHex: 0x99ADFF) : Color(widgetHex: 0x6D84F6),
                accentTint: Color(widgetHex: 0x6D84F6, alpha: isHighContrast ? 0.22 : 0.14),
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
                ink: Color(widgetHex: 0x16171B),
                secondaryInk: isHighContrast ? Color(widgetHex: 0x2D303A) : Color(widgetHex: 0x545863),
                mutedInk: isHighContrast ? Color(widgetHex: 0x454954) : Color(widgetHex: 0x646975),
                accent: isHighContrast ? Color(widgetHex: 0x1A328A) : Color(widgetHex: 0x2442A6),
                accentTint: Color(widgetHex: 0x2442A6, alpha: isHighContrast ? 0.15 : 0.085),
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

// MARK: - Lightweight Editorial Text Formatting (Zero Heavy Regex)

private enum WidgetEditorialText {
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

    /// Formats a Haskell code snippet with subtle comment dimming so signatures stand out cleanly.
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
                let codePart = line[..<commentRange.lowerBound]
                let commentPart = line[commentRange.lowerBound...]
                if !codePart.isEmpty {
                    var codeAttr = AttributedString(codePart)
                    codeAttr.foregroundColor = isFullColor ? palette.codeInk : .primary
                    result.append(codeAttr)
                }
                var commentAttr = AttributedString(commentPart)
                commentAttr.foregroundColor = isFullColor ? palette.codeComment : .secondary
                result.append(commentAttr)
            } else {
                var codeAttr = AttributedString(line)
                codeAttr.foregroundColor = isFullColor ? palette.codeInk : .primary
                result.append(codeAttr)
            }
        }
        return result
    }
}

// MARK: - Root Widget View (Adapts Cleanly to Small, Medium, Large)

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
            if isFullColor {
                palette.canvas
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - 1. Small Layout (.systemSmall) — Compact Daily Concept Tile

private struct SmallDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top eyebrow: λ 每日概念 · Ch.XX
            HStack(spacing: 4) {
                Text("λ")
                    .font(.system(size: 12, weight: .bold, design: .serif))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .widgetAccentable()

                Text("每日概念 · Ch.\(entry.card.formattedChapterNumber)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 6)

            // Crisp serif concept title
            Text(entry.card.frontTitle)
                .font(.system(size: 14, weight: .semibold, design: .serif))
                .foregroundStyle(isFullColor ? palette.ink : .primary)
                .lineSpacing(1.5)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
                .layoutPriority(1)

            Spacer(minLength: 5)

            // Concise Haskell signature / code preview strip
            Text(entry.card.compactCodePreview)
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
                .lineSpacing(1.4)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4.5)
                .padding(.leading, 11)
                .padding(.trailing, 6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isFullColor ? palette.codeWell : Color.primary.opacity(0.06))
                )
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(isFullColor ? palette.accent.opacity(0.85) : Color.primary.opacity(0.65))
                        .frame(width: 2)
                        .padding(.vertical, 4.5)
                        .padding(.leading, 4.5)
                        .widgetAccentable()
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            isFullColor ? palette.hairline : Color.primary.opacity(0.14),
                            lineWidth: 0.5
                        )
                )

            Spacer(minLength: 5)

            // Bottom micro-tag: category + MM.DD
            HStack(alignment: .center, spacing: 4) {
                Text(entry.card.category)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isFullColor ? palette.accentTint : Color.primary.opacity(0.08))
                    )
                    .widgetAccentable()

                Spacer(minLength: 4)

                Text(entry.shortDateText)
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "每日概念，第 \(entry.card.chapterId) 章，\(entry.card.frontTitle)，\(entry.card.category)"
        )
    }
}

// MARK: - 2. Medium Layout (.systemMedium) — Editorial 2-Zone Card

private struct MediumDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top editorial eyebrow: λ 每日概念 · 第 XX 章 · category | MM.DD
            HStack(alignment: .center, spacing: 6) {
                HStack(spacing: 4) {
                    Text("λ")
                        .font(.system(size: 13, weight: .bold, design: .serif))
                        .foregroundStyle(isFullColor ? palette.accent : .primary)
                        .widgetAccentable()

                    Text("每日概念 · 第 \(entry.card.formattedChapterNumber) 章")
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                        .lineLimit(1)
                }

                Text(entry.card.category)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isFullColor ? palette.accentTint : Color.primary.opacity(0.08))
                    )
                    .widgetAccentable()

                Spacer(minLength: 4)

                Text(entry.shortDateText)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
            }

            Spacer(minLength: 4)

            // Serif concept title
            Text(entry.card.frontTitle)
                .font(.system(size: 15.5, weight: .semibold, design: .serif))
                .foregroundStyle(isFullColor ? palette.ink : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .layoutPriority(1)

            Spacer(minLength: 5)

            // Zone 1: Monospace Haskell signature / code specimen well
            WidgetCodePlate(
                code: entry.card.mediumCodeSnippet,
                fontSize: 10.5,
                lineLimit: 2,
                verticalPadding: 5.5,
                palette: palette,
                isFullColor: isFullColor
            )

            Spacer(minLength: 5)

            // Zone 2: Concise 2-line Chinese takeaway
            Text(
                WidgetEditorialText.inlineProse(
                    entry.card.conciseAnswerSummary,
                    codeColor: isFullColor ? palette.accent : .primary,
                    codePointSize: 10
                )
            )
            .font(.system(size: 11, weight: .regular))
            .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
            .lineSpacing(1.5)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "每日概念，第 \(entry.card.chapterId) 章，\(entry.card.frontTitle)。\(entry.card.conciseAnswerSummary)"
        )
    }
}

// MARK: - 3. Large Layout (.systemLarge) — Full Archival Monograph Specimen Card

private struct LargeDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top eyebrow: λ 每日概念 · YYYY.MM.DD · 第 XX 章 | category
            HStack(alignment: .center, spacing: 6) {
                HStack(spacing: 5) {
                    Text("λ")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundStyle(isFullColor ? palette.accent : .primary)
                        .widgetAccentable()

                    Text("每日概念 · \(entry.fullDateText) · 第 \(entry.card.formattedChapterNumber) 章")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 6)

                Text(entry.card.category)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isFullColor ? palette.accentTint : Color.primary.opacity(0.08))
                    )
                    .widgetAccentable()
            }

            Spacer(minLength: 8)

            // Editorial serif title
            Text(entry.card.frontTitle)
                .font(.system(size: 18.5, weight: .semibold, design: .serif))
                .foregroundStyle(isFullColor ? palette.ink : .primary)
                .lineSpacing(2)
                .lineLimit(2)
                .minimumScaleFactor(0.84)
                .layoutPriority(1)

            Spacer(minLength: 5)

            // Guiding question prompt
            Text(
                WidgetEditorialText.inlineProse(
                    entry.card.frontPrompt,
                    codeColor: isFullColor ? palette.accent : .primary,
                    codePointSize: 11
                )
            )
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
            .lineSpacing(1.8)
            .lineLimit(2)

            // Delicate architectural hairline divider
            Rectangle()
                .fill(isFullColor ? palette.hairline : Color.primary.opacity(0.16))
                .frame(height: 0.5)
                .padding(.vertical, 8)

            // Crisp monospace Haskell code block
            WidgetCodePlate(
                code: entry.card.largeCodeBlock,
                fontSize: 11,
                lineLimit: 4,
                verticalPadding: 7,
                palette: palette,
                isFullColor: isFullColor
            )

            Spacer(minLength: 8)

            // Clear Chinese explanation
            Text(
                WidgetEditorialText.inlineProse(
                    entry.card.conciseAnswerSummary,
                    codeColor: isFullColor ? palette.accent : .primary,
                    codePointSize: 11
                )
            )
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(isFullColor ? palette.ink.opacity(0.88) : .primary)
            .lineSpacing(2.2)
            .lineLimit(4)
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 6)

            // Bottom archival footer + deep-link CTA hint
            Rectangle()
                .fill(isFullColor ? palette.hairline : Color.primary.opacity(0.14))
                .frame(height: 0.5)
                .padding(.bottom, 7)

            HStack(alignment: .center, spacing: 6) {
                Text(entry.card.stageLabel)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text("轻点前往第 \(entry.card.formattedChapterNumber) 章精读 →")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .lineLimit(1)
                    .widgetAccentable()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "每日概念，第 \(entry.card.chapterId) 章，\(entry.card.frontTitle)。\(entry.card.conciseAnswerSummary)。轻点前往第 \(entry.card.chapterId) 章精读。"
        )
    }
}

// MARK: - Shared Editorial Code Plate

private struct WidgetCodePlate: View {
    let code: String
    let fontSize: CGFloat
    let lineLimit: Int
    let verticalPadding: CGFloat
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        Text(
            WidgetEditorialText.highlightedCode(
                code,
                palette: palette,
                isFullColor: isFullColor
            )
        )
        .font(.system(size: fontSize, weight: .regular, design: .monospaced))
        .lineSpacing(2.0)
        .lineLimit(lineLimit)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, verticalPadding)
        .padding(.leading, 15)
        .padding(.trailing, 9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isFullColor ? palette.codeWell : Color.primary.opacity(0.06))
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.25, style: .continuous)
                .fill(isFullColor ? palette.accent.opacity(0.82) : Color.primary.opacity(0.65))
                .frame(width: 2.5)
                .padding(.vertical, verticalPadding)
                .padding(.leading, 6.5)
                .widgetAccentable()
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isFullColor ? palette.hairline : Color.primary.opacity(0.14),
                    lineWidth: 0.5
                )
        )
    }
}

// MARK: - Widget Configuration

public struct DailyHaskellCardWidget: Widget {
    public let kind: String = "DailyHaskellCardWidget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DailyHaskellCardProvider()) { entry in
            DailyHaskellCardWidgetView(entry: entry)
        }
        .configurationDisplayName("λ 每日概念")
        .description("每天呈现一张与前日不同的 Haskell 核心概念卡片，支持小、中、大三种尺寸，轻点直达对应章节精读。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Xcode Canvas Previews

#if DEBUG
#Preview("小尺寸 · 每日概念", as: .systemSmall) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()))
    DailyHaskellCardEntry(
        date: DailyCardStore.nextMidnight(after: Date()),
        card: DailyCardStore.shared.card(for: DailyCardStore.nextMidnight(after: Date()))
    )
}

#Preview("中尺寸 · 每日概念", as: .systemMedium) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()))
}

#Preview("大尺寸 · 每日概念", as: .systemLarge) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()))
}
#endif
