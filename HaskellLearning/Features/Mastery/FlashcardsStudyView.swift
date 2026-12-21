import SwiftUI

// MARK: - Shared Deck Filtering Helper

private struct FlashcardChapterGroup: Identifiable, Hashable {
    let chapterId: Int
    let title: String
    let cards: [FlashcardItem]

    var id: Int { chapterId }
}

private enum FlashcardDeckQuery {
    static func filter(
        cards: [FlashcardItem],
        chapterId: Int?,
        filterMode: FlashcardFilterMode,
        mastery: [String: Int],
        searchQuery: String = ""
    ) -> [FlashcardItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return cards.filter { card in
            if let chapterId, card.chapterId != chapterId {
                return false
            }

            let level = mastery[card.id] ?? 0
            switch filterMode {
            case .all:
                break
            case .unmastered:
                if level >= 3 { return false }
            case .mastered:
                if level != 3 { return false }
            }

            guard !query.isEmpty else { return true }
            if card.frontTitle.lowercased().contains(query) { return true }
            if card.frontPrompt.lowercased().contains(query) { return true }
            if card.backAnswer.lowercased().contains(query) { return true }
            if card.category.lowercased().contains(query) { return true }
            if card.stageLabel.lowercased().contains(query) { return true }
            return false
        }
    }

    static func masteryLabel(for level: Int) -> String {
        switch level {
        case 1: return "生疏"
        case 2: return "熟悉"
        case 3: return "已掌握"
        default: return "未复习"
        }
    }

    static func masteryColor(for level: Int, palette: EditorialPalette) -> Color {
        switch level {
        case 1: return palette.vermilion
        case 2: return palette.accent
        case 3: return palette.jade
        default: return palette.mutedInk.opacity(0.45)
        }
    }

    static func masteryColor(for level: Int, cardPalette: FlashcardResolvedPalette) -> Color {
        switch level {
        case 1: return cardPalette.caution
        case 2: return cardPalette.accent
        case 3: return cardPalette.positive
        default: return cardPalette.mutedInk.opacity(0.55)
        }
    }
}

// MARK: - Luxury Weighted 3D Book-Flip + Synchronized Metal Specular Sweep Modifier (iPadOS 17.0+)

private struct FlashcardFlipModifier: ViewModifier, Animatable {
    var angleDegrees: Double
    var dragTiltSigned: Double = 0.0
    let isBack: Bool
    let cornerRadius: CGFloat
    let sheenEnabled: Bool
    let sheenIntensity: Double
    let isDarkSurface: Bool
    let shadowColor: Color
    let shadowMultiplier: CGFloat

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(angleDegrees, dragTiltSigned) }
        set {
            angleDegrees = newValue.first
            dragTiltSigned = newValue.second
        }
    }

    func body(content: Content) -> some View {
        let clamped = min(max(angleDegrees, 0.0), 180.0)
        let displayedAngle = isBack ? (clamped - 180.0) : clamped
        let isVisible = isBack ? (clamped >= 90.0) : (clamped < 90.0)

        let progress = clamped / 180.0
        let rad = progress * .pi
        let sinMid = sin(rad)

        // Realistic physical midpoint depth tuck + gentle elevation off the stacked deck
        let depthScale = 1.0 - 0.045 * sinMid
        let liftOffsetY = -10.0 * sinMid * Double(shadowMultiplier)

        // Pure motion-driven Metal specular sweep: 0.0 at rest so resting dark & light
        // cardstocks stay razor-sharp and full-contrast; ramps smoothly to full luminous
        // refraction during 3D book-flip (sinMid) or live finger-tracked tilt (dragTiltSigned).
        let clampedTilt = min(max(dragTiltSigned, -1.0), 1.0)
        let tiltEnergy = abs(clampedTilt) * 0.72
        let motionEnergy = max(sinMid, tiltEnergy)
        let dynamicSheenIntensity = motionEnergy > 0.004
            ? ((sheenIntensity * 0.85 + 0.32) * pow(motionEnergy, 0.85))
            : 0.0
        let baseSweepAngle = isBack
            ? (2.78 - progress * .pi * 0.94)
            : (0.36 + progress * .pi * 0.94)
        let sheenAngle = baseSweepAngle + clampedTilt * 0.85

        let shadowRadius = (14.0 + 10.0 * sinMid) * Double(shadowMultiplier)
        let shadowY = (6.0 + 8.0 * sinMid) * Double(shadowMultiplier)

        return content
            .overlay {
                if sheenEnabled && dynamicSheenIntensity > 0.004 {
                    SpectralSheenOverlay(
                        angle: sheenAngle,
                        intensity: dynamicSheenIntensity,
                        isDarkOverride: isDarkSurface
                    )
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
            }
            .compositingGroup()
            .opacity(isVisible ? 1.0 : 0.0)
            .allowsHitTesting(isVisible)
            .rotation3DEffect(
                .degrees(displayedAngle),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.42
            )
            .scaleEffect(depthScale)
            .offset(y: liftOffsetY)
            .shadow(
                color: isVisible ? shadowColor.opacity(1.0 + 0.30 * sinMid) : .clear,
                radius: shadowRadius,
                x: 0,
                y: shadowY
            )
    }
}

// MARK: - Subtle Editorial Card Surface Motifs (Pure Lightweight Vector / Canvas — Zero Rings)

private struct FlashcardMotifOverlay: View {
    let motif: FlashcardSurfaceMotif
    let cardPalette: FlashcardResolvedPalette
    var isCompactPreview: Bool = false

