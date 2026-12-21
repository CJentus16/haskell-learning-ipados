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
        default: return palette.mutedInk.opacity(0.42)
        }
    }
}

// MARK: - GPU-Composited 3D Card Flip + Refractive Metal Sheen Modifier (iPadOS 17.0+)

private struct FlashcardFlipModifier: ViewModifier, Animatable {
    var angleDegrees: Double
    let isBack: Bool
    let cornerRadius: CGFloat
    let sheenIntensity: Double

    var animatableData: Double {
        get { angleDegrees }
        set { angleDegrees = newValue }
    }

    func body(content: Content) -> some View {
        let displayedAngle = isBack ? (angleDegrees - 180.0) : angleDegrees
        let isVisible = isBack ? (angleDegrees >= 90.0) : (angleDegrees < 90.0)
        // Drive the Metal refractive sheen smoothly across the card surface as the card rotates in 3D space.
        let progressRadians = (angleDegrees / 180.0) * .pi * 0.85
        let sheenAngle = isBack ? (2.68 - progressRadians * 0.92) : (0.42 + progressRadians)
        let flipBoost = sin((angleDegrees / 180.0) * .pi) * 0.35

        return content
            .overlay {
                SpectralSheenOverlay(
                    angle: sheenAngle,
                    intensity: sheenIntensity + flipBoost
                )
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
            .compositingGroup()
            .opacity(isVisible ? 1.0 : 0.0)
            .allowsHitTesting(isVisible)
            .rotation3DEffect(
                .degrees(displayedAngle),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.34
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

// MARK: - Flashcards Detail View (Zero-Occlusion Bounded Physical Card Stage)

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
    @State private var cardDragOffsetX: CGFloat = 0
    @State private var isHorizontalSwiping: Bool = false
    #if DEBUG
    @State private var didApplyDebugLaunchState: Bool = false
    @State private var pendingDebugFlipCardId: String? = nil
    #endif

    private static let cardCornerRadius: CGFloat = 22
    private static let stageMaxWidth: CGFloat = 680

    private var isWideCanvas: Bool {
        stageGeometry.isWideCanvas
    }

    /// Dynamically scales the bounded card height from measured viewport height and active `studioFontScale`
    /// so long backs (e.g. `fc-25` at `.large`) scroll cleanly INSIDE the card while strictly preserving
    /// 0px bottom-dock occlusion on every viewport size and orientation.
    private var resolvedMaxCardHeight: CGFloat {
        let ceiling: CGFloat = isWideCanvas ? 628 : 608
        let chromeReserve: CGFloat = fontScale == .large ? 242 : 222
        guard stageGeometry.stageHeight > 0 else {
            return isWideCanvas ? 548 : 528
        }
        let availableBudget = max(stageGeometry.stageHeight - chromeReserve, 310)
        return min(availableBudget, ceiling)
    }

    public init() {}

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
                // Full-height 3-zone flex VStack — pinned top/bottom chrome claim layout priority first,
                // guaranteeing ZERO overlap between card and bottom dock on every card & font scale.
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

                        // Zone 2: Flexible bounded physical card stage (front & back scroll strictly INSIDE the card!)
                        boundedPhysicalCardStage(for: card)
                            .frame(maxWidth: Self.stageMaxWidth, maxHeight: .infinity)
                            .padding(.horizontal, isWideCanvas ? 36 : 18)

                        // Zone 3: Dedicated, permanently visible, non-overlapping bottom dock (fixed intrinsic height)
                        bottomControlDock(for: card)
                            .frame(maxWidth: Self.stageMaxWidth)
                            .padding(.horizontal, isWideCanvas ? 36 : 18)
                            .padding(.top, 10)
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
        .onAppear {
            rebuildActiveDeck(ensureSelection: true)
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

    // MARK: - Zone 2: Bounded Physical Card Stage (100% Zero Overflow)

    private func boundedPhysicalCardStage(for card: FlashcardItem) -> some View {
        let maxCardHeight: CGFloat = resolvedMaxCardHeight
        let sheenBase: Double = palette.isDark ? 0.78 : 0.68

        return ZStack {
            // Subtle tactile stacked archival card depth peeking 6pt below
            if activeDeck.count > 1 {
                RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
                    .fill(palette.linen)
                    .overlay(
                        RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .padding(.horizontal, 14)
                    .offset(y: 7)
                    .accessibilityHidden(true)
            }

            Group {
                if reduceMotion {
                    ZStack {
                        if isFlipped {
                            cardBackFace(card)
                                .overlay {
                                    SpectralSheenOverlay(angle: 2.35, intensity: 0.22)
                                        .clipShape(RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous))
                                }
                                .transition(.opacity)
                        } else {
                            cardFrontFace(card)
                                .overlay {
                                    SpectralSheenOverlay(angle: 0.38, intensity: 0.22)
                                        .clipShape(RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous))
                                }
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.18), value: isFlipped)
                } else {
                    ZStack {
                        cardFrontFace(card)
                            .modifier(
                                FlashcardFlipModifier(
                                    angleDegrees: isFlipped ? 180.0 : 0.0,
                                    isBack: false,
                                    cornerRadius: Self.cardCornerRadius,
                                    sheenIntensity: sheenBase
                                )
                            )

                        cardBackFace(card)
                            .modifier(
                                FlashcardFlipModifier(
                                    angleDegrees: isFlipped ? 180.0 : 0.0,
                                    isBack: true,
                                    cornerRadius: Self.cardCornerRadius,
                                    sheenIntensity: sheenBase
                                )
                            )
                    }
                    .animation(EditorialMotion.flip, value: isFlipped)
                }
            }
            .id(card.id)
            .offset(x: cardDragOffsetX)
            .rotationEffect(.degrees(reduceMotion ? 0 : Double(cardDragOffsetX) / 52.0))
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 22, coordinateSpace: .local)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if !isHorizontalSwiping {
                        guard abs(dx) > abs(dy) * 1.35 else { return }
                        isHorizontalSwiping = true
                    }
                    let atStartEdge = currentIndex <= 0 && dx > 0
                    let atEndEdge = currentIndex >= activeDeck.count - 1 && dx < 0
                    let resistance: CGFloat = (atStartEdge || atEndEdge) ? 0.28 : 0.88
                    cardDragOffsetX = max(-180, min(180, dx * resistance))
                }
                .onEnded { value in
                    let wasHorizontal = isHorizontalSwiping
                    isHorizontalSwiping = false
                    guard wasHorizontal else {
                        if cardDragOffsetX != 0 {
                            withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                                cardDragOffsetX = 0
                            }
                        }
                        return
                    }

                    let dx = value.translation.width
                    let predictedDx = value.predictedEndTranslation.width
                    if (dx < -64 || predictedDx < -140) && currentIndex < activeDeck.count - 1 {
                        cardDragOffsetX = 0
                        moveCard(delta: 1)
                    } else if (dx > 64 || predictedDx > 140) && currentIndex > 0 {
                        cardDragOffsetX = 0
                        moveCard(delta: -1)
                    } else {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                            cardDragOffsetX = 0
                        }
                    }
                }
        )
        .frame(maxWidth: .infinity, maxHeight: maxCardHeight)
        .padding(.bottom, activeDeck.count > 1 ? 8 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    // MARK: Card Front Face (Internal Vertical ScrollView — Never Overflows)

    private func cardFrontFace(_ card: FlashcardItem) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0
        let padH: CGFloat = isWideCanvas ? 32 : 20

        return VStack(alignment: .leading, spacing: 0) {
            // Pinned card top index bar
            HStack(alignment: .center, spacing: 8) {
                Text(card.category)
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)

                Text("·")
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                Text(card.stageLabel)
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                masteryStatusTag(level: level)
            }
            .padding(.horizontal, padH)
            .padding(.top, isWideCanvas ? 24 : 18)
            .padding(.bottom, 14)

            HairlineDivider()
                .padding(.horizontal, padH)

            // Internally scrollable front body — even long front prompts & code never collide with the dock
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 18) {
                    EditorialInlineText(
                        card.frontTitle,
                        font: EditorialFonts.chapterTitle,
                        color: palette.ink,
                        codePointSize: 21,
                        lineSpacing: 5,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    EditorialInlineText(
                        card.frontPrompt,
                        font: EditorialFonts.leadProse,
                        color: palette.secondaryInk,
                        codePointSize: 16,
                        lineSpacing: 7
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    if let frontCode = card.frontCode,
                       !frontCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        FlashcardCodeWell(code: frontCode)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, padH)
                .padding(.vertical, isWideCanvas ? 26 : 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            HairlineDivider()
                .padding(.horizontal, padH)

            // Pinned quiet card footer (100% touch-first iPadOS — zero desktop keyboard hints)
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)

                Text("轻点卡片翻转查看解析")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text("正面 · 轻扫切卡")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, padH)
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .clipShape(RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
        )
        .contentShape(RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous))
        .onTapGesture {
            flipCard()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("概念卡片正面：\(card.frontTitle)。\(card.frontPrompt)")
        .accessibilityHint("轻点翻转卡片查看答案与直觉解析，左右轻扫切换卡片")
    }

