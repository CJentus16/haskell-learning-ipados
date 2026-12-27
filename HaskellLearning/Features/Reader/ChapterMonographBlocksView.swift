import SwiftUI
import UIKit

// MARK: - Persistent Expansion State for Hosted Monograph Disclosures (Survives UICollectionView Cell Recycling)

@MainActor
@Observable
final class ReaderMonographExpansionState {
    private var goalsExpandedByChapter: [Int: Bool] = [:]
    private var advancedPreviewExpandedByChapter: [Int: Bool] = [:]
    private var introExtensionsExpandedByChapter: [Int: Bool] = [:]

    func isGoalsExpanded(for chapterId: Int) -> Bool {
        goalsExpandedByChapter[chapterId] ?? false
    }

    func setGoalsExpanded(_ expanded: Bool, for chapterId: Int) {
        if goalsExpandedByChapter[chapterId] != expanded {
            goalsExpandedByChapter[chapterId] = expanded
        }
    }

    func isAdvancedPreviewExpanded(for chapterId: Int) -> Bool {
        advancedPreviewExpandedByChapter[chapterId] ?? false
    }

    func setAdvancedPreviewExpanded(_ expanded: Bool, for chapterId: Int) {
        if advancedPreviewExpandedByChapter[chapterId] != expanded {
            advancedPreviewExpandedByChapter[chapterId] = expanded
        }
    }

    func isIntroExtensionsExpanded(for chapterId: Int) -> Bool {
        introExtensionsExpandedByChapter[chapterId] ?? false
    }

    func setIntroExtensionsExpanded(_ expanded: Bool, for chapterId: Int) {
        if introExtensionsExpandedByChapter[chapterId] != expanded {
            introExtensionsExpandedByChapter[chapterId] = expanded
        }
    }
}

// MARK: - 1. Museum-Grade Swiss-Japanese Monograph Opener (Zero Numeral Overlap)

struct MonographOpenerView: View {
    let opener: PreparedOpener
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let expansionState: ReaderMonographExpansionState?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    init(
        opener: PreparedOpener,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        expansionState: ReaderMonographExpansionState? = nil
    ) {
        self.opener = opener
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.expansionState = expansionState
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 28) {
                // 1. Architectural Colophon Folio Bar (permanent trailing lane for Apple Books Bookmark Ribbon)
                VStack(alignment: .leading, spacing: 12) {
                    HairlineDivider(structural: true)

                    colophonBar
                        .padding(.trailing, 46)
                }

                // 2. Sculptural Swiss-Japanese 2-Column / Stacked Title Composition (ZERO Overlap Guaranteed)
                if isWideDetail {
                    HStack(alignment: .top, spacing: 24) {
                        // Dedicated Left Editorial Margin Lane
                        VStack(alignment: .leading, spacing: 10) {
                            Text(opener.formattedNumber)
                                .font(.system(size: round(58 * fontScale.scaleFactor), weight: .light, design: .serif).monospacedDigit())
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)

                            Rectangle()
                                .fill(palette.accent)
                                .frame(width: 24, height: 2)
                        }
                        .frame(width: 82, alignment: .leading)
                        .padding(.top, 2)
                        .accessibilityHidden(true)

                        // Crisp 0.5pt architectural margin hairline
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: palette.isHighContrast ? 1.0 : 0.5)
                            .padding(.vertical, 4)
                            .accessibilityHidden(true)

                        // High-contrast Expressive Serif Display Title + Calm Subtitle Deck
                        titleDeckColumn
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        // Dedicated Top Margin Lane on narrow / compact layouts
                        HStack(alignment: .center, spacing: 12) {
                            Text(opener.formattedNumber)
                                .font(.system(size: round(42 * fontScale.scaleFactor), weight: .light, design: .serif).monospacedDigit())
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)

                            Rectangle()
                                .fill(palette.accent)
                                .frame(width: 22, height: 2)

                            Spacer(minLength: 0)
                        }
                        .accessibilityHidden(true)