    var body: some View {
        switch motif {
        case .none:
            EmptyView()

        case .lambdaWatermark:
            ZStack(alignment: .bottomTrailing) {
                Color.clear
                Text("λ")
                    .font(.system(
                        size: isCompactPreview ? 88 : 192,
                        weight: .light,
                        design: .serif
                    ))
                    .foregroundStyle(cardPalette.motifColor)
                    .offset(
                        x: isCompactPreview ? 8 : 14,
                        y: isCompactPreview ? 22 : 44
                    )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)

        case .architecturalGrid:
            Canvas { context, size in
                let step: CGFloat = isCompactPreview ? 14 : 28
                let inset: CGFloat = isCompactPreview ? 6 : 12
                let minX = inset
                let maxX = max(inset, size.width - inset)
                let minY = inset
                let maxY = max(inset, size.height - inset)

                var path = Path()
                var x = minX + step
                while x < maxX {
                    path.move(to: CGPoint(x: x, y: minY))
                    path.addLine(to: CGPoint(x: x, y: maxY))
                    x += step
                }
                var y = minY + step
                while y < maxY {
                    path.move(to: CGPoint(x: minX, y: y))
                    path.addLine(to: CGPoint(x: maxX, y: y))
                    y += step
                }

                context.stroke(
                    path,
                    with: .color(cardPalette.motifColor),
                    lineWidth: isCompactPreview ? 0.5 : 0.65
                )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)

        case .cornerTicks:
            Canvas { context, size in
                let margin: CGFloat = isCompactPreview ? 8 : 14
                let arm: CGFloat = isCompactPreview ? 7 : 12
                let tickColor = cardPalette.accent.opacity(cardPalette.isDarkSurface ? 0.24 : 0.18)

                guard size.width > (margin + arm) * 2, size.height > (margin + arm) * 2 else { return }

                var path = Path()
                // Top-left L bracket
                path.move(to: CGPoint(x: margin, y: margin + arm))
                path.addLine(to: CGPoint(x: margin, y: margin))
                path.addLine(to: CGPoint(x: margin + arm, y: margin))
                // Top-right L bracket
                path.move(to: CGPoint(x: size.width - margin - arm, y: margin))
                path.addLine(to: CGPoint(x: size.width - margin, y: margin))
                path.addLine(to: CGPoint(x: size.width - margin, y: margin + arm))
                // Bottom-left L bracket
                path.move(to: CGPoint(x: margin, y: size.height - margin - arm))
                path.addLine(to: CGPoint(x: margin, y: size.height - margin))
                path.addLine(to: CGPoint(x: margin + arm, y: size.height - margin))
                // Bottom-right L bracket
                path.move(to: CGPoint(x: size.width - margin - arm, y: size.height - margin))
                path.addLine(to: CGPoint(x: size.width - margin, y: size.height - margin))
                path.addLine(to: CGPoint(x: size.width - margin, y: size.height - margin - arm))

                context.stroke(
                    path,
                    with: .color(tickColor),
                    style: StrokeStyle(
                        lineWidth: isCompactPreview ? 0.9 : 1.15,
                        lineCap: .square,
                        lineJoin: .miter
                    )
                )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Physical Card Surface Shell (Tactile Gradient + Motif + Luminous Top Rim)

private struct FlashcardSurfaceBackdrop: View {
    let style: FlashcardCardStyle
    let cardPalette: FlashcardResolvedPalette
    let isBackFace: Bool
    var isCompactPreview: Bool = false

    private var cornerRadius: CGFloat {
        isCompactPreview ? max(8, style.cornerStyle.cornerRadius * 0.72) : style.cornerStyle.cornerRadius
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            LinearGradient(
                colors: [
                    cardPalette.surfaceGradientTop,
                    cardPalette.surfaceGradientBottom
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            FlashcardMotifOverlay(
                motif: style.motif,
                cardPalette: cardPalette,
                isCompactPreview: isCompactPreview
            )

            // Subtle physical cardstock top-edge specular rim
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            cardPalette.topHighlightRim,
                            cardPalette.topHighlightRim.opacity(0.0)
                        ],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 1.0
                )
                .padding(0.5)
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                isBackFace ? cardPalette.backBorder : cardPalette.border,
                lineWidth: cardPalette.isHighContrast ? 1.4 : (isBackFace ? 1.05 : 0.85)
            )
        )
    }
}

// MARK: - Flashcards Sidebar View (Unified Native iPadOS Sidebar)

public struct FlashcardsSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette

    @State private var searchText: String = ""
    @State private var chapterDeckOptions: [StudioSidebarFilterOption] = []
    @State private var groupedCards: [FlashcardChapterGroup] = []

    public init() {}

    private var allCards: [FlashcardItem] {
        repository.flashcards
    }

    private var masteredTotalCount: Int {
        min(store.masteredFlashcardCount, allCards.count)
    }

    private var masteryFraction: Double {
        guard !allCards.isEmpty else { return 0 }
        return min(1.0, max(0.0, Double(masteredTotalCount) / Double(allCards.count)))
    }

    private var filterModeBinding: Binding<FlashcardFilterMode> {
        Binding(
            get: { store.flashcardFilterMode },
            set: { newValue in
                guard store.flashcardFilterMode != newValue else { return }
                StudioHaptics.selection()
                store.flashcardFilterMode = newValue
            }
        )
    }

    private var chapterFilterBinding: Binding<String> {
        Binding(
            get: {
                if let ch = store.selectedFlashcardDeckChapterId {
                    return String(ch)
                }
                return "ALL"
            },
            set: { newValue in
                if newValue == "ALL" {
                    store.selectedFlashcardDeckChapterId = nil
                } else {
                    store.selectedFlashcardDeckChapterId = Int(newValue)
                }
            }
        )
    }

    private var activeCardId: String? {
        store.selectedFlashcardId ?? groupedCards.first?.cards.first?.id
    }

    private var filterTaskKey: String {
        "\(searchText)|\(store.selectedFlashcardDeckChapterId ?? -1)|\(store.flashcardFilterMode.rawValue)|\(allCards.count)|\(store.masteredFlashcardCount)"
    }

    public var body: some View {
        List {
            Section {
                StudioSidebarHeader(
                    subtitle: "已掌握 \(masteredTotalCount) / \(allCards.count) 张核心概念",
                    progress: masteryFraction,
                    controls: {
                        VStack(alignment: .leading, spacing: 8) {
                            Picker("掌握状态", selection: filterModeBinding) {
                                ForEach(FlashcardFilterMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)

                            if chapterDeckOptions.count > 1 {
                                StudioSidebarFilterStrip(
                                    options: chapterDeckOptions,
                                    selection: chapterFilterBinding
                                )
                            }
                        }
                    }
                )
                .listRowInsets(EdgeInsets(top: 4, leading: 10, bottom: 6, trailing: 10))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if groupedCards.isEmpty {
                Section {
                    StudioSidebarEmptyState(
                        systemImage: "rectangle.on.rectangle.angled",
                        title: "暂无匹配卡片",
                        message: "尝试切换掌握状态、章节卡组或清空搜索词。",
                        resetLabel: "显示全部卡片"
                    ) {
                        searchText = ""
                        store.selectedFlashcardDeckChapterId = nil
                        store.flashcardFilterMode = .all
                    }
                }
            } else {
                ForEach(groupedCards) { group in
                    let groupMastered = group.cards.reduce(0) { acc, card in
                        acc + ((store.flashcardMastery[card.id] ?? 0) == 3 ? 1 : 0)
                    }

                    Section {
                        ForEach(group.cards) { card in
                            let isSelected = activeCardId == card.id
                            let level = store.flashcardMastery[card.id] ?? 0

                            StudioSidebarRow(
                                title: card.frontTitle,
                                subtitle: "\(card.category) · \(FlashcardDeckQuery.masteryLabel(for: level))",
                                isSelected: isSelected,
                                action: {
                                    StudioHaptics.selection()
                                    store.selectedFlashcardId = card.id
                                },
                                trailing: {
                                    Circle()
                                        .fill(FlashcardDeckQuery.masteryColor(for: level, palette: palette))
                                        .frame(width: 7, height: 7)
                                        .accessibilityHidden(true)
                                }
                            )
                        }
                    } header: {
                        StudioSidebarSectionHeader(
                            group.title,
                            countText: "\(groupMastered)/\(group.cards.count)"
                        )
                    }
                }
            }
        }
        .studioSidebarStyle(title: "概念卡片")
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "搜索概念、签名或直觉"
        )
        .onAppear {
            rebuildChapterDeckOptions()
            rebuildGroupedCards(autoSelectIfMissing: store.selectedFlashcardId == nil)
        }
        .onChange(of: allCards.count) { _, _ in
            rebuildChapterDeckOptions()
        }
        .task(id: filterTaskKey) {
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildGroupedCards(autoSelectIfMissing: true)
        }
    }

    private func rebuildChapterDeckOptions() {
        var chapterCounts: [Int: Int] = [:]
        var orderedChapterIds: [Int] = []
        for card in allCards {
            if chapterCounts[card.chapterId] == nil {
                orderedChapterIds.append(card.chapterId)
            }
            chapterCounts[card.chapterId, default: 0] += 1
        }
        orderedChapterIds.sort()

        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部卡组", count: allCards.count)
        ]
        for chId in orderedChapterIds {
            options.append(
                StudioSidebarFilterOption(
                    id: String(chId),
                    title: "第\(String(format: "%02d", chId))章",
                    count: chapterCounts[chId]
                )
            )
        }
        chapterDeckOptions = options
    }

    private func rebuildGroupedCards(autoSelectIfMissing: Bool) {
        let matched = FlashcardDeckQuery.filter(
            cards: allCards,
            chapterId: store.selectedFlashcardDeckChapterId,
            filterMode: store.flashcardFilterMode,
            mastery: store.flashcardMastery,
            searchQuery: searchText
        )

        var chapterOrder: [Int] = []
        var buckets: [Int: [FlashcardItem]] = [:]
        for card in matched {
            if buckets[card.chapterId] == nil {
                chapterOrder.append(card.chapterId)
                buckets[card.chapterId] = []
            }
            buckets[card.chapterId, default: []].append(card)
        }
        chapterOrder.sort()

        groupedCards = chapterOrder.map { chId in
            let chTitle = repository.chapter(id: chId)?.title ?? "第 \(String(format: "%02d", chId)) 章"
            return FlashcardChapterGroup(
                chapterId: chId,
                title: "第 \(String(format: "%02d", chId)) 章 · \(chTitle)",
                cards: buckets[chId] ?? []
            )
        }

        if autoSelectIfMissing {
            if let current = store.selectedFlashcardId, matched.contains(where: { $0.id == current }) {
                return
            }
            #if DEBUG
            if let debugIdx = store.debugFlashcardIndex, matched.indices.contains(debugIdx) {
                store.selectedFlashcardId = matched[debugIdx].id
                return
            }
            #endif
            if let first = matched.first {
                store.selectedFlashcardId = first.id
            }
        }
    }
}

// MARK: - Flashcards Detail View (3D Physical Deck + Bespoke Card Style Studio + 0px Occlusion)

public struct FlashcardsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    private struct StageGeometry: Equatable {
        let isWideCanvas: Bool
        let stageHeight: CGFloat
    }

    @State private var activeDeck: [FlashcardItem] = []
    @State private var isFlipped: Bool = false
    @State private var reviewedIdsInSession: Set<String> = []
    @State private var sessionMasteredStreak: Int = 0
    @State private var isSessionCompleted: Bool = false
    @State private var stageGeometry = StageGeometry(isWideCanvas: true, stageHeight: 0)
    @State private var zone2AvailableHeight: CGFloat = 0

    // Physical drag-to-swipe & 3D deck choreography state
    @State private var cardDragOffsetX: CGFloat = 0
    @State private var isHorizontalSwiping: Bool = false
    @State private var didCrossSwipeThreshold: Bool = false
    @State private var isTransitioningCard: Bool = false
    @State private var outgoingCardOpacity: Double = 1.0
    @State private var ratingPulseTone: Color? = nil
    @State private var ratingPulseScale: CGFloat = 1.0
    @State private var cardTransitionTask: Task<Void, Never>? = nil

    // Bespoke Card Style Studio Sheet state
    @State private var isCardDesignerPresented: Bool = false
    @State private var designerDetent: PresentationDetent = .large

    #if DEBUG
    @State private var didApplyDebugLaunchState: Bool = false
    @State private var pendingDebugFlipCardId: String? = nil
    #endif

    private static let stageMaxWidth: CGFloat = 688
    private static let swipeCommitThreshold: CGFloat = 96

    public init() {}

    private var cardStyle: FlashcardCardStyle {
        store.flashcardStyle
    }

    private var cardPalette: FlashcardResolvedPalette {
        cardStyle.resolvedPalette(for: palette)
    }

    private var cardCornerRadius: CGFloat {
        cardStyle.cornerStyle.cornerRadius
    }

    private var isWideCanvas: Bool {
        stageGeometry.isWideCanvas
    }

    private var allCards: [FlashcardItem] {
        repository.flashcards
    }

    private var masteredTotalCount: Int {
        min(store.masteredFlashcardCount, allCards.count)
    }

    private var dueTotalCount: Int {
        max(0, allCards.count - masteredTotalCount)
    }

    private var masteryFraction: Double {
        guard !allCards.isEmpty else { return 0 }
        return min(1.0, max(0.0, Double(masteredTotalCount) / Double(allCards.count)))
    }

    private var currentIndex: Int {
        guard !activeDeck.isEmpty else { return 0 }
        if let selectedId = store.selectedFlashcardId,
           let idx = activeDeck.firstIndex(where: { $0.id == selectedId }) {
            return idx
        }
        return 0
    }

    private var currentCard: FlashcardItem? {
        guard activeDeck.indices.contains(currentIndex) else { return nil }
        return activeDeck[currentIndex]
    }

    private var remainingAheadCount: Int {
        max(0, activeDeck.count - 1 - currentIndex)
    }

    private var deckPeekBottomReserve: CGFloat {
        if remainingAheadCount >= 2 { return 28 }
        if remainingAheadCount == 1 { return 16 }
        return 4
    }