    // MARK: Card Back Face (Internal Vertical ScrollView — 100% Zero Occlusion on Longest Cards!)

    private func cardBackFace(_ card: FlashcardItem) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0
        let padH: CGFloat = isWideCanvas ? 32 : 20

        return VStack(alignment: .leading, spacing: 0) {
            // Pinned compact answer header
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(palette.jade)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)

                Text("答案与核心直觉")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.jade)
                    .lineLimit(1)

                Spacer(minLength: 8)

                masteryStatusTag(level: level)
            }
            .padding(.horizontal, padH)
            .padding(.top, isWideCanvas ? 22 : 16)
            .padding(.bottom, 12)

            HairlineDivider()
                .padding(.horizontal, padH)

            // Internally scrollable back body — longest answer + multi-line code + intuition scrolls cleanly INSIDE the card!
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 16) {
                    EditorialInlineText(
                        card.frontTitle,
                        font: EditorialFonts.subheading,
                        color: palette.ink,
                        codePointSize: 16.5,
                        lineSpacing: 3,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    EditorialInlineText(
                        card.backAnswer,
                        font: EditorialFonts.bodyProse,
                        color: palette.ink,
                        codePointSize: 15,
                        lineSpacing: 7.5
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                    if let backCode = card.backCode,
                       !backCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        FlashcardCodeWell(code: backCode)
                    }

                    // Quiet Swiss-Japanese left-ruled intuition note
                    HStack(alignment: .top, spacing: 0) {
                        Rectangle()
                            .fill(palette.accent)
                            .frame(width: 2.5)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 5) {
                            Text("核心直觉")
                                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)

                            EditorialInlineText(
                                card.intuitionNote,
                                font: EditorialFonts.captionProse,
                                color: palette.secondaryInk,
                                codePointSize: 13.5,
                                lineSpacing: 5.5
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(palette.accentTint)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(.horizontal, padH)
                .padding(.top, 18)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            HairlineDivider()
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
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                .padding(.leading, -12)

                Spacer(minLength: 8)

                Text("背面 · 解析")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, padH)
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .clipShape(RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
                .strokeBorder(
                    palette.accent.opacity(palette.isHighContrast ? 0.65 : 0.28),
                    lineWidth: palette.isHighContrast ? 1.5 : 1.0
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("概念卡片背面解析：\(card.backAnswer)。核心直觉：\(card.intuitionNote)")
    }

    private func masteryStatusTag(level: Int) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(FlashcardDeckQuery.masteryColor(for: level, palette: palette))
                .frame(width: 6.5, height: 6.5)
                .accessibilityHidden(true)
            Text(FlashcardDeckQuery.masteryLabel(for: level))
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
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
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }

            // Always-visible touch navigation bar (`上一张` · `翻转查看答案` / `返回正面` · `下一张`)
            HStack(spacing: 12) {
                Button {
                    moveCard(delta: -1)
                } label: {
                    Label("上一张", systemImage: "chevron.left")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .disabled(currentIndex <= 0)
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
                .accessibilityLabel(isFlipped ? "返回卡片正面" : "翻转查看答案")

                Spacer(minLength: 6)

                Button {
                    moveCard(delta: 1)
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
                .disabled(currentIndex >= activeDeck.count - 1)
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
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(palette.jadeTint)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(palette.jade)
            }
            .frame(width: 72, height: 72)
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
            RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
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

    // MARK: - Actions & Deck Sync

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
        StudioHaptics.tap()
        if reduceMotion {
            isFlipped.toggle()
        } else {
            withAnimation(EditorialMotion.flip) {
                isFlipped.toggle()
            }
        }
    }

    private func moveCard(delta: Int) {
        let target = currentIndex + delta
        guard activeDeck.indices.contains(target) else { return }
        StudioHaptics.selection()
        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
            isFlipped = false
            isSessionCompleted = false
            store.selectedFlashcardId = activeDeck[target].id
        }
    }

    private func rateCurrentCard(_ card: FlashcardItem, level: Int) {
        let previousIndex = currentIndex
        let wasLast = previousIndex >= activeDeck.count - 1

        reviewedIdsInSession.insert(card.id)
        store.setFlashcardMastery(level, for: card.id)

        switch level {
        case 3:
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
            StudioHaptics.tap()
            sessionMasteredStreak = 0
            store.showHud(icon: "sparkles", message: "已标记熟悉", tone: .accent)
        default:
            StudioHaptics.selection()
            sessionMasteredStreak = 0
            store.showHud(icon: "arrow.clockwise", message: "已加入待巩固队列", tone: .neutral)
        }

        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
            isFlipped = false
        }

        let updatedDeck = FlashcardDeckQuery.filter(
            cards: allCards,
            chapterId: store.selectedFlashcardDeckChapterId,
            filterMode: store.flashcardFilterMode,
            mastery: store.flashcardMastery
        )
        activeDeck = updatedDeck

        if updatedDeck.isEmpty || wasLast {
            withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
                isSessionCompleted = true
            }
            store.triggerCelebration("完成本轮卡片复习")
        } else if store.flashcardFilterMode == .unmastered && level == 3 {
            let clamped = min(previousIndex, updatedDeck.count - 1)
            store.selectedFlashcardId = updatedDeck[clamped].id
        } else {
            let nextIdx = min(previousIndex + 1, updatedDeck.count - 1)
            store.selectedFlashcardId = updatedDeck[nextIdx].id
        }
    }

    private func resetSession() {
        StudioHaptics.tap()
        isFlipped = false
        reviewedIdsInSession.removeAll()
        sessionMasteredStreak = 0
        isSessionCompleted = false
        rebuildActiveDeck(ensureSelection: false)
        store.selectedFlashcardId = activeDeck.first?.id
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

// MARK: - Clean Adaptive Syntax-Highlighted Code Well for Flashcards (Zero Copy Clutter)

private struct FlashcardCodeWell: View {
    let code: String

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    var body: some View {
        let highlighted = HaskellSyntaxHighlighter.highlight(code, onDarkWell: palette.isDark)

        Text(highlighted)
            .font(EditorialFonts.scaledCode(13.5, scale: fontScale))
            .foregroundStyle(palette.codeInk)
            .lineSpacing(4.5 * fontScale.codeScaleMultiplier)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(palette.codeWell)
            )
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .draggable(code)
    }
}