                        titleDeckColumn
                    }
                }

                // 3. Tactile Architectural Epigraph Block (Apple Books Archival Amber-Gold Highlightable)
                if let quote = opener.epigraphQuote {
                    MonographEpigraphBlockView(
                        quote: quote,
                        quoteWideSurface: opener.epigraphQuoteWideSurface,
                        quoteNarrowSurface: opener.epigraphQuoteNarrowSurface,
                        source: opener.epigraphSource,
                        highlightKey: opener.epigraphHighlightKey,
                        fontScale: fontScale,
                        isWideDetail: isWideDetail
                    )
                }

                // 4. Clean Hairline-Bounded Preface Objectives (Silky EditorialFluidDisclosure, persisted across recycling)
                if !opener.learningGoals.isEmpty {
                    MonographObjectivesIndexView(
                        chapterId: opener.chapterId,
                        goals: opener.learningGoals,
                        fontScale: fontScale,
                        expansionState: expansionState
                    )
                } else {
                    HairlineDivider(structural: true)
                }
            }

            // Sculpted Tactile Animated Apple Books Bookmark Ribbon (Isolated Observer)
            AppleBooksBookmarkRibbonButton(
                chapterId: opener.chapterId,
                formattedNumber: opener.formattedNumber
            )
            .padding(.top, 0.5)
        }
    }

    private var titleDeckColumn: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(opener.title)
                .font(EditorialFonts.readerTitle(scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(6)
                .accessibilityAddTraits(.isHeader)

            if let subtitle = opener.subtitle {
                Text(subtitle)
                    .font(EditorialFonts.readerLead(scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var colophonBar: some View {
        let metaSummary = [opener.difficulty, opener.readingMinutesLabel]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        if isWideDetail {
            HStack(alignment: .center, spacing: 10) {
                colophonLeading
                Spacer(minLength: 12)
                colophonTrailing(metaSummary: metaSummary)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                colophonLeading
                colophonTrailing(metaSummary: metaSummary)
            }
        }
    }

    private var colophonLeading: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(opener.chapterNumberLabel)
                .font(
                    EditorialFonts.scaledCode(
                        12,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ).monospacedDigit()
                )
                .foregroundStyle(palette.accent)
                .tracking(0.6)

            if !opener.stageLabel.isEmpty {
                Rectangle()
                    .fill(palette.structuralRule)
                    .frame(width: 0.75, height: 10)
                    .accessibilityHidden(true)

                Text(opener.stageLabel)
                    .font(
                        EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }
        }
    }

    private func colophonTrailing(metaSummary: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if !metaSummary.isEmpty {
                Text(metaSummary)
                    .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            MonographChapterCompletionBadge(chapterId: opener.chapterId, fontScale: fontScale)
        }
    }
}

/// Sculpted Apple Books Bookmark Ribbon shape with a crisp classic swallowtail notch.
private struct BookmarkRibbonShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        var path = Path()
        let notchDepth = min(8.5, max(0, insetRect.height * 0.24))
        path.move(to: CGPoint(x: insetRect.minX, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.maxY))
        path.addLine(to: CGPoint(x: insetRect.midX, y: insetRect.maxY - notchDepth))
        path.addLine(to: CGPoint(x: insetRect.minX, y: insetRect.maxY))
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> BookmarkRibbonShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Tactile animated Apple Books Bookmark Ribbon pinned to the top-trailing folio rule.
/// Shares the exact unified `StudioBookmarkMotion` pop+tilt glyph impulse, `.symbolEffect(.replace)`,
/// `StudioHaptics.tap()`, and `StudioBookmarkFeedback.showHud(...)` with Hackage while preserving its ribbon silhouette.
private struct AppleBooksBookmarkRibbonButton: View {
    let chapterId: Int
    let formattedNumber: String

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var popNonce: Int = 0

    var body: some View {
        let isBookmarked = store.isBookmarked(chapterId)
        let ribbonSpring: Animation = isBookmarked
            ? .spring(response: 0.42, dampingFraction: 0.58)
            : StudioBookmarkMotion.stateSpring

        Button {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.tap()
            var nowBookmarked = false
            EditorialMotion.perform(ribbonSpring, reduceMotion: reduceMotion) {
                nowBookmarked = store.toggleChapterBookmarked(chapterId)
            }
            StudioBookmarkFeedback.showHud(
                store: store,
                isBookmarked: nowBookmarked,
                addedMessage: "已收藏第 \(formattedNumber) 章",
                removedMessage: "已取消收藏第 \(formattedNumber) 章"
            )
        } label: {
            ZStack(alignment: .top) {
                BookmarkRibbonShape()
                    .fill(isBookmarked ? palette.vermilion : palette.linen)
                    .overlay(
                        BookmarkRibbonShape()
                            .strokeBorder(
                                isBookmarked ? palette.vermilion : palette.hairline,
                                lineWidth: isBookmarked ? 0.5 : 0.75
                            )
                    )
                    .frame(width: isBookmarked ? 24 : 22, height: isBookmarked ? 46 : 25)
                    .scaleEffect(x: 1.0, y: isBookmarked ? 1.0 : 0.96, anchor: .top)

                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: isBookmarked ? 10.5 : 9.5, weight: .semibold))
                    .foregroundStyle(isBookmarked ? palette.accentForeground : palette.mutedInk)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .studioBookmarkPop(trigger: popNonce, reduceMotion: reduceMotion)
                    .padding(.top, isBookmarked ? 11 : 5)
                    .accessibilityHidden(true)
            }
            .animation(
                EditorialMotion.resolve(ribbonSpring, reduceMotion: reduceMotion),
                value: isBookmarked
            )
            .frame(width: EditorialMetrics.minTapTarget, height: 50, alignment: .topTrailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.84))
        .onChange(of: isBookmarked) { oldValue, newValue in
            if !oldValue && newValue {
                popNonce &+= 1
            }
        }
        .accessibilityLabel(isBookmarked ? "取消第 \(chapterId) 章书签" : "为第 \(chapterId) 章夹入书签")
        .accessibilityAddTraits(isBookmarked ? .isSelected : [])
    }
}

/// Isolated Apple Books archival-highlightable epigraph block aligned to the Swiss margin spine.
struct MonographEpigraphBlockView: View {
    let quote: AttributedString
    let quoteWideSurface: PreparedProseSurface?
    let quoteNarrowSurface: PreparedProseSurface?
    let source: String?
    let highlightKey: String
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = store.isHighlighted(highlightKey)
        let archival = ArchivalHighlightStyle.resolve(for: palette)
        let railColor = isHighlighted
            ? archival.rail
            : palette.accent.opacity(palette.isHighContrast ? 0.90 : 0.55)
        let quoteContent = HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Text(quote)
                    .font(.system(size: round((isWideDetail ? 16.5 : 16) * fontScale.scaleFactor), weight: .regular, design: .serif).italic())
                    .foregroundStyle(isHighlighted ? palette.ink : palette.secondaryInk)
                    .lineSpacing(isWideDetail ? 8 : 7.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let source {
                    Text("— \(source)")
                        .font(EditorialFonts.scaledFootnote(fontScale).italic())
                        .foregroundStyle(isHighlighted ? palette.secondaryInk : palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                ReaderInteractiveTapGate.markHandled()
                StudioHaptics.tap()
                EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                    store.toggleHighlight(highlightKey)
                }
            } label: {
                Image(systemName: isHighlighted ? "checkmark.circle.fill" : "highlighter")
                    .font(.system(size: 13.5, weight: isHighlighted ? .semibold : .regular))
                    .foregroundStyle(isHighlighted ? archival.icon : palette.mutedInk)
                    .frame(width: 32, height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(isHighlighted ? archival.wash : Color.clear)
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.78))
            .accessibilityLabel(isHighlighted ? "取消高亮本章题记" : "高亮收藏本章题记")
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        }
        .padding(.horizontal, isHighlighted ? 14 : 0)
        .padding(.vertical, isHighlighted ? 10 : 0)
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(archival.wash)
            }
        }
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(archival.border, lineWidth: 0.75)
            }
        }

        Group {
            if isWideDetail {
                HStack(alignment: .top, spacing: 24) {
                    Text("“")
                        .font(.system(size: round(32 * fontScale.scaleFactor), weight: .light, design: .serif))
                        .foregroundStyle(isHighlighted ? archival.rail : palette.accent.opacity(0.62))
                        .offset(y: -6)
                        .frame(width: 82, alignment: .trailing)
                        .accessibilityHidden(true)

                    quoteContent
                        .padding(.leading, 25)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(railColor)
                                .frame(width: isHighlighted ? 2.5 : 1.5)
                                .accessibilityHidden(true)
                        }
                }
                .padding(.vertical, 2)
            } else {
                quoteContent
                    .padding(.leading, 15.5)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(railColor)
                            .frame(width: isHighlighted ? 2.5 : 1.5)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 2)
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
            value: isHighlighted
        )
    }
}