    /// Mathematically bounds the active card height inside Zone 2's measured viewport budget
    /// (minus stacked deck bottom peek allowance) so neither the active card nor the 2 peeking
    /// deck layers beneath can EVER touch or occlude Zone 3 on any card, preset, or font scale.
    private var resolvedCardHeight: CGFloat {
        let ceiling: CGFloat = isWideCanvas ? 584 : 556
        let breathing: CGFloat = 14
        if zone2AvailableHeight > 0 {
            let strictBudget = max(zone2AvailableHeight - deckPeekBottomReserve - breathing, 220)
            return min(strictBudget, ceiling)
        }
        let fallbackReserve: CGFloat = fontScale == .large ? 276 : 254
        guard stageGeometry.stageHeight > 0 else {
            return isWideCanvas ? 512 : 488
        }
        let availableBudget = max(stageGeometry.stageHeight - fallbackReserve - deckPeekBottomReserve, 240)
        return min(availableBudget, ceiling)
    }

    private var deckRebuildKey: String {
        "\(store.selectedFlashcardDeckChapterId ?? -1)|\(store.flashcardFilterMode.rawValue)|\(allCards.count)|\(store.masteredFlashcardCount)"
    }

    public var body: some View {
        ZStack {
            // Static Metal 柔白 / 墨夜 studio micro-grain backdrop (applied once)
            StudioCanvasBackdrop()

            if allCards.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在载入概念卡片…")
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Full-height 3-zone flex VStack — pinned Zone 1 & Zone 3 claim layout priority first,
                // guaranteeing 0px occlusion between card/deck stack and bottom dock on every preset & font scale.
                VStack(spacing: 0) {
                    masteryProgressStrip

                    if activeDeck.isEmpty {
                        emptyDeckStage
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if isSessionCompleted {
                        sessionCompletionStage
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let card = currentCard {
                        // Zone 1: Compact top context header (fixed intrinsic height)
                        topContextStrip(for: card)
                            .frame(maxWidth: Self.stageMaxWidth)
                            .padding(.horizontal, isWideCanvas ? 36 : 18)
                            .padding(.top, isWideCanvas ? 8 : 4)
                            .padding(.bottom, 6)
                            .fixedSize(horizontal: false, vertical: true)
                            .layoutPriority(1)

                        // Zone 2: Flexible bounded 3D physical card deck stage
                        boundedPhysicalCardStage(for: card)
                            .frame(maxWidth: Self.stageMaxWidth, maxHeight: .infinity)
                            .padding(.horizontal, isWideCanvas ? 36 : 18)
                            .onGeometryChange(for: CGFloat.self) { proxy in
                                (proxy.size.height / 2).rounded() * 2
                            } action: { nextHeight in
                                if abs(zone2AvailableHeight - nextHeight) >= 2 {
                                    zone2AvailableHeight = nextHeight
                                }
                            }

                        // Zone 3: Dedicated, permanently visible, non-overlapping bottom dock (fixed intrinsic height)
                        bottomControlDock(for: card)
                            .frame(maxWidth: Self.stageMaxWidth)
                            .padding(.horizontal, isWideCanvas ? 36 : 18)
                            .padding(.top, 8)
                            .padding(.bottom, 16)
                            .fixedSize(horizontal: false, vertical: true)
                            .layoutPriority(1)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: StageGeometry.self) { proxy in
            StageGeometry(
                isWideCanvas: proxy.size.width >= 660,
                stageHeight: (proxy.size.height / 4).rounded() * 4
            )
        } action: { next in
            if stageGeometry != next {
                stageGeometry = next
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    StudioHaptics.tap()
                    designerDetent = .large
                    isCardDesignerPresented = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "swatchpalette")
                            .font(.subheadline.weight(.medium))
                        if isWideCanvas {
                            Text("卡片样式")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                }
                .hoverEffect(.highlight)
                .accessibilityLabel("卡片样式")
                .accessibilityValue(cardStyle.preset.displayName)
                .accessibilityHint("打开卡片样式工坊，自定义配色、字体、圆角、暗纹与折射光泽")

                if !reviewedIdsInSession.isEmpty || isSessionCompleted {
                    Button {
                        resetSession()
                    } label: {
                        Label("重新开始", systemImage: "arrow.counterclockwise")
                    }
                    .accessibilityLabel("重新开始本轮复习")
                }
            }
        }
        .sheet(isPresented: $isCardDesignerPresented) {
            FlashcardStyleStudioSheet(
                sampleCard: currentCard ?? allCards.first
            )
            .environment(store)
            .environment(\.editorialPalette, palette)
            .environment(\.studioFontScale, fontScale)
            .preferredColorScheme(store.readerAppearance.preferredColorScheme)
            .presentationDetents([.medium, .large], selection: $designerDetent)
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            rebuildActiveDeck(ensureSelection: true)
            triggerDebugDesignerIfRequested()
        }
        .onDisappear {
            cardTransitionTask?.cancel()
            cardTransitionTask = nil
        }
        .onChange(of: store.debugOpenCardDesigner) { _, shouldOpen in
            if shouldOpen {
                triggerDebugDesignerIfRequested()
            }
        }
        .onChange(of: deckRebuildKey) { _, _ in
            rebuildActiveDeck(ensureSelection: true)
        }
        .onChange(of: store.selectedFlashcardId) { _, newId in
            #if DEBUG
            if let pendingId = pendingDebugFlipCardId, pendingId == newId {
                pendingDebugFlipCardId = nil
                isFlipped = true
                return
            }
            #endif
            if isFlipped {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    isFlipped = false
                }
            }
            if isSessionCompleted {
                isSessionCompleted = false
            }
        }
    }

    private func triggerDebugDesignerIfRequested() {
        guard store.debugOpenCardDesigner else { return }
        store.debugOpenCardDesigner = false
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 240_000_000)
            designerDetent = .large
            isCardDesignerPresented = true
        }
    }

    // MARK: - Top GPU-Scaled Mastery Strip

