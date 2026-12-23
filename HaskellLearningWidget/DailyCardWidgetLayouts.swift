import SwiftUI
import WidgetKit

// MARK: - 1. Small Layout (.systemSmall) — Compact Interactive Front ↔ Back Tile

struct SmallDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Quiet top line: λ Ch.XX + flip icon pill
            HStack(alignment: .center, spacing: 4) {
                Text("λ")
                    .font(.system(size: 12.5, weight: .bold, design: .serif))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .widgetAccentable()

                Text("Ch.\(entry.card.formattedChapterNumber)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                WidgetFlipButton(
                    isFlipped: entry.isFlipped,
                    palette: palette,
                    isFullColor: isFullColor,
                    compact: true
                )
            }

            if entry.isFlipped {
                smallBackContent
            } else {
                smallFrontContent
            }
        }
    }

    @ViewBuilder
    private var smallFrontContent: some View {
        Spacer(minLength: 6)

        Text(entry.card.frontTitle)
            .font(.system(size: 14, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineSpacing(1.5)
            .lineLimit(2)
            .minimumScaleFactor(0.80)
            .layoutPriority(1)

        Spacer(minLength: 6)

        WidgetCodePlate(
            code: entry.card.compactCodePreview,
            fontSize: 9.5,
            lineLimit: 2,
            verticalPadding: 5.5,
            cornerRadius: 6,
            leadingBarWidth: 2,
            palette: palette,
            isFullColor: isFullColor
        )
    }

    @ViewBuilder
    private var smallBackContent: some View {
        Spacer(minLength: 6)

        Text(entry.card.frontTitle)
            .font(.system(size: 11.5, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)

        Spacer(minLength: 5)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseIntuitionNote,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 9.5
            )
        )
        .font(.system(size: 10.5, weight: .regular))
        .foregroundStyle(isFullColor ? palette.secondaryInk : .primary)
        .lineSpacing(1.7)
        .lineLimit(5)
        .minimumScaleFactor(0.88)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 8)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(isFullColor ? palette.accent.opacity(0.85) : Color.primary.opacity(0.65))
                .frame(width: 2)
                .widgetAccentable()
        }

        Spacer(minLength: 0)
    }
}

// MARK: - 2. Medium Layout (.systemMedium) — Editorial Interactive 2-Zone Card

struct MediumDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Quiet top line: λ Ch.XX + flip / next-card icon pills
            HStack(alignment: .center, spacing: 5) {
                Text("λ")
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .widgetAccentable()

                Text("Ch.\(entry.card.formattedChapterNumber)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                WidgetFlipButton(
                    isFlipped: entry.isFlipped,
                    palette: palette,
                    isFullColor: isFullColor,
                    compact: false
                )

                if !entry.isFlipped {
                    WidgetCycleNextButton(
                        palette: palette,
                        isFullColor: isFullColor
                    )
                }
            }

            if entry.isFlipped {
                mediumBackContent
            } else {
                mediumFrontContent
            }
        }
    }

    @ViewBuilder
    private var mediumFrontContent: some View {
        Spacer(minLength: 5)

        Text(entry.card.frontTitle)
            .font(.system(size: 16, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .layoutPriority(1)

        Spacer(minLength: 6)

        WidgetCodePlate(
            code: entry.card.mediumCodeSnippet,
            fontSize: 10.5,
            lineLimit: 2,
            verticalPadding: 6,
            cornerRadius: 8,
            leadingBarWidth: 2.5,
            palette: palette,
            isFullColor: isFullColor
        )

        Spacer(minLength: 6)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseFrontPrompt,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 10
            )
        )
        .font(.system(size: 10.5, weight: .regular))
        .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
        .lineSpacing(1.5)
        .lineLimit(2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var mediumBackContent: some View {
        Spacer(minLength: 5)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseAnswerSummary,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 10
            )
        )
        .font(.system(size: 11, weight: .regular))
        .foregroundStyle(isFullColor ? palette.ink.opacity(0.90) : .primary)
        .lineSpacing(1.7)
        .lineLimit(3)
        .frame(maxWidth: .infinity, alignment: .leading)

        Spacer(minLength: 6)

        WidgetIntuitionPlate(
            text: entry.card.conciseIntuitionNote,
            fontSize: 10,
            lineLimit: 2,
            verticalPadding: 5,
            palette: palette,
            isFullColor: isFullColor
        )

        Spacer(minLength: 0)
    }
}

// MARK: - 3. Large Layout (.systemLarge) — Full Archival Monograph Specimen Card