/// Isolated silky collapsible index for chapter learning goals (`研读目标`).
/// Persists expanded state via `ReaderMonographExpansionState` so scrolling the opener cell
/// off-screen and back on never collapses expanded goals or mismatches cached layout height.
struct MonographObjectivesIndexView: View {
    let chapterId: Int
    let goals: [PreparedLearningGoal]
    let fontScale: ReaderFontScale
    let expansionState: ReaderMonographExpansionState?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var localIsExpanded: Bool = false

    init(
        chapterId: Int = 0,
        goals: [PreparedLearningGoal],
        fontScale: ReaderFontScale,
        expansionState: ReaderMonographExpansionState? = nil
    ) {
        self.chapterId = chapterId
        self.goals = goals
        self.fontScale = fontScale
        self.expansionState = expansionState
    }

    private var isExpanded: Bool {
        if let expansionState {
            return expansionState.isGoalsExpanded(for: chapterId)
        }
        return localIsExpanded
    }

    private var isExpandedBinding: Binding<Bool> {
        Binding(
            get: { isExpanded },
            set: { newValue in
                ReaderInteractiveTapGate.markHandled()
                if let expansionState {
                    expansionState.setGoalsExpanded(newValue, for: chapterId)
                } else {
                    localIsExpanded = newValue
                }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()

            EditorialFluidDisclosure(
                isExpanded: isExpandedBinding,
                showChevron: true,
                chevronTint: palette.accent,
                headerPadding: EdgeInsets(top: 12, leading: 4, bottom: 12, trailing: 4),
                contentSpacing: 0,
                showDividerWhenExpanded: false,
                accessibilityExpandLabel: "展开本章 \(goals.count) 项研读目标",
                accessibilityCollapseLabel: "收起本章研读目标"
            ) { _ in
                Text("研读目标")
                    .font(
                        EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
            } content: {
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(goals) { goal in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Text(goal.indexLabel)
                                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.accent)
                                .frame(minWidth: 22, alignment: .leading)
                                .accessibilityHidden(true)

                            Text(goal.text)
                                .font(EditorialFonts.scaled(15.5, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(7 * fontScale.scaleMultiplier)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
                .padding(.bottom, 18)
            }
            .accessibilityValue(isExpanded ? "已展开" : "已收起")

            HairlineDivider(structural: true)
        }
    }
}

/// Museum-grade inline monograph plate for paused-by-default Manim HD Concept Explainer Videos (Ch.06 / Ch.11 / Ch.14).
struct MonographConceptMediaBlockView: View {
    let media: PreparedConceptMedia
    let fontScale: ReaderFontScale
    let canShowDiptych: Bool

    var body: some View {
        if media.items.count >= 2 && canShowDiptych {
            HStack(alignment: .top, spacing: 16) {
                ForEach(media.items) { entry in
                    EditorialConceptMediaCard(
                        item: entry.item,
                        mediaURL: entry.mediaURL,
                        showDescription: false,
                        compact: true
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(media.items) { entry in
                    EditorialConceptMediaCard(
                        item: entry.item,
                        mediaURL: entry.mediaURL,
                        showDescription: media.items.count == 1,
                        compact: true
                    )
                }
            }
        }
    }
}

private struct MonographChapterCompletionBadge: View {
    let chapterId: Int
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(chapterId)
        if isCompleted {
            HStack(spacing: 4) {
                Text("·")
                    .font(EditorialFonts.scaledCode(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(palette.verified)
                    .symbolEffect(.bounce, value: isCompleted)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)

                Text("已精读")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.verified)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("本章已精读完成")
        }
    }
}

// MARK: - 2. Equatable Pre-Rendered Monograph Leaves (Zero Parsing Per Frame)

/// Isolated GPU-only landing highlight bar leaf: the ONLY observer of `highlightState.highlightedSectionId`
/// so pulsing a landed section NEVER invalidates `ReaderFlatBlockRow` or `Text(heading.heading)`!
private struct MonographSectionHighlightBarLeaf: View {
    let sectionId: String
    let accent: Color
    let highlightState: ReaderSectionHighlightState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = highlightState.highlightedSectionId == sectionId
        Capsule(style: .continuous)
            .fill(accent)
            .frame(width: 68, height: 2.5)
            .scaleEffect(x: isHighlighted ? 1.0 : 0.32, y: isHighlighted ? 1.0 : 0.6, anchor: .leading)
            .opacity(isHighlighted ? 1.0 : 0.0)
            .animation(
                EditorialMotion.resolve(.easeOut(duration: 0.32), reduceMotion: reduceMotion),
                value: isHighlighted
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct MonographSectionHeadingLeaf: View, Equatable {
    let heading: PreparedSectionHeading
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let highlightState: ReaderSectionHighlightState

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.heading == rhs.heading
            && lhs.fontScale == rhs.fontScale
            && lhs.palette == rhs.palette
            && lhs.highlightState === rhs.highlightState
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text(heading.indexLabel)
                    .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                    .tracking(0.6)
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)

                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(palette.accent.opacity(palette.isHighContrast ? 0.95 : 0.72))
                            .frame(width: 22, height: 1.5)

                        Rectangle()
                            .fill(palette.structuralRule)
                            .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                    }

                    MonographSectionHighlightBarLeaf(
                        sectionId: heading.sectionId,
                        accent: palette.accent,
                        highlightState: highlightState
                    )
                }
                .accessibilityHidden(true)
            }

            MonographProseSurfaceRepresentable(surface: heading.headingSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MonographLeadParagraphLeaf: View, Equatable {
    let surface: PreparedProseSurface

    var body: some View {
        MonographProseSurfaceRepresentable(surface: surface)
            .equatable()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MonographBodyParagraphLeaf: View, Equatable {
    let surface: PreparedProseSurface

    var body: some View {
        MonographProseSurfaceRepresentable(surface: surface)
            .equatable()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MonographKeyPointsHighlightPill: View {
    let activeHighlights: Int
    let fontScale: ReaderFontScale
    let archival: ArchivalHighlightStyle

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "highlighter")
                .font(.system(size: 10, weight: .semibold))
                .accessibilityHidden(true)
            Text("已高亮 \(activeHighlights) 条")
                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
        }
        .foregroundStyle(archival.icon)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(archival.wash, in: Capsule())
    }
}

/// Apple Books archival-highlightable Key Points card (warm amber-gold per-item highlight isolation).
struct MonographKeyPointsView: View {
    let points: PreparedKeyPoints
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    @Environment(AppStateStore.self) private var store

    init(points: PreparedKeyPoints, fontScale: ReaderFontScale, palette: EditorialPalette) {
        self.points = points
        self.fontScale = fontScale
        self.palette = palette
    }

    private var highlightedCount: Int {
        points.items.reduce(0) { $0 + (store.isHighlighted($1.id) ? 1 : 0) }
    }

    var body: some View {
        let archival = ArchivalHighlightStyle.resolve(for: palette)
        let activeHighlights = highlightedCount

        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(activeHighlights > 0 ? archival.rail : palette.structuralRule)
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 10)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "bookmark.fill")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                        .accessibilityHidden(true)

                    Text("核心要点")
                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    if activeHighlights > 0 {
                        MonographKeyPointsHighlightPill(
                            activeHighlights: activeHighlights,
                            fontScale: fontScale,
                            archival: archival
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(points.items) { item in
                        MonographKeyPointRow(
                            item: item,
                            fontScale: fontScale,
                            palette: palette,
                            archival: archival
                        )
                    }
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

struct MonographKeyPointRow: View {
    let item: PreparedKeyPointItem
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let archival: ArchivalHighlightStyle

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = store.isHighlighted(item.id)

        HStack(alignment: .top, spacing: 10) {
            if isHighlighted {
                Capsule(style: .continuous)
                    .fill(archival.rail)
                    .frame(width: 2.5)
                    .padding(.vertical, 2)
                    .accessibilityHidden(true)
            }

            HStack(alignment: .top, spacing: 11) {
                Text(item.indexLabel)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isHighlighted ? archival.icon : palette.accent)
                    .frame(width: 22, alignment: .leading)
                    .padding(.top, 3)
                    .accessibilityHidden(true)

                if !isHighlighted {
                    MonographProseSurfaceRepresentable(surface: item.surface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(item.text)
                        .font(EditorialFonts.scaled(16, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineSpacing(7 * fontScale.scaleMultiplier)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Button {
                ReaderInteractiveTapGate.markHandled()
                StudioHaptics.tap()
                EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                    store.toggleHighlight(item.id)
                }
            } label: {
                Image(systemName: isHighlighted ? "checkmark.circle.fill" : "highlighter")
                    .font(.system(size: 13, weight: isHighlighted ? .semibold : .regular))
                    .foregroundStyle(isHighlighted ? archival.icon : palette.mutedInk)
                    .frame(width: 30, height: 30)
                    .background {
                        if isHighlighted {
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(archival.wash)
                        }
                    }
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.78))
            .accessibilityLabel(isHighlighted ? "取消高亮要点 \(item.indexLabel)" : "高亮要点 \(item.indexLabel)")
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        }
        .padding(.horizontal, 8)
        .padding(.vertical, isHighlighted ? 8 : 4)
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(archival.wash)
            }
        }
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(archival.border, lineWidth: 0.6)
            }
        }
    }
}

struct MonographCodePlateLeaf: View, Equatable {
    let plate: PreparedCodePlate
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette
    var actionRouter: ReaderBlockActionRouter? = nil

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.plate == rhs.plate
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.palette == rhs.palette
            && lhs.actionRouter === rhs.actionRouter
    }

    var body: some View {
        let resolvedTypeQuery: String? = (actionRouter != nil) ? plate.typeQuery : nil
        let cornerRadius = StudioRadius.md

        VStack(alignment: .leading, spacing: 0) {
            if plate.title != nil || resolvedTypeQuery != nil {
                HStack(spacing: 8) {
                    if let title = plate.title {
                        Text(title)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if let query = resolvedTypeQuery, let actionRouter {
                        Button {
                            StudioHaptics.selection()
                            actionRouter.lookupTypeQuery(query)
                        } label: {
                            Text("λ 类型查询")
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(palette.accentTint, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(palette.accent.opacity(0.24), lineWidth: 0.5)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.76))
                        .accessibilityLabel("在 Hackage 中查询 \(query) 的类型签名")
                        .accessibilityHint("轻点跳转至 Hackage 速查对应签名")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(palette.codeHeader)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)
            }

            // Pre-rasterized native UIKit code surface (inset left rail + pinned gutter + lazy horizontal UIScrollView only on overflow)
            MonographCodeSurfaceRepresentable(surface: plate.codeSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)

            if plate.outputSurface != nil || plate.description != nil {
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 7) {
                    if let outputSurface = plate.outputSurface {
                        HStack(alignment: .top, spacing: 10) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.caption2.weight(.semibold))
                                    .accessibilityHidden(true)
                                Text("输出")
                                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                            }
                            .foregroundStyle(palette.jade)
                            .padding(.top, 2)

                            MonographCodeSurfaceRepresentable(surface: outputSurface)
                                .equatable()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    if let descSurface = plate.descriptionSurface {
                        MonographProseSurfaceRepresentable(surface: descSurface)
                            .equatable()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if let desc = plate.description {
                        Text(desc)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.codeMuted)
                            .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeHeader)
            }
        }
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

struct MonographContrastPaneLeaf: View {
    let label: String
    let icon: String
    let surface: PreparedCodeSurface
    let accent: Color
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                Capsule(style: .continuous)
                    .fill(accent)
                    .frame(height: 2.5)
                    .padding(.horizontal, 10)
                    .padding(.top, 3)
                    .accessibilityHidden(true)

                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)

                    Text(label)
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(accent)

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 9)
            }
            .background(palette.codeHeader)

            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)

            MonographCodeSurfaceRepresentable(surface: surface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

struct MonographContrastLeaf: View, Equatable {
    let contrast: PreparedContrast
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("范式对照")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )

                Text(contrast.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }

            if isWideDetail {
                HStack(alignment: .top, spacing: 14) {
                    MonographContrastPaneLeaf(
                        label: contrast.imperativeLabel,
                        icon: "arrow.triangle.2.circlepath",
                        surface: contrast.imperativeSurface,
                        accent: palette.vermilion,
                        fontScale: fontScale,
                        palette: palette
                    )
                    MonographContrastPaneLeaf(
                        label: "Haskell 纯函数式",
                        icon: "checkmark.seal.fill",
                        surface: contrast.haskellSurface,
                        accent: palette.jade,
                        fontScale: fontScale,
                        palette: palette
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    MonographContrastPaneLeaf(
                        label: contrast.imperativeLabel,
                        icon: "arrow.triangle.2.circlepath",
                        surface: contrast.imperativeSurface,
                        accent: palette.vermilion,
                        fontScale: fontScale,
                        palette: palette
                    )
                    MonographContrastPaneLeaf(
                        label: "Haskell 纯函数式",
                        icon: "checkmark.seal.fill",
                        surface: contrast.haskellSurface,
                        accent: palette.jade,
                        fontScale: fontScale,
                        palette: palette
                    )
                }
            }

            MonographProseSurfaceRepresentable(surface: contrast.insightSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 14)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.structuralRule)
                        .frame(width: 2)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 2)

            Rectangle()
                .fill(palette.hairline)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

struct MonographDerivationHeaderLeaf: View, Equatable {
    let header: PreparedDerivationHeader
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("等式推导")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )

                Text(header.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }
        }
        .padding(.top, 4)
    }
}

struct MonographDerivationStepLeaf: View, Equatable {
    let step: PreparedDerivationStepRow
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                // Sculptural proof timeline rail
                VStack(spacing: 4) {
                    Text(step.indexLabel)
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(step.isLast ? palette.jade : palette.secondaryInk)
                        .frame(width: 26, alignment: .center)
                        .padding(.top, 10)

                    if !step.isLast {
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 1)
                            .frame(maxHeight: .infinity)
                            .padding(.bottom, 4)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .top, spacing: 0) {
                        Capsule(style: .continuous)
                            .fill(step.isLast ? palette.jade : palette.structuralRule)
                            .frame(width: 2.5)
                            .padding(.leading, 6)
                            .padding(.vertical, 7)
                            .accessibilityHidden(true)

                        MonographCodeSurfaceRepresentable(surface: step.expressionSurface)
                            .equatable()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(palette.codeWell)
                    .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )

                    MonographProseSurfaceRepresentable(surface: step.noteSurface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 2)
                }
                .padding(.bottom, step.isLast ? 0 : 16)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("第 \(step.indexLabel) 步：\(step.rawExpression)，说明：\(step.rawNote)")

            if step.isLast {
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                    .padding(.top, 18)
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct MonographPitfallCodeStripLeaf: View {
    let label: String
    let surface: PreparedCodeSurface
    let isWrong: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        let tone = isWrong ? palette.vermilion : palette.jade
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                    .font(.caption)
                    .accessibilityHidden(true)
                Text(label)
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
            }
            .foregroundStyle(tone)

            MonographCodeSurfaceRepresentable(surface: surface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

struct MonographPitfallLeaf: View, Equatable {
    let pitfall: PreparedPitfall
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(palette.vermilion)
                .frame(width: 3)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .accessibilityHidden(true)
                        Text("易错点")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.vermilion)

                    Text(pitfall.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)
                }

                MonographProseSurfaceRepresentable(surface: pitfall.bodySurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)

                if pitfall.wrongSurface != nil || pitfall.rightSurface != nil {
                    if isWideDetail, let wrong = pitfall.wrongSurface, let right = pitfall.rightSurface {
                        HStack(alignment: .top, spacing: 12) {
                            MonographPitfallCodeStripLeaf(label: "常见误写", surface: wrong, isWrong: true, fontScale: fontScale, palette: palette)
                            MonographPitfallCodeStripLeaf(label: "地道写法", surface: right, isWrong: false, fontScale: fontScale, palette: palette)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            if let wrong = pitfall.wrongSurface {
                                MonographPitfallCodeStripLeaf(label: "常见误写", surface: wrong, isWrong: true, fontScale: fontScale, palette: palette)
                            }
                            if let right = pitfall.rightSurface {
                                MonographPitfallCodeStripLeaf(label: "地道写法", surface: right, isWrong: false, fontScale: fontScale, palette: palette)
                            }
                        }
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            // Adaptive opaque paper-vermilion wash eliminates offscreen alpha compositing & dark-mode body diff on A10X
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.pitfallBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.vermilion.opacity(palette.isHighContrast ? 0.50 : 0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

struct MonographReductionBridgeView: View {
    let handoff: PreparedReductionHandoff
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    @Environment(AppStateStore.self) private var store

    init(handoff: PreparedReductionHandoff, fontScale: ReaderFontScale, isWideDetail: Bool, palette: EditorialPalette) {
        self.handoff = handoff
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.palette = palette
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(palette.accent)
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.caption2.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("归约推演")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.accent)

                    Spacer(minLength: 8)

                    if handoff.totalSteps > 0 {
                        Text("\(handoff.totalSteps) 步展开")
                            .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(handoff.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)

                    if let tagline = handoff.tagline {
                        Text(tagline)
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineSpacing(5 * fontScale.scaleMultiplier)
                    }
                }

                if let exprSurface = handoff.expressionSurface {
                    MonographCodeSurfaceRepresentable(surface: exprSurface)
                        .equatable()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(palette.codeWell)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                }

                HStack {
                    Spacer()
                    ReaderLightweightCrossLinkPill(
                        destination: .reduction,
                        title: "步进推演",
                        prominence: .primary,
                        palette: palette,
                        fontScale: fontScale
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        store.jumpToReduction(handoff.scenarioId)
                    }
                    .accessibilityLabel("在归约步进实验台推演 \(handoff.rawTitle)")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

struct MonographPlaygroundBridgeView: View {
    let bridge: PreparedPlaygroundBridge
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    @Environment(AppStateStore.self) private var store
    @Environment(\.legibilityWeight) private var legibilityWeight

    init(bridge: PreparedPlaygroundBridge, fontScale: ReaderFontScale, isWideDetail: Bool, palette: EditorialPalette) {
        self.bridge = bridge
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.palette = palette
    }

    var body: some View {
        Button {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.tap()
            store.jumpToPlayground(bridge.kind)
        } label: {
            HStack(alignment: .top, spacing: 0) {
                Capsule(style: .continuous)
                    .fill(palette.accent)
                    .frame(width: 2.5)
                    .padding(.leading, 6)
                    .padding(.vertical, 12)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: bridge.iconName)
                                .font(.caption2.weight(.semibold))
                                .accessibilityHidden(true)
                            Text(bridge.badgeText)
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                        }
                        .foregroundStyle(palette.accent)

                        Spacer(minLength: 8)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(bridge.title)
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(palette.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(bridge.description)
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineSpacing(4.5 * fontScale.scaleMultiplier)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if isWideDetail && fontScale != .large {
                        HStack(alignment: .center, spacing: 12) {
                            expressionPreviewPlate(allowWrap: false)
                            ctaCapsuleLabel
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            expressionPreviewPlate(allowWrap: true)
                            HStack {
                                Spacer(minLength: 0)
                                ctaCapsuleLabel
                            }
                        }
                    }
                }
                .padding(.leading, 14)
                .padding(.trailing, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        }
        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.88))
        .accessibilityLabel("\(bridge.title)。\(bridge.description)。\(bridge.ctaLabel)")
    }

    @ViewBuilder
    private func expressionPreviewPlate(allowWrap: Bool) -> some View {
        Group {
            if allowWrap {
                Text(bridge.highlightedSample)
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(bridge.highlightedSample)
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    private var ctaCapsuleLabel: some View {
        HStack(spacing: 6) {
            Text(bridge.ctaLabel)
                .font(
                    EditorialFonts.scaled(
                        13,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .lineLimit(1)
            Image(systemName: "arrow.up.right")
                .font(.system(size: 10.5, weight: .semibold))
                .opacity(0.90)
                .accessibilityHidden(true)
        }
        .foregroundStyle(palette.accentForeground)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .frame(minHeight: 40)
        .background(Capsule().fill(palette.accent))
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - 3. Sculptural Chinese Division Headers & Appendix Leaves

struct MonographDivisionHeaderLeaf: View, Equatable {
    let indexLabel: String
    let title: String
    let subtitle: String?
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(indexLabel)
                    .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4 * fontScale.scaleMultiplier)
            }
        }
    }
}

struct MonographMinorSubheadingLeaf: View, Equatable {
    let title: String
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}


struct MonographCrossLinksView: View {
    let links: PreparedCrossLinks
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let expansionState: ReaderMonographExpansionState?

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var localAdvancedExpanded: Bool = false
    @State private var localExtensionsExpanded: Bool = false

    init(
        links: PreparedCrossLinks,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        isWideDetail: Bool = true,
        expansionState: ReaderMonographExpansionState? = nil
    ) {
        self.links = links
        self.palette = palette
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.expansionState = expansionState
    }

    private var isAdvancedExpanded: Bool {
        expansionState?.isAdvancedPreviewExpanded(for: links.chapterId) ?? localAdvancedExpanded
    }

    private var isExtensionsExpanded: Bool {
        expansionState?.isIntroExtensionsExpanded(for: links.chapterId) ?? localExtensionsExpanded
    }

    private func toggleAdvancedPreview() {
        ReaderInteractiveTapGate.markHandled()
        StudioHaptics.selection()
        let next = !isAdvancedExpanded
        if let expansionState {
            expansionState.setAdvancedPreviewExpanded(next, for: links.chapterId)
        } else {
            localAdvancedExpanded = next
        }
    }

    private func toggleIntroExtensions() {
        ReaderInteractiveTapGate.markHandled()
        StudioHaptics.selection()
        let next = !isExtensionsExpanded
        if let expansionState {
            expansionState.setIntroExtensionsExpanded(next, for: links.chapterId)
        } else {
            localExtensionsExpanded = next
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !links.reductions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("归约步进")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.reductions) { item in
                            ReaderLightweightCrossLinkPill(
                                destination: .reduction,
                                title: item.label,
                                prominence: .subtle,
                                tint: palette.accent,
                                palette: palette,
                                fontScale: fontScale
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToReduction(item.target)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.playgrounds.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("交互工坊")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.playgrounds) { item in
                            ReaderLightweightCrossLinkPill(
                                destination: .playground,
                                title: item.label,
                                prominence: .subtle,
                                tint: palette.accent,
                                palette: palette,
                                fontScale: fontScale
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToPlayground(item.kind)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.typeclasses.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("类型类图谱")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.typeclasses) { item in
                            ReaderLightweightCrossLinkPill(
                                destination: .typeclass,
                                title: item.label,
                                prominence: .subtle,
                                tint: palette.accent,
                                palette: palette,
                                fontScale: fontScale
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToTypeclass(item.target)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.typedHoles.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("本章 Typed Holes 推导")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.typedHoles) { item in
                            ReaderLightweightCrossLinkPill(
                                destination: .typeclass,
                                title: item.label,
                                prominence: .subtle,
                                tint: palette.accent,
                                palette: palette,
                                fontScale: fontScale
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToTypedHole(item.target)
                            }
                            .accessibilityLabel("挑战 Typed Hole：\(item.label)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.hackageRefs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hackage 签名")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(links.hackageRefs) { item in
                                ReaderLightweightCrossLinkPill(
                                    destination: .hackage,
                                    title: item.label,
                                    prominence: .subtle,
                                    palette: palette,
                                    fontScale: fontScale
                                ) {
                                    ReaderInteractiveTapGate.markHandled()
                                    store.jumpToHackageCurated(id: item.target)
                                }
                                .accessibilityLabel("在 Hackage 中查看 \(item.label) 签名")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }

            if !links.advancedReductions.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 0.5)
                        .accessibilityHidden(true)

                    Button(action: toggleAdvancedPreview) {
                        HStack(spacing: 8) {
                            Text("高阶前瞻 · 学到后续章节再回看")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                            Text("\(links.advancedReductions.count) 项")
                                .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.mutedInk)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                                .rotationEffect(.degrees(isAdvancedExpanded ? 180 : 0))
                                .animation(
                                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                    value: isAdvancedExpanded
                                )
                        }
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.72))
                    .accessibilityLabel(isAdvancedExpanded ? "收起高阶前瞻" : "展开高阶前瞻")

                    if isAdvancedExpanded {
                        EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                            ForEach(links.advancedReductions) { item in
                                ReaderLightweightCrossLinkPill(
                                    destination: .reduction,
                                    title: item.label,
                                    prominence: .subtle,
                                    tint: palette.secondaryInk,
                                    palette: palette,
                                    fontScale: fontScale
                                ) {
                                    ReaderInteractiveTapGate.markHandled()
                                    store.jumpToReduction(item.target)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 10)
                    }
                }
            }

            if !links.collapsedGhcExtensions.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 0.5)
                        .accessibilityHidden(true)

                    Button(action: toggleIntroExtensions) {
                        HStack(spacing: 8) {
                            Text("进阶 GHC 语言扩展（入门可先跳过）")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                            Text("\(links.collapsedGhcExtensions.count) 项")
                                .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.mutedInk)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                                .rotationEffect(.degrees(isExtensionsExpanded ? 180 : 0))
                                .animation(
                                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                    value: isExtensionsExpanded
                                )
                        }
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.72))
                    .accessibilityLabel(isExtensionsExpanded ? "收起进阶 GHC 语言扩展" : "展开进阶 GHC 语言扩展")

                    if isExtensionsExpanded {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(links.collapsedGhcExtensions, id: \.name) { ext in
                                MonographGhcExtensionLeaf(
                                    ext: ext,
                                    fontScale: fontScale,
                                    isWideDetail: isWideDetail,
                                    palette: palette
                                )
                                .equatable()
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 6)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

struct MonographGhcExtensionLeaf: View, Equatable {
    let ext: PreparedGhcExtension
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(ext.name)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                Text("\(ext.status) · GHC \(ext.since)")
                    .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                    .foregroundStyle(ext.isDefault ? palette.jade : palette.mutedInk)
            }

            Text(ext.pragma)
                .font(EditorialFonts.scaledCodeCaption(fontScale))
                .foregroundStyle(palette.codeInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )

            Text(ext.summary)
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            MonographCodePlateLeaf(plate: ext.example, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
        }
        .padding(.bottom, 16)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}


struct MonographDeepInsightLeaf: View, Equatable {
    let insight: PreparedDeepInsight
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                EditorialBadge(insight.tag, tone: .neutral)
                Text(insight.source)
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                Spacer(minLength: 4)
            }

            Text(insight.title)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)

            MonographProseSurfaceRepresentable(surface: insight.bodySurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)

            if let code = insight.code {
                MonographCodePlateLeaf(plate: code, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
                    .padding(.top, 2)
            }
        }
        .padding(.bottom, 18)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}


struct MonographPitfallSummaryLeaf: View, Equatable {
    let item: PreparedPitfallSummaryItem
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(item.indexLabel)
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.vermilion)
                .frame(width: 24, alignment: .leading)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                MonographProseSurfaceRepresentable(surface: item.detailSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Zero-Overhead Scrolling Reader Interactive Leaves (Zero @Environment, Zero .hoverEffect, Zero Per-Row .animation)

/// Opacity-only press feedback with ZERO AttributeGraph `.animation(...)` nodes and ZERO `.scaleEffect`
/// gesture contention inside scrolled 120Hz `LazyVStack` rows and sidebar lists.
struct ReaderQuietPressButtonStyle: ButtonStyle {
    var pressedOpacity: Double = 0.78

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
    }
}

/// Zero-`@Environment`, zero-`.hoverEffect`, zero-per-row-`.animation` disclosure chip for scrolled Reader quiz/exercise rows.
struct ReaderLightweightDisclosureChip: View {
    let title: String
    var expandedTitle: String? = nil
    var systemImage: String? = nil
    @Binding var isExpanded: Bool
    var tint: Color? = nil
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    var reduceMotion: Bool = false
    var onToggle: ((Bool) -> Void)? = nil

    var body: some View {
        let activeTint = tint ?? palette.accent
        let fg = isExpanded ? activeTint : (tint ?? palette.secondaryInk)
        let fillColor = isExpanded
            ? activeTint.opacity(palette.isDark ? 0.16 : 0.10)
            : palette.folio
        let borderColor = isExpanded
            ? activeTint.opacity(palette.isHighContrast ? 0.68 : 0.30)
            : (palette.isHighContrast ? palette.structuralRule : palette.hairline)
        let displayTitle = (isExpanded ? expandedTitle : nil) ?? title

        Button {
            StudioHaptics.selection()
            if reduceMotion {
                isExpanded.toggle()
            } else {
                withAnimation(EditorialMotion.disclosure) {
                    isExpanded.toggle()
                }
            }
            onToggle?(isExpanded)
        } label: {
            HStack(spacing: 6) {
                if let systemImage, !systemImage.isEmpty {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityHidden(true)
                }

                Text(displayTitle)
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(fg)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 36)
            .background(Capsule(style: .continuous).fill(fillColor))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.72))
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
    }
}

/// Zero-`@Environment`, zero-`.hoverEffect`, zero-`.symbolEffect` reset button for scrolled Reader quiz/exercise rows.
struct ReaderLightweightResetButton: View {
    let title: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let action: () -> Void

    var body: some View {
        Button {
            StudioHaptics.tap()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 12.5, weight: .semibold))
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.secondaryInk)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 36)
            .background(Capsule(style: .continuous).fill(palette.canvas))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        palette.isHighContrast ? palette.structuralRule : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.6
                    )
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.72))
        .accessibilityLabel(title)
    }
}