    private var masteryProgressStrip: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(palette.linen)
                .frame(height: 2.5)
            Rectangle()
                .fill(palette.jade)
                .frame(height: 2.5)
                .scaleEffect(x: max(0.001, masteryFraction), y: 1, anchor: .leading)
                .animation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion), value: masteryFraction)
        }
        .accessibilityLabel("总掌握进度 \(masteredTotalCount) / \(allCards.count)")
    }

    // MARK: - Zone 1: Quiet Context Strip + Brilliant Session Mastery Track

    private func topContextStrip(for card: FlashcardItem) -> some View {
        let windowInfo = sessionProgressWindow

        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 8) {
                    Text(String(format: "%02d", currentIndex + 1))
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                        .contentTransition(.numericText())
                        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: currentIndex)

                    Text("/ \(String(format: "%02d", activeDeck.count))")
                        .font(EditorialFonts.scaledCode(13, weight: .regular, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)

                    Text("·")
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)

                    Text(deckScopeLabel)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    if sessionMasteredStreak >= 2 {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .accessibilityHidden(true)
                            Text("\(sessionMasteredStreak) 连胜")
                                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        }
                        .foregroundStyle(palette.jade)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(palette.jadeTint, in: Capsule())
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Spacer(minLength: 8)

                Button {
                    StudioHaptics.tap()
                    store.jumpToChapter(card.chapterId)
                } label: {
                    Label("第 \(String(format: "%02d", card.chapterId)) 章精读", systemImage: "book.closed")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                .accessibilityLabel("跳转到第 \(card.chapterId) 章精读")
            }

            if windowInfo.total > 1 {
                EditorialSegmentedProgressTrack(
                    total: windowInfo.total,
                    completedIndices: windowInfo.completedIndices,
                    activeIndex: windowInfo.activeIndex,
                    compact: true
                )
            }
        }
    }

    private var sessionProgressWindow: (total: Int, completedIndices: Set<Int>, activeIndex: Int?) {
        let count = activeDeck.count
        guard count > 0 else { return (0, [], nil) }
        let maxDots = 12
        let windowSize = min(count, maxDots)
        let start = max(0, min(currentIndex - (windowSize / 2), count - windowSize))
        var completed: Set<Int> = []
        for offset in 0..<windowSize {
            let deckIdx = start + offset
            let cardId = activeDeck[deckIdx].id
            if (store.flashcardMastery[cardId] ?? 0) == 3 {
                completed.insert(offset)
            }
        }
        return (windowSize, completed, currentIndex - start)
    }

    private var deckScopeLabel: String {
        let scope: String
        if let chId = store.selectedFlashcardDeckChapterId {
            scope = "第 \(String(format: "%02d", chId)) 章卡组"
        } else {
            scope = "全部卡组"
        }
        if reviewedIdsInSession.isEmpty {
            return "\(scope) · 已掌握 \(masteredTotalCount)"
        }
        return "\(scope) · 本轮已评 \(reviewedIdsInSession.count)"
    }

    // MARK: - Zone 2: Bounded 3D Stacked Physical Deck Stage (Zero Overflow, 120fps Gesture Physics)

    private func boundedPhysicalCardStage(for card: FlashcardItem) -> some View {
        let cardHeight = resolvedCardHeight
        let resolvedPalette = cardPalette
        let style = cardStyle
        let radius = cardCornerRadius
        let dragProgress = min(abs(cardDragOffsetX) / 110.0, 1.0)
        let canSwipeLeft = currentIndex < activeDeck.count - 1
        let canSwipeRight = currentIndex > 0
        let effectiveDeckRise: CGFloat = reduceMotion ? 0 : dragProgress

        // Depth-2 card (2nd upcoming): smoothly rises from (scale 0.91, offsetY 24) -> (0.955, 12)
        let depth2Scale: CGFloat = 0.91 + 0.045 * effectiveDeckRise
        let depth2OffsetY: CGFloat = 24.0 - 12.0 * effectiveDeckRise

        // Depth-1 card (next upcoming): smoothly rises from (scale 0.955, offsetY 12) -> (1.0, 0)
        let depth1Scale: CGFloat = 0.955 + 0.045 * effectiveDeckRise
        let depth1OffsetY: CGFloat = 12.0 - 12.0 * effectiveDeckRise

        // Active card continuous physics
        let dragTiltZ: Double = reduceMotion ? 0 : Double(cardDragOffsetX) / 28.0
        let dragTiltY: Double = reduceMotion ? 0 : Double(cardDragOffsetX) / 24.0
        let dragArcY: CGFloat = reduceMotion ? 0 : -min(abs(cardDragOffsetX) * 0.045, 7.0)

        return ZStack {
            // Stacked Card Depth 2 (2 cards ahead)
            if remainingAheadCount >= 2 {
                stackedDeckLayer(
                    fill: resolvedPalette.deckBack2,
                    border: resolvedPalette.deckBackBorder.opacity(0.85),
                    topRim: resolvedPalette.topHighlightRim.opacity(0.42),
                    cornerRadius: radius,
                    shadowColor: resolvedPalette.shadowColor.opacity(0.45)
                )
                .frame(maxWidth: .infinity)
                .frame(height: cardHeight)
                .scaleEffect(depth2Scale, anchor: .bottom)
                .offset(y: depth2OffsetY)
                .accessibilityHidden(true)
            }

            // Stacked Card Depth 1 (next upcoming card — rises dynamically as user drags!)
            if remainingAheadCount >= 1 {
                stackedDeckLayer(
                    fill: resolvedPalette.deckBack1,
                    border: resolvedPalette.deckBackBorder,
                    topRim: resolvedPalette.topHighlightRim.opacity(0.68),
                    cornerRadius: radius,
                    shadowColor: resolvedPalette.shadowColor.opacity(0.68)
                )
                .frame(maxWidth: .infinity)
                .frame(height: cardHeight)
                .scaleEffect(depth1Scale, anchor: .bottom)
                .offset(y: depth1OffsetY)
                .accessibilityHidden(true)
            }

            // Active Interactive 3D Physical Card
            Group {
                if reduceMotion {
                    ZStack {
                        if isFlipped {
                            cardBackFace(card, style: style, cardPalette: resolvedPalette)
                                .transition(.opacity)
                        } else {
                            cardFrontFace(card, style: style, cardPalette: resolvedPalette)
                                .transition(.opacity)
                        }
                    }
                    .shadow(color: resolvedPalette.shadowColor, radius: 14, x: 0, y: 6)
                    .animation(.easeInOut(duration: 0.18), value: isFlipped)
                } else {
                    let signedDragTilt = Double(max(-1.0, min(1.0, cardDragOffsetX / Self.swipeCommitThreshold)))
                    ZStack {
                        cardFrontFace(card, style: style, cardPalette: resolvedPalette)
                            .modifier(
                                FlashcardFlipModifier(
                                    angleDegrees: isFlipped ? 180.0 : 0.0,
                                    dragTiltSigned: signedDragTilt,
                                    isBack: false,
                                    cornerRadius: radius,
                                    sheenEnabled: style.metalSheenEnabled,
                                    sheenIntensity: resolvedPalette.sheenIntensity,
                                    isDarkSurface: resolvedPalette.isDarkSurface,
                                    shadowColor: resolvedPalette.shadowColor,
                                    shadowMultiplier: 1.0
                                )
                            )

                        cardBackFace(card, style: style, cardPalette: resolvedPalette)
                            .modifier(
                                FlashcardFlipModifier(
                                    angleDegrees: isFlipped ? 180.0 : 0.0,
                                    dragTiltSigned: signedDragTilt,
                                    isBack: true,
                                    cornerRadius: radius,
                                    sheenEnabled: style.metalSheenEnabled,
                                    sheenIntensity: resolvedPalette.sheenIntensity,
                                    isDarkSurface: resolvedPalette.isDarkSurface,
                                    shadowColor: resolvedPalette.shadowColor,
                                    shadowMultiplier: 1.0
                                )
                            )
                    }
                    .animation(EditorialMotion.flip, value: isFlipped)
                }
            }
            .id("\(card.id)-\(style.preset.rawValue)")
            .frame(maxWidth: .infinity)
            .frame(height: cardHeight)
            .overlay {
                // Rating semantic pulse highlight rim
                if let pulseTone = ratingPulseTone {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(pulseTone.opacity(0.85), lineWidth: 2.2)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .topLeading) {
                if cardDragOffsetX > 22 && canSwipeRight && !isTransitioningCard {
                    swipeDirectionHintPill(
                        title: "上一张",
                        systemImage: "chevron.left",
                        leadingIcon: true,
                        committed: abs(cardDragOffsetX) >= Self.swipeCommitThreshold,
                        progress: min((cardDragOffsetX - 22) / 74.0, 1.0),
                        cardPalette: resolvedPalette
                    )
                    .padding(.top, 16)
                    .padding(.leading, 18)
                }
            }
            .overlay(alignment: .topTrailing) {
                if cardDragOffsetX < -22 && canSwipeLeft && !isTransitioningCard {
                    swipeDirectionHintPill(
                        title: "下一张",
                        systemImage: "chevron.right",
                        leadingIcon: false,
                        committed: abs(cardDragOffsetX) >= Self.swipeCommitThreshold,
                        progress: min((-cardDragOffsetX - 22) / 74.0, 1.0),
                        cardPalette: resolvedPalette
                    )
                    .padding(.top, 16)
                    .padding(.trailing, 18)
                }
            }
            .scaleEffect(ratingPulseScale)
            .offset(x: cardDragOffsetX, y: dragArcY)
            .rotationEffect(.degrees(dragTiltZ))
            .rotation3DEffect(
                .degrees(dragTiltY),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.46
            )
            .opacity(outgoingCardOpacity)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 18, coordinateSpace: .local)
                .onChanged { value in
                    guard !isTransitioningCard else { return }
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if !isHorizontalSwiping {
                        // Strict vertical scroll protection for long card backs (e.g. fc-25 at .large)
                        guard abs(dx) > abs(dy) * 1.35 else { return }
                        isHorizontalSwiping = true
                    }

                    let atStartEdge = currentIndex <= 0 && dx > 0
                    let atEndEdge = currentIndex >= activeDeck.count - 1 && dx < 0
                    let resistance: CGFloat = (atStartEdge || atEndEdge) ? 0.24 : 0.92
                    let nextOffset = max(-240, min(240, dx * resistance))
                    cardDragOffsetX = nextOffset

                    let canCommit = !(atStartEdge || atEndEdge)
                    if canCommit && !didCrossSwipeThreshold && abs(nextOffset) >= Self.swipeCommitThreshold {
                        didCrossSwipeThreshold = true
                        StudioHaptics.selection()
                    } else if didCrossSwipeThreshold && abs(nextOffset) < Self.swipeCommitThreshold - 10 {
                        didCrossSwipeThreshold = false
                    }
                }
                .onEnded { value in
                    let wasHorizontal = isHorizontalSwiping
                    isHorizontalSwiping = false
                    didCrossSwipeThreshold = false

                    guard wasHorizontal, !isTransitioningCard else {
                        if cardDragOffsetX != 0 && !isTransitioningCard {
                            withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                                cardDragOffsetX = 0
                            }
                        }
                        return
                    }

                    let predictedDx = value.predictedEndTranslation.width
                    if (cardDragOffsetX <= -Self.swipeCommitThreshold || predictedDx < -180)
                        && currentIndex < activeDeck.count - 1 {
                        moveCardAnimated(delta: 1, fromSwipe: true)
                    } else if (cardDragOffsetX >= Self.swipeCommitThreshold || predictedDx > 180)
                        && currentIndex > 0 {
                        moveCardAnimated(delta: -1, fromSwipe: true)
                    } else {
                        withAnimation(
                            EditorialMotion.resolve(
                                .spring(response: 0.34, dampingFraction: 0.78),
                                reduceMotion: reduceMotion
                            )
                        ) {
                            cardDragOffsetX = 0
                        }
                    }
                }
        )
        .padding(.bottom, deckPeekBottomReserve)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func stackedDeckLayer(
        fill: Color,
        border: Color,
        topRim: Color,
        cornerRadius: CGFloat,
        shadowColor: Color
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return shape
            .fill(fill)
            .overlay(
                shape
                    .strokeBorder(
                        LinearGradient(
                            colors: [topRim, topRim.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .center
                        ),
                        lineWidth: 0.8
                    )
                    .padding(0.5)
            )
            .overlay(
                shape.strokeBorder(border, lineWidth: 0.75)
            )
            .shadow(color: shadowColor, radius: 8, x: 0, y: 4)
    }

    private func swipeDirectionHintPill(
        title: String,
        systemImage: String,
        leadingIcon: Bool,
        committed: Bool,
        progress: CGFloat,
        cardPalette: FlashcardResolvedPalette
    ) -> some View {
        let clampedProgress = min(max(progress, 0.0), 1.0)
        return HStack(spacing: 4) {
            if leadingIcon {
                Image(systemName: systemImage)
                    .font(.caption.weight(.bold))
            }
            Text(title)
                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
            if !leadingIcon {
                Image(systemName: systemImage)
                    .font(.caption.weight(.bold))
            }
        }
        .foregroundStyle(committed ? cardPalette.accentForeground : cardPalette.accent)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(committed ? cardPalette.accent : cardPalette.accentTint)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(cardPalette.accent.opacity(committed ? 0.0 : 0.35), lineWidth: 0.8)
        )
        .scaleEffect(committed ? 1.04 : (0.94 + 0.06 * clampedProgress))
        .opacity(Double(clampedProgress))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: committed)
    }

    // MARK: Card Front Face (Internal Vertical ScrollView — Never Overflows)

    private func cardFrontFace(
        _ card: FlashcardItem,
        style: FlashcardCardStyle,
        cardPalette: FlashcardResolvedPalette
    ) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0
        let padH: CGFloat = isWideCanvas ? 32 : 20
        let typo = style.typography
        let innerRadius = style.cornerStyle.innerCornerRadius
        let outerRadius = style.cornerStyle.cornerRadius

        return VStack(alignment: .leading, spacing: 0) {
            // Pinned card top index bar
            HStack(alignment: .center, spacing: 8) {
                Text(card.category)
                    .font(typo.metaFont(scale: fontScale, weight: .semibold))
                    .foregroundStyle(cardPalette.accent)
                    .lineLimit(1)

                Text("·")
                    .foregroundStyle(cardPalette.mutedInk)
                    .accessibilityHidden(true)

                Text(card.stageLabel)
                    .font(typo.metaFont(scale: fontScale, weight: .regular))
                    .foregroundStyle(cardPalette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                masteryStatusTag(level: level, cardPalette: cardPalette)
            }
            .padding(.horizontal, padH)
            .padding(.top, isWideCanvas ? 22 : 17)
            .padding(.bottom, 13)

            HairlineDivider(color: cardPalette.hairline)
                .padding(.horizontal, padH)

            // Internally scrollable front body — even long front prompts & code never collide with the dock
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 18) {
                    EditorialInlineText(
                        card.frontTitle,
                        font: typo.titleFont(scale: fontScale),
                        color: cardPalette.ink,
                        codePointSize: 20,
                        lineSpacing: 5,
                        showCodeBackground: false,
                        inlineCodeInk: cardPalette.inlineCodeInk,
                        inlineCodeBackground: cardPalette.inlineCodeBackground
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    EditorialInlineText(
                        card.frontPrompt,
                        font: typo.leadFont(scale: fontScale),
                        color: cardPalette.secondaryInk,
                        codePointSize: 15.5,
                        lineSpacing: 7,
                        inlineCodeInk: cardPalette.inlineCodeInk,
                        inlineCodeBackground: cardPalette.inlineCodeBackground
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    if let frontCode = card.frontCode,
                       !frontCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        FlashcardCodeWell(
                            code: frontCode,
                            cardPalette: cardPalette,
                            cornerRadius: innerRadius
                        )
                        .padding(.top, 2)
                    }
                }
                .padding(.horizontal, padH)
                .padding(.vertical, isWideCanvas ? 24 : 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            HairlineDivider(color: cardPalette.hairline)
                .padding(.horizontal, padH)

            // Pinned quiet card footer (100% touch-first iPadOS — zero desktop keyboard hints)
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(cardPalette.accent)
                    .accessibilityHidden(true)

                Text("轻点卡片翻转查看解析")
                    .font(typo.metaFont(scale: fontScale, weight: .regular))
                    .foregroundStyle(cardPalette.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text("正面 · 左右轻扫切卡")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(cardPalette.mutedInk)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, padH)
            .padding(.vertical, 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            FlashcardSurfaceBackdrop(
                style: style,
                cardPalette: cardPalette,
                isBackFace: false
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .environment(\.editorialPalette, cardPalette.asEditorialPalette)
        .onTapGesture {
            guard !isTransitioningCard else { return }
            flipCard()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("概念卡片正面：\(card.frontTitle)。\(card.frontPrompt)")
        .accessibilityHint("轻点翻转卡片查看答案与直觉解析，左右轻扫切换卡片")
    }

    // MARK: Card Back Face (Internal Vertical ScrollView — 100% Zero Occlusion on Longest Cards!)

    private func cardBackFace(
        _ card: FlashcardItem,
        style: FlashcardCardStyle,
        cardPalette: FlashcardResolvedPalette
    ) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0
        let padH: CGFloat = isWideCanvas ? 32 : 20
        let typo = style.typography
        let innerRadius = style.cornerStyle.innerCornerRadius
        let outerRadius = style.cornerStyle.cornerRadius

        return VStack(alignment: .leading, spacing: 0) {
            // Pinned compact answer header
            HStack(alignment: .center, spacing: 8) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(cardPalette.positive)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)

                Text("答案与核心直觉")
                    .font(typo.metaFont(scale: fontScale, weight: .semibold))
                    .foregroundStyle(cardPalette.positive)
                    .lineLimit(1)

                Spacer(minLength: 8)

                masteryStatusTag(level: level, cardPalette: cardPalette)
            }
            .padding(.horizontal, padH)
            .padding(.top, isWideCanvas ? 20 : 16)
            .padding(.bottom, 12)

            HairlineDivider(color: cardPalette.hairline)
                .padding(.horizontal, padH)

            // Internally scrollable back body — longest answer + multi-line code + intuition scrolls cleanly INSIDE the card!
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 15) {
                    EditorialInlineText(
                        card.frontTitle,
                        font: typo.backTitleFont(scale: fontScale),
                        color: cardPalette.ink,
                        codePointSize: 16.5,
                        lineSpacing: 3,
                        showCodeBackground: false,
                        inlineCodeInk: cardPalette.inlineCodeInk,
                        inlineCodeBackground: cardPalette.inlineCodeBackground
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    EditorialInlineText(
                        card.backAnswer,
                        font: typo.bodyFont(scale: fontScale),
                        color: cardPalette.ink,
                        codePointSize: 14.5,
                        lineSpacing: 7.0,
                        inlineCodeInk: cardPalette.inlineCodeInk,
                        inlineCodeBackground: cardPalette.inlineCodeBackground
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                    if let backCode = card.backCode,
                       !backCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        FlashcardCodeWell(
                            code: backCode,
                            cardPalette: cardPalette,
                            cornerRadius: innerRadius
                        )
                    }

                    // Quiet Swiss-Japanese left-ruled intuition note
                    HStack(alignment: .top, spacing: 0) {
                        Rectangle()
                            .fill(cardPalette.accent)
                            .frame(width: 2.5)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 5) {
                            Text("核心直觉")
                                .font(typo.metaFont(scale: fontScale, weight: .semibold))
                                .foregroundStyle(cardPalette.accent)

                            EditorialInlineText(
                                card.intuitionNote,
                                font: typo.captionFont(scale: fontScale),
                                color: cardPalette.secondaryInk,
                                codePointSize: 13.5,
                                lineSpacing: 5.5,
                                inlineCodeInk: cardPalette.inlineCodeInk,
                                inlineCodeBackground: cardPalette.inlineCodeBackground
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(cardPalette.accentTint)
                    .clipShape(RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
                }
                .padding(.horizontal, padH)
                .padding(.top, 16)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            HairlineDivider(color: cardPalette.hairline)
                .padding(.horizontal, padH)

            // Pinned quiet card footer (>= 44pt tactile chapter link, aligned with front face frame)
            HStack(spacing: 8) {
                Button {
                    StudioHaptics.tap()
                    store.jumpToChapter(card.chapterId)
                } label: {
                    Label("深入阅读第 \(String(format: "%02d", card.chapterId)) 章", systemImage: "arrow.up.right")
                        .lineLimit(1)
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: cardPalette.accent))
                .padding(.leading, -12)

                Spacer(minLength: 8)

                Text("背面 · 解析")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(cardPalette.mutedInk)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, padH)
            .padding(.vertical, 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            FlashcardSurfaceBackdrop(
                style: style,
                cardPalette: cardPalette,
                isBackFace: true
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .environment(\.editorialPalette, cardPalette.asEditorialPalette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("概念卡片背面解析：\(card.backAnswer)。核心直觉：\(card.intuitionNote)")
    }

    private func masteryStatusTag(level: Int, cardPalette: FlashcardResolvedPalette) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(FlashcardDeckQuery.masteryColor(for: level, cardPalette: cardPalette))
                .frame(width: 6.5, height: 6.5)
                .accessibilityHidden(true)
            Text(FlashcardDeckQuery.masteryLabel(for: level))
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                .foregroundStyle(cardPalette.secondaryInk)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Zone 3: Permanently Visible, Non-Overlapping Bottom Control Dock

    private func bottomControlDock(for card: FlashcardItem) -> some View {
        VStack(spacing: 8) {
            if isFlipped {
                // Clean 3-button touch-first spaced-repetition rating strip (`生疏` / `熟悉` / `已掌握`)
                HStack(spacing: 10) {
                    ratingPill(
                        title: "生疏",
                        systemImage: "arrow.clockwise",
                        tint: palette.vermilion,
                        tintBg: palette.vermilionTint
                    ) {
                        rateCurrentCard(card, level: 1)
                    }

                    ratingPill(
                        title: "熟悉",
                        systemImage: "sparkles",
                        tint: palette.accent,
                        tintBg: palette.accentTint
                    ) {
                        rateCurrentCard(card, level: 2)
                    }

                    ratingPill(
                        title: "已掌握",
                        systemImage: "checkmark.circle.fill",
                        tint: palette.jade,
                        tintBg: palette.jadeTint
                    ) {
                        rateCurrentCard(card, level: 3)
                    }
                }
                .disabled(isTransitioningCard)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }

            // Always-visible touch navigation bar (`上一张` · `翻转查看答案` / `返回正面` · `下一张`)
            HStack(spacing: 12) {
                Button {
                    moveCardAnimated(delta: -1, fromSwipe: false)
                } label: {
                    Label("上一张", systemImage: "chevron.left")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .disabled(currentIndex <= 0 || isTransitioningCard)
                .opacity(currentIndex <= 0 ? 0.42 : 1.0)
                .accessibilityLabel("上一张卡片")

                Spacer(minLength: 6)

                Button {
                    flipCard()
                } label: {
                    Label(isFlipped ? "返回正面" : "翻转查看答案", systemImage: isFlipped ? "arrow.uturn.backward" : "rectangle.2.swap")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .disabled(isTransitioningCard)
                .accessibilityLabel(isFlipped ? "返回卡片正面" : "翻转查看答案")

                Spacer(minLength: 6)

                Button {
                    moveCardAnimated(delta: 1, fromSwipe: false)
                } label: {
                    HStack(spacing: 4) {
                        Text("下一张")
                        Image(systemName: "chevron.right")
                            .accessibilityHidden(true)
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .disabled(currentIndex >= activeDeck.count - 1 || isTransitioningCard)
                .opacity(currentIndex >= activeDeck.count - 1 ? 0.42 : 1.0)
                .accessibilityLabel("下一张卡片")
            }
        }
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: isFlipped)
    }

    private func ratingPill(
        title: String,
        systemImage: String,
        tint: Color,
        tintBg: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: max(12, round(12 * fontScale.scaleMultiplier)), weight: .semibold))
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaled(
                        14,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(minHeight: EditorialMetrics.minTapTarget)
        }
        .buttonStyle(FlashcardRatingButtonStyle(tint: tint, tintBg: tintBg))
        .accessibilityLabel("标记为\(title)")
    }

    // MARK: - Calm Completion & Empty States

    private var sessionCompletionStage: some View {
        let radius = cardCornerRadius
        return VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(palette.jadeTint)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(palette.jade)
            }
            .frame(width: 68, height: 68)
            .accessibilityHidden(true)

            Text("完成本轮卡片复习")
                .font(EditorialFonts.scaledTitle(fontScale))
                .foregroundStyle(palette.ink)

            Text("本轮已评估 \(reviewedIdsInSession.count) 张概念卡片，当前累计掌握 \(masteredTotalCount) / \(allCards.count) 张核心概念。")
                .font(EditorialFonts.scaledBody(fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            HStack(spacing: 12) {
                Button("重新开始本轮") {
                    resetSession()
                }
                .buttonStyle(EditorialPrimaryButtonStyle())

                if dueTotalCount > 0 && store.flashcardFilterMode != .unmastered {
                    Button("仅复习待巩固 (\(dueTotalCount))") {
                        store.flashcardFilterMode = .unmastered
                        resetSession()
                    }
                    .buttonStyle(EditorialOutlineButtonStyle())
                }
            }
            .padding(.top, 4)
        }
        .padding(36)
        .frame(maxWidth: 620)
        .background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
        )
        .padding(.horizontal, 24)
    }

    private var emptyDeckStage: some View {
        ContentUnavailableView {
            Label("当前筛选条件下暂无卡片", systemImage: "rectangle.on.rectangle.angled")
        } description: {
            Text("可以切换章节卡组或选择「全部」掌握状态来浏览所有 \(allCards.count) 张核心概念卡片。")
        } actions: {
            Button("查看全部 \(allCards.count) 张卡片") {
                store.selectedFlashcardDeckChapterId = nil
                store.flashcardFilterMode = .all
                resetSession()
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
        }
        .padding(.vertical, 48)
    }

    // MARK: - Actions, Deck Sync & 120fps Card Launch Choreography

    private func rebuildActiveDeck(ensureSelection: Bool) {
        let nextDeck = FlashcardDeckQuery.filter(
            cards: allCards,
            chapterId: store.selectedFlashcardDeckChapterId,
            filterMode: store.flashcardFilterMode,
            mastery: store.flashcardMastery
        )
        activeDeck = nextDeck

        #if DEBUG
        if !didApplyDebugLaunchState && !nextDeck.isEmpty {
            if let debugIdx = store.debugFlashcardIndex, nextDeck.indices.contains(debugIdx) {
                didApplyDebugLaunchState = true
                let targetId = nextDeck[debugIdx].id
                if store.debugAutoFlipCard {
                    pendingDebugFlipCardId = targetId
                    isFlipped = true
                }
                if store.selectedFlashcardId != targetId {
                    store.selectedFlashcardId = targetId
                } else {
                    pendingDebugFlipCardId = nil
                }
                return
            } else if store.debugAutoFlipCard {
                didApplyDebugLaunchState = true
                if store.selectedFlashcardId == nil, let first = nextDeck.first {
                    pendingDebugFlipCardId = first.id
                    store.selectedFlashcardId = first.id
                }
                isFlipped = true
                return
            }
        }
        #endif

        guard ensureSelection else { return }
        if nextDeck.isEmpty {
            store.selectedFlashcardId = nil
            isFlipped = false
        } else if let selectedId = store.selectedFlashcardId,
                  nextDeck.contains(where: { $0.id == selectedId }) {
            return
        } else {
            store.selectedFlashcardId = nextDeck.first?.id
        }
    }

    private func flipCard() {
        guard !isTransitioningCard else { return }
        StudioHaptics.tap()
        if reduceMotion {
            isFlipped.toggle()
        } else {
            withAnimation(EditorialMotion.flip) {
                isFlipped.toggle()
            }
        }
    }

    private func moveCardAnimated(delta: Int, fromSwipe: Bool) {
        let target = currentIndex + delta
        guard activeDeck.indices.contains(target), !isTransitioningCard else { return }
        let targetId = activeDeck[target].id

        if !fromSwipe {
            StudioHaptics.selection()
        }

        if reduceMotion {
            cardDragOffsetX = 0
            outgoingCardOpacity = 1.0
            isFlipped = false
            isSessionCompleted = false
            store.selectedFlashcardId = targetId
            return
        }

        isTransitioningCard = true
        let exitX: CGFloat = delta > 0 ? -520 : 520

        withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
            cardDragOffsetX = exitX
            outgoingCardOpacity = 0.0
        }

        cardTransitionTask?.cancel()
        cardTransitionTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 195_000_000)
            guard !Task.isCancelled else { return }

            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                isFlipped = false
                isSessionCompleted = false
                store.selectedFlashcardId = targetId
                cardDragOffsetX = delta > 0 ? 0 : -28
                outgoingCardOpacity = delta > 0 ? 1.0 : 0.86
            }

            if delta < 0 {
                withAnimation(EditorialMotion.snappy) {
                    cardDragOffsetX = 0
                    outgoingCardOpacity = 1.0
                }
            }
            isTransitioningCard = false
        }
    }

    private func rateCurrentCard(_ card: FlashcardItem, level: Int) {
        guard !isTransitioningCard else { return }

        let previousIndex = currentIndex
        let wasLast = previousIndex >= activeDeck.count - 1
        let resolved = cardPalette

        reviewedIdsInSession.insert(card.id)
        store.setFlashcardMastery(level, for: card.id)

        let pulseColor: Color
        switch level {
        case 3:
            pulseColor = resolved.positive
            StudioHaptics.success()
            sessionMasteredStreak += 1
            let awarded = store.awardXP(
                10,
                reason: "概念卡片已掌握",
                awardKey: "flashcard-mastered::\(card.id)",
                showHudToast: true
            )
            if !awarded {
                store.showHud(
                    icon: "checkmark.circle.fill",
                    message: "已掌握 · \(card.frontTitle)",
                    tone: .jade
                )
            }
        case 2:
            pulseColor = resolved.accent
            StudioHaptics.tap()
            sessionMasteredStreak = 0
            store.showHud(icon: "sparkles", message: "已标记熟悉", tone: .accent)
        default:
            pulseColor = resolved.caution
            StudioHaptics.selection()
            sessionMasteredStreak = 0
            store.showHud(icon: "arrow.clockwise", message: "已加入待巩固队列", tone: .neutral)
        }

        let updatedDeck = FlashcardDeckQuery.filter(
            cards: allCards,
            chapterId: store.selectedFlashcardDeckChapterId,
            filterMode: store.flashcardFilterMode,
            mastery: store.flashcardMastery
        )

        let shouldComplete = updatedDeck.isEmpty || wasLast
        let nextTargetId: String? = {
            guard !shouldComplete else { return nil }
            if store.flashcardFilterMode == .unmastered && level == 3 {
                let clamped = min(previousIndex, updatedDeck.count - 1)
                return updatedDeck[clamped].id
            } else {
                let nextIdx = min(previousIndex + 1, updatedDeck.count - 1)
                return updatedDeck[nextIdx].id
            }
        }()

        if reduceMotion {
            activeDeck = updatedDeck
            isFlipped = false
            if shouldComplete {
                isSessionCompleted = true
                store.triggerCelebration("完成本轮卡片复习")
            } else if let nextTargetId {
                store.selectedFlashcardId = nextTargetId
            }
            return
        }

        // Tactile rating choreography: crisp semantic pulse -> directional deck advance
        isTransitioningCard = true
        withAnimation(.spring(response: 0.18, dampingFraction: 0.72)) {
            ratingPulseTone = pulseColor
            ratingPulseScale = 1.022
        }

        cardTransitionTask?.cancel()
        cardTransitionTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 115_000_000)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
                ratingPulseScale = 0.98
                cardDragOffsetX = -520
                outgoingCardOpacity = 0.0
            }

            try? await Task.sleep(nanoseconds: 195_000_000)
            guard !Task.isCancelled else { return }

            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                activeDeck = updatedDeck
                isFlipped = false
                cardDragOffsetX = 0
                outgoingCardOpacity = 1.0
                ratingPulseTone = nil
                ratingPulseScale = 1.0
                if let nextTargetId {
                    store.selectedFlashcardId = nextTargetId
                }
            }

            if shouldComplete {
                withAnimation(EditorialMotion.smooth) {
                    isSessionCompleted = true
                }
                store.triggerCelebration("完成本轮卡片复习")
            }

            isTransitioningCard = false
        }
    }

    private func resetSession() {
        cardTransitionTask?.cancel()
        cardTransitionTask = nil
        isTransitioningCard = false
        cardDragOffsetX = 0
        outgoingCardOpacity = 1.0
        ratingPulseTone = nil
        ratingPulseScale = 1.0

        StudioHaptics.tap()
        isFlipped = false
        reviewedIdsInSession.removeAll()
        sessionMasteredStreak = 0
        isSessionCompleted = false
        rebuildActiveDeck(ensureSelection: false)
        store.selectedFlashcardId = activeDeck.first?.id
    }
}