struct LargeDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Quiet top line: λ Ch.XX · category + flip / next-card controls
            HStack(alignment: .center, spacing: 5) {
                Text("λ")
                    .font(.system(size: 14, weight: .bold, design: .serif))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .widgetAccentable()

                Text("Ch.\(entry.card.formattedChapterNumber) · \(entry.card.category)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 6)

                WidgetFlipButton(
                    isFlipped: entry.isFlipped,
                    palette: palette,
                    isFullColor: isFullColor,
                    compact: false
                )

                if !entry.isFlipped {
                    WidgetCycleNextButton(
                        palette: palette,
                        isFullColor: isFullColor
                    )
                }
            }

            if entry.isFlipped {
                largeBackContent
            } else {
                largeFrontContent
            }
        }
    }

    @ViewBuilder
    private var largeFrontContent: some View {
        Spacer(minLength: 12)

        Text(entry.card.frontTitle)
            .font(.system(size: 19.5, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineSpacing(2)
            .lineLimit(2)
            .minimumScaleFactor(0.84)
            .layoutPriority(1)

        Spacer(minLength: 8)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseFrontPrompt,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 11.5
            )
        )
        .font(.system(size: 12.5, weight: .regular))
        .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
        .lineSpacing(2.0)
        .lineLimit(3)

        Rectangle()
            .fill(isFullColor ? palette.hairline : Color.primary.opacity(0.16))
            .frame(height: 0.5)
            .padding(.vertical, 12)

        WidgetCodePlate(
            code: entry.card.largeCodeBlock,
            fontSize: 11,
            lineLimit: 5,
            verticalPadding: 9,
            cornerRadius: 8,
            leadingBarWidth: 2.5,
            palette: palette,
            isFullColor: isFullColor
        )

        Spacer(minLength: 0)
    }

    @ViewBuilder
    private var largeBackContent: some View {
        Spacer(minLength: 10)

        Text(entry.card.frontTitle)
            .font(.system(size: 16.5, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)

        Spacer(minLength: 8)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseAnswerSummary,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 11
            )
        )
        .font(.system(size: 12, weight: .regular))
        .foregroundStyle(isFullColor ? palette.ink.opacity(0.90) : .primary)
        .lineSpacing(2.2)
        .lineLimit(6)
        .frame(maxWidth: .infinity, alignment: .leading)

        Rectangle()
            .fill(isFullColor ? palette.hairline : Color.primary.opacity(0.16))
            .frame(height: 0.5)
            .padding(.vertical, 10)

        WidgetIntuitionPlate(
            text: entry.card.conciseIntuitionNote,
            fontSize: 11.5,
            lineLimit: 3,
            verticalPadding: 7,
            palette: palette,
            isFullColor: isFullColor
        )

        Spacer(minLength: 8)

        HStack(spacing: 4) {
            Text("第 \(entry.card.formattedChapterNumber) 章精读")
                .font(.system(size: 10.5, weight: .medium))
                .monospacedDigit()
            Image(systemName: "arrow.up.right")
                .font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(isFullColor ? palette.accent : .primary)
        .widgetAccentable()
    }
}

// MARK: - 4. Lock Screen / StandBy Layout (.accessoryRectangular)

struct AccessoryRectangularDailyCardLayout: View {
    let entry: DailyHaskellCardEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("λ")
                    .font(.system(size: 12.5, weight: .bold, design: .serif))
                    .widgetAccentable()

                Text(entry.card.frontTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .foregroundStyle(.primary)

            Text(entry.card.lockScreenSignature)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineSpacing(1.2)
                .lineLimit(2)
                .minimumScaleFactor(0.80)
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "每日概念，\(entry.card.frontTitle)，\(entry.card.lockScreenSignature)"
        )
    }
}

// MARK: - Shared Editorial Plates

struct WidgetCodePlate: View {
    let code: String
    let fontSize: CGFloat
    let lineLimit: Int
    let verticalPadding: CGFloat
    let cornerRadius: CGFloat
    let leadingBarWidth: CGFloat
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
        .lineSpacing(1.8)
        .lineLimit(lineLimit)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, verticalPadding)
        .padding(.leading, leadingBarWidth > 2 ? 15 : 11)
        .padding(.trailing, leadingBarWidth > 2 ? 9 : 7)
        .background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(isFullColor ? palette.codeWell : Color.primary.opacity(0.06))
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: leadingBarWidth / 2, style: .continuous)
                .fill(isFullColor ? palette.accent.opacity(0.84) : Color.primary.opacity(0.65))
                .frame(width: leadingBarWidth)
                .padding(.vertical, verticalPadding)
                .padding(.leading, leadingBarWidth > 2 ? 6.5 : 4.5)
                .widgetAccentable()
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    isFullColor ? palette.hairline : Color.primary.opacity(0.14),
                    lineWidth: 0.5
                )
        )
    }
}

struct WidgetIntuitionPlate: View {
    let text: String
    let fontSize: CGFloat
    let lineLimit: Int
    let verticalPadding: CGFloat
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        Text(
            WidgetEditorialText.inlineProse(
                text,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: max(fontSize - 0.5, 9.5)
            )
        )
        .font(.system(size: fontSize, weight: .regular))
        .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
        .lineSpacing(1.8)
        .lineLimit(lineLimit)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, verticalPadding)
        .padding(.leading, 13)
        .padding(.trailing, 9)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isFullColor ? palette.codeWell : Color.primary.opacity(0.06))
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(isFullColor ? palette.accent.opacity(0.85) : Color.primary.opacity(0.65))
                .frame(width: 2)
                .padding(.vertical, verticalPadding)
                .padding(.leading, 5.5)
                .widgetAccentable()
        }
    }
}