/// Zero-`@Environment`, zero-`.hoverEffect` cross-module link pill for scrolled Reader rows.
struct ReaderLightweightCrossLinkPill: View {
    let destination: StudioCrossLinkDestination
    let title: String
    var prominence: StudioCrossLinkProminence = .subtle
    var tint: Color? = nil
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let action: () -> Void

    var body: some View {
        let isPrimary = (prominence == .primary)
        let fg: Color = isPrimary ? palette.accentForeground : (tint ?? palette.secondaryInk)
        let bg: Color = isPrimary ? (tint ?? palette.accent) : (tint?.opacity(0.11) ?? palette.folio)
        let border: Color = isPrimary
            ? Color.clear
            : (palette.isHighContrast ? (tint ?? palette.structuralRule) : palette.hairline)

        Button {
            StudioHaptics.tap()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: destination.systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaled(12.5, weight: isPrimary ? .semibold : .medium, scale: fontScale))
                    .lineLimit(1)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .opacity(isPrimary ? 0.90 : 0.68)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, isPrimary ? 14 : 12)
            .padding(.vertical, 7)
            .frame(minHeight: 36)
            .background(Capsule(style: .continuous).fill(bg))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(border, lineWidth: isPrimary ? 0 : (palette.isHighContrast ? 1.0 : 0.5))
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.76))
    }
}