// MARK: - Bespoke Interactive "卡片样式工坊" Sheet (Live Preview + 5 Presets + Typography + Corners + Motifs + Metal Sheen)

private struct FlashcardStyleStudioSheet: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    let sampleCard: FlashcardItem?

    @State private var previewFlipped: Bool = false
    @State private var sheetWidth: CGFloat = 560

    private var style: FlashcardCardStyle {
        store.flashcardStyle
    }

    private var resolvedPalette: FlashcardResolvedPalette {
        style.resolvedPalette(for: palette)
    }

    private var isTwoColumnControls: Bool {
        sheetWidth >= 460
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 13) {
                    // 1. Real-Time Physical Mini Deck Preview (Tap to flip front <-> back!)
                    livePreviewStage

                    // 2. 5 Curated Tactile Cardstock Presets
                    studioSection(title: "纸质与配色", trailingHint: style.preset.displayName) {
                        presetSwatchStrip
                    }

                    // 3. Typography Personality & Corner Silhouette (2-column on regular iPad sheet)
                    if isTwoColumnControls {
                        HStack(alignment: .top, spacing: 12) {
                            studioSection(title: "字体风格", trailingHint: style.typography.shortName) {
                                typographySelectorRow
                            }
                            .frame(maxWidth: .infinity)

                            studioSection(title: "卡片圆角", trailingHint: style.cornerStyle.shortName) {
                                cornerStyleSelectorRow
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        studioSection(title: "字体风格", trailingHint: style.typography.displayName) {
                            typographySelectorRow
                        }
                        studioSection(title: "卡片圆角", trailingHint: style.cornerStyle.displayName) {
                            cornerStyleSelectorRow
                        }
                    }

                    // 4. 4 Subtle Editorial Surface Motifs (Live vector mini-thumbnails!)
                    studioSection(title: "卡面暗纹", trailingHint: style.motif.displayName) {
                        motifSelectorGrid
                    }

                    // 5. Metal Refractive Sheen Toggle
                    metalSheenToggleRow
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .onGeometryChange(for: CGFloat.self) { proxy in
                (proxy.size.width / 8).rounded() * 8
            } action: { nextWidth in
                if abs(sheetWidth - nextWidth) >= 8 {
                    sheetWidth = nextWidth
                }
            }
            .navigationTitle("卡片样式工坊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                            store.resetFlashcardStyle()
                        }
                    } label: {
                        Label("恢复默认", systemImage: "arrow.counterclockwise")
                            .labelStyle(.titleAndIcon)
                            .font(.subheadline.weight(.medium))
                    }
                    .disabled(style.isDefault)
                    .opacity(style.isDefault ? 0.38 : 1.0)
                    .accessibilityLabel("恢复默认卡片样式")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        StudioHaptics.tap()
                        dismiss()
                    } label: {
                        Text("完成")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
    }

    // MARK: Live Interactive Physical Mini-Card Preview

    private var livePreviewStage: some View {
        let previewPalette = resolvedPalette
        let previewRadius = max(8, style.cornerStyle.cornerRadius * 0.72)
        let previewTitle = sampleCard?.frontTitle ?? "Functor 与 fmap"
        let previewCode = sampleCard?.frontCode ?? "fmap :: (a -> b) -> f a -> f b"
        let previewCategory = sampleCard?.category ?? "核心抽象"
        let previewIntuition = sampleCard?.intuitionNote ?? "保持容器结构不变，仅将纯函数映射至内部元素。"

        return VStack(spacing: 8) {
            ZStack {
                // Depth-2 miniature deck peek
                RoundedRectangle(cornerRadius: previewRadius, style: .continuous)
                    .fill(previewPalette.deckBack2)
                    .overlay(
                        RoundedRectangle(cornerRadius: previewRadius, style: .continuous)
                            .strokeBorder(previewPalette.deckBackBorder.opacity(0.85), lineWidth: 0.7)
                    )
                    .frame(height: 126)
                    .scaleEffect(0.91, anchor: .bottom)
                    .offset(y: 10)
                    .accessibilityHidden(true)

                // Depth-1 miniature deck peek
                RoundedRectangle(cornerRadius: previewRadius, style: .continuous)
                    .fill(previewPalette.deckBack1)
                    .overlay(
                        RoundedRectangle(cornerRadius: previewRadius, style: .continuous)
                            .strokeBorder(previewPalette.deckBackBorder, lineWidth: 0.75)
                    )
                    .frame(height: 126)
                    .scaleEffect(0.955, anchor: .bottom)
                    .offset(y: 5)
                    .accessibilityHidden(true)

                // Interactive live 3D flippable mini card
                Group {
                    if reduceMotion {
                        if previewFlipped {
                            miniPreviewBackFace(
                                title: previewTitle,
                                intuition: previewIntuition,
                                cardPalette: previewPalette,
                                radius: previewRadius
                            )
                            .shadow(color: previewPalette.shadowColor, radius: 10, x: 0, y: 4)
                        } else {
                            miniPreviewFrontFace(
                                category: previewCategory,
                                title: previewTitle,
                                code: previewCode,
                                cardPalette: previewPalette,
                                radius: previewRadius
                            )
                            .shadow(color: previewPalette.shadowColor, radius: 10, x: 0, y: 4)
                        }
                    } else {
                        ZStack {
                            miniPreviewFrontFace(
                                category: previewCategory,
                                title: previewTitle,
                                code: previewCode,
                                cardPalette: previewPalette,
                                radius: previewRadius
                            )
                            .modifier(
                                FlashcardFlipModifier(
                                    angleDegrees: previewFlipped ? 180.0 : 0.0,
                                    isBack: false,
                                    cornerRadius: previewRadius,
                                    sheenEnabled: style.metalSheenEnabled,
                                    sheenIntensity: previewPalette.sheenIntensity,
                                    isDarkSurface: previewPalette.isDarkSurface,
                                    shadowColor: previewPalette.shadowColor,
                                    shadowMultiplier: 0.65
                                )
                            )

                            miniPreviewBackFace(
                                title: previewTitle,
                                intuition: previewIntuition,
                                cardPalette: previewPalette,
                                radius: previewRadius
                            )
                            .modifier(
                                FlashcardFlipModifier(
                                    angleDegrees: previewFlipped ? 180.0 : 0.0,
                                    isBack: true,
                                    cornerRadius: previewRadius,
                                    sheenEnabled: style.metalSheenEnabled,
                                    sheenIntensity: previewPalette.sheenIntensity,
                                    isDarkSurface: previewPalette.isDarkSurface,
                                    shadowColor: previewPalette.shadowColor,
                                    shadowMultiplier: 0.65
                                )
                            )
                        }
                        .animation(EditorialMotion.flip, value: previewFlipped)
                    }
                }
                .frame(height: 126)
            }
            .padding(.bottom, 10)
            .contentShape(Rectangle())
            .onTapGesture {
                StudioHaptics.tap()
                if reduceMotion {
                    previewFlipped.toggle()
                } else {
                    withAnimation(EditorialMotion.flip) {
                        previewFlipped.toggle()
                    }
                }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("卡片样式实时预览，当前为\(previewFlipped ? "背面" : "正面")")
            .accessibilityHint("轻点翻转实时预览卡片正反面效果")

            // Quiet preview summary caption
            HStack(spacing: 6) {
                Image(systemName: "hand.tap")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text("轻点上方卡片预览 3D 翻转")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                Spacer(minLength: 6)
                Text("\(style.preset.displayName) · \(style.typography.shortName) · \(style.cornerStyle.shortName)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(palette.linen.opacity(palette.isDark ? 0.55 : 0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
    }

    private func miniPreviewFrontFace(
        category: String,
        title: String,
        code: String,
        cardPalette: FlashcardResolvedPalette,
        radius: CGFloat
    ) -> some View {
        let firstCodeLine = code
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? code
        let highlighted = HaskellSyntaxHighlighter.highlight(firstCodeLine, onDarkWell: cardPalette.isDarkSurface)

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(category)
                    .font(.system(size: 11, weight: .semibold, design: style.typography.fontDesign))
                    .foregroundStyle(cardPalette.accent)
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Circle()
                        .fill(cardPalette.positive)
                        .frame(width: 5.5, height: 5.5)
                    Text("实时预览")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(cardPalette.mutedInk)
                }
            }

            EditorialInlineText(
                title,
                font: .system(size: 15.5, weight: .semibold, design: style.typography.fontDesign),
                color: cardPalette.ink,
                codePointSize: 13.5,
                lineSpacing: 1.5,
                lineLimit: 1,
                showCodeBackground: false,
                scalesWithEnvironment: false,
                inlineCodeInk: cardPalette.inlineCodeInk,
                inlineCodeBackground: cardPalette.inlineCodeBackground
            )

            Text(highlighted)
                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                .foregroundStyle(cardPalette.codeInk)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: max(5, style.cornerStyle.innerCornerRadius * 0.72), style: .continuous)
                        .fill(cardPalette.codeWell)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: max(5, style.cornerStyle.innerCornerRadius * 0.72), style: .continuous)
                        .strokeBorder(cardPalette.codeWellBorder, lineWidth: 0.6)
                )

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            FlashcardSurfaceBackdrop(
                style: style,
                cardPalette: cardPalette,
                isBackFace: false,
                isCompactPreview: true
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .environment(\.editorialPalette, cardPalette.asEditorialPalette)
    }

    private func miniPreviewBackFace(
        title: String,
        intuition: String,
        cardPalette: FlashcardResolvedPalette,
        radius: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(cardPalette.positive)
                    .frame(width: 6, height: 6)
                Text("答案与核心直觉")
                    .font(.system(size: 11, weight: .semibold, design: style.typography.fontDesign))
                    .foregroundStyle(cardPalette.positive)
                Spacer(minLength: 4)
                Text("背面")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(cardPalette.mutedInk)
            }

            EditorialInlineText(
                title,
                font: .system(size: 13.5, weight: .semibold, design: style.typography.fontDesign),
                color: cardPalette.ink,
                codePointSize: 12.5,
                lineSpacing: 1.5,
                lineLimit: 1,
                showCodeBackground: false,
                scalesWithEnvironment: false,
                inlineCodeInk: cardPalette.inlineCodeInk,
                inlineCodeBackground: cardPalette.inlineCodeBackground
            )

            HStack(alignment: .top, spacing: 0) {
                Rectangle()
                    .fill(cardPalette.accent)
                    .frame(width: 2)
                EditorialInlineText(
                    intuition,
                    font: .system(size: 11.5, weight: .regular, design: style.typography.fontDesign),
                    color: cardPalette.secondaryInk,
                    codePointSize: 11,
                    lineSpacing: 2.5,
                    lineLimit: 2,
                    scalesWithEnvironment: false,
                    inlineCodeInk: cardPalette.inlineCodeInk,
                    inlineCodeBackground: cardPalette.inlineCodeBackground
                )
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(cardPalette.accentTint)
            .clipShape(RoundedRectangle(cornerRadius: max(5, style.cornerStyle.innerCornerRadius * 0.72), style: .continuous))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            FlashcardSurfaceBackdrop(
                style: style,
                cardPalette: cardPalette,
                isBackFace: true,
                isCompactPreview: true
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .environment(\.editorialPalette, cardPalette.asEditorialPalette)
    }

    // MARK: 5 Curated Tactile Cardstock Presets

    private var presetSwatchStrip: some View {
        let presets = FlashcardSurfacePreset.allCases
        return HStack(spacing: 10) {
            ForEach(presets) { preset in
                presetSwatchCard(preset)
            }
        }
    }

    private func presetSwatchCard(_ preset: FlashcardSurfacePreset) -> some View {
        let isSelected = style.preset == preset
        let swatchPalette = preset.resolvedPalette(for: palette)

        return Button {
            var next = style
            next.preset = preset
            withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                store.updateFlashcardStyle(next)
            }
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        swatchPalette.surfaceGradientTop,
                                        swatchPalette.surfaceGradientBottom
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: 50)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.accent : swatchPalette.border,
                                        lineWidth: isSelected ? 2.2 : 0.9
                                    )
                            )
                            .shadow(
                                color: swatchPalette.shadowColor.opacity(isSelected ? 0.9 : 0.45),
                                radius: isSelected ? 6 : 3,
                                x: 0,
                                y: 2
                            )

                        VStack(spacing: 5) {
                            HStack(spacing: 3) {
                                Capsule()
                                    .fill(swatchPalette.accent)
                                    .frame(width: 14, height: 3)
                                Circle()
                                    .fill(swatchPalette.positive)
                                    .frame(width: 3.5, height: 3.5)
                            }
                            Text("λ")
                                .font(.system(size: 18, weight: .semibold, design: style.typography.fontDesign))
                                .foregroundStyle(swatchPalette.ink)
                            Capsule()
                                .fill(swatchPalette.mutedInk.opacity(0.45))
                                .frame(width: 24, height: 2)
                        }
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.accent)
                            .background(
                                Circle()
                                    .fill(palette.elevatedSurface)
                                    .padding(1.5)
                            )
                            .offset(x: 4, y: -4)
                    }
                }

                VStack(spacing: 1) {
                    Text(preset.displayName)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? palette.accent : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)

                    Text(preset.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("\(preset.displayName)，\(preset.subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: 3 Typography Personalities

    private var typographySelectorRow: some View {
        HStack(spacing: 8) {
            ForEach(FlashcardTypographyStyle.allCases) { item in
                let isSelected = style.typography == item
                Button {
                    var next = style
                    next.typography = item
                    withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                        store.updateFlashcardStyle(next)
                    }
                } label: {
                    VStack(spacing: 4) {
                        Text(item.sampleGlyph)
                            .font(.system(size: 17, weight: .semibold, design: item.fontDesign))
                            .foregroundStyle(isSelected ? palette.accent : palette.ink)

                        Text(item.shortName)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? palette.accentTint : palette.folio)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? palette.accent : palette.hairline,
                                lineWidth: isSelected ? 1.5 : 0.75
                            )
                    )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(item.displayName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    // MARK: 3 Corner Silhouettes

    private var cornerStyleSelectorRow: some View {
        HStack(spacing: 8) {
            ForEach(FlashcardCornerStyle.allCases) { corner in
                let isSelected = style.cornerStyle == corner
                let previewGlyphRadius: CGFloat = {
                    switch corner {
                    case .sculpted: return 7
                    case .classic: return 11
                    case .sharp: return 2.5
                    }
                }()

                Button {
                    var next = style
                    next.cornerStyle = corner
                    withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                        store.updateFlashcardStyle(next)
                    }
                } label: {
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: previewGlyphRadius, style: .continuous)
                            .strokeBorder(
                                isSelected ? palette.accent : palette.secondaryInk,
                                lineWidth: isSelected ? 2.0 : 1.4
                            )
                            .background(
                                RoundedRectangle(cornerRadius: previewGlyphRadius, style: .continuous)
                                    .fill(isSelected ? palette.accent.opacity(0.14) : palette.linen.opacity(0.7))
                            )
                            .frame(width: 26, height: 19)

                        Text(corner.shortName)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? palette.accentTint : palette.folio)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? palette.accent : palette.hairline,
                                lineWidth: isSelected ? 1.5 : 0.75
                            )
                    )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(corner.displayName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    // MARK: 4 Subtle Editorial Surface Motifs

    private var motifSelectorGrid: some View {
        let previewPalette = resolvedPalette
        return HStack(spacing: 10) {
            ForEach(FlashcardSurfaceMotif.allCases) { motif in
                let isSelected = style.motif == motif
                Button {
                    var next = style
                    next.motif = motif
                    withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                        store.updateFlashcardStyle(next)
                    }
                } label: {
                    VStack(spacing: 5) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(previewPalette.surface)
                            motifThumbnailPreview(motif: motif, cardPalette: previewPalette)
                        }
                        .frame(height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent : previewPalette.border,
                                    lineWidth: isSelected ? 1.6 : 0.75
                                )
                        )

                        Text(motif.displayName)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? palette.accentTint : palette.folio)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? palette.accent.opacity(0.65) : palette.hairline,
                                lineWidth: isSelected ? 1.1 : 0.75
                            )
                    )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(motif.displayName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private func motifThumbnailPreview(
        motif: FlashcardSurfaceMotif,
        cardPalette: FlashcardResolvedPalette
    ) -> some View {
        let lineTone = cardPalette.accent.opacity(cardPalette.isDarkSurface ? 0.55 : 0.42)
        switch motif {
        case .none:
            Text("—")
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(cardPalette.mutedInk.opacity(0.65))
        case .lambdaWatermark:
            Text("λ")
                .font(.system(size: 18, weight: .light, design: .serif))
                .foregroundStyle(lineTone)
        case .architecturalGrid:
            Canvas { context, size in
                let step: CGFloat = 9
                var path = Path()
                var x = step
                while x < size.width {
                    path.move(to: CGPoint(x: x, y: 3))
                    path.addLine(to: CGPoint(x: x, y: size.height - 3))
                    x += step
                }
                var y = step
                while y < size.height {
                    path.move(to: CGPoint(x: 3, y: y))
                    path.addLine(to: CGPoint(x: size.width - 3, y: y))
                    y += step
                }
                context.stroke(path, with: .color(lineTone.opacity(0.75)), lineWidth: 0.7)
            }
        case .cornerTicks:
            Canvas { context, size in
                let m: CGFloat = 5
                let arm: CGFloat = 5
                var path = Path()
                path.move(to: CGPoint(x: m, y: m + arm))
                path.addLine(to: CGPoint(x: m, y: m))
                path.addLine(to: CGPoint(x: m + arm, y: m))

                path.move(to: CGPoint(x: size.width - m - arm, y: m))
                path.addLine(to: CGPoint(x: size.width - m, y: m))
                path.addLine(to: CGPoint(x: size.width - m, y: m + arm))

                path.move(to: CGPoint(x: m, y: size.height - m - arm))
                path.addLine(to: CGPoint(x: m, y: size.height - m))
                path.addLine(to: CGPoint(x: m + arm, y: size.height - m))

                path.move(to: CGPoint(x: size.width - m - arm, y: size.height - m))
                path.addLine(to: CGPoint(x: size.width - m, y: size.height - m))
                path.addLine(to: CGPoint(x: size.width - m, y: size.height - m - arm))

                context.stroke(path, with: .color(lineTone), lineWidth: 1.2)
            }
        }
    }

    // MARK: Metal Refractive Sheen Toggle Row

    private var metalSheenToggleRow: some View {
        let binding = Binding<Bool>(
            get: { style.metalSheenEnabled },
            set: { enabled in
                var next = style
                next.metalSheenEnabled = enabled
                withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                    store.updateFlashcardStyle(next)
                }
            }
        )

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(palette.accentTint)
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accent)
            }
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Metal 折射光泽")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.ink)
                Text("翻转卡片时以 GPU 实时掠过柔和镜面光带")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Toggle("Metal 折射光泽", isOn: binding)
                .labelsHidden()
                .tint(palette.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
    }

    // MARK: Section Container Helper

    private func studioSection<Content: View>(
        title: String,
        trailingHint: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 8)
                Text(trailingHint)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            .padding(.horizontal, 2)

            content()
        }
    }
}

// MARK: - Layout-Stable Tactile Rating Button Style (>= 44pt, Zero Jitter)

private struct FlashcardRatingButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tint: Color
    let tintBg: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(configuration.isPressed ? tint.opacity(palette.isDark ? 0.28 : 0.18) : tintBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        palette.isHighContrast ? tint.opacity(0.6) : tint.opacity(configuration.isPressed ? 0.42 : 0.22),
                        lineWidth: palette.isHighContrast ? 1.25 : 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

// MARK: - Adaptive Syntax-Highlighted Code Well for Flashcards (Zero Copy Clutter)

private struct FlashcardCodeWell: View {
    let code: String
    let cardPalette: FlashcardResolvedPalette
    let cornerRadius: CGFloat

    @Environment(\.studioFontScale) private var fontScale

    var body: some View {
        let highlighted = HaskellSyntaxHighlighter.highlight(
            code,
            onDarkWell: cardPalette.isDarkSurface
        )
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        Text(highlighted)
            .font(EditorialFonts.scaledCode(13.5, scale: fontScale))
            .foregroundStyle(cardPalette.codeInk)
            .lineSpacing(4.5 * fontScale.codeScaleMultiplier)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(cardPalette.codeWell)
            )
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    cardPalette.codeWellBorder,
                    lineWidth: cardPalette.isHighContrast ? 1.0 : 0.65
                )
            )
            .draggable(code)
    }
}
