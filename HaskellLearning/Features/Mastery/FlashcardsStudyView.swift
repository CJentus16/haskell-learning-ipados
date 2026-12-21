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

// MARK: - Deterministic Cached Flashcard Back Readability Parser (Separates Type Signatures from Editorial Prose)

private struct FlashcardSignatureEntry: Identifiable, Hashable, Sendable {
    let id: Int
    let signature: String
    let note: String?
}

private struct FlashcardAnswerSections: Hashable, Sendable {
    let signatures: [FlashcardSignatureEntry]
    let proseParagraphs: [String]
}

private enum FlashcardAnswerParser {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var entries: [String: FlashcardAnswerSections] = [:]
    }

    private static let cache = CacheBox()
    private static let maxEntries = 128

    static func parse(_ rawText: String) -> FlashcardAnswerSections {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return FlashcardAnswerSections(signatures: [], proseParagraphs: [])
        }

        cache.lock.lock()
        if let hit = cache.entries[trimmed] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = buildSections(from: trimmed)

        cache.lock.lock()
        if cache.entries.count >= maxEntries {
            cache.entries.removeAll(keepingCapacity: true)
        }
        cache.entries[trimmed] = parsed
        cache.lock.unlock()

        return parsed
    }

    private static func buildSections(from text: String) -> FlashcardAnswerSections {
        // 1. Check standalone leading newline-separated signature lines (e.g. multi-line declarations)
        let rawLines = text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        if rawLines.count > 1 {
            var leadingSignatures: [FlashcardSignatureEntry] = []
            var consumedCount = 0
            for line in rawLines {
                guard !line.isEmpty else {
                    if !leadingSignatures.isEmpty {
                        consumedCount += 1
                    }
                    continue
                }
                if let entry = parseSignatureClause(line, id: leadingSignatures.count, allowTrailingProse: false) {
                    leadingSignatures.append(entry)
                    consumedCount += 1
                } else {
                    break
                }
            }
            if !leadingSignatures.isEmpty {
                let remaining = rawLines
                    .dropFirst(consumedCount)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                return FlashcardAnswerSections(
                    signatures: leadingSignatures,
                    proseParagraphs: remaining
                )
            }
        }

        // 2. Check leading sentence up to the first full-width period `。` for semicolon-separated
        //    Haskell type signatures (handles both ASCII `;` and full-width `；`, e.g. fc-25, fc-27, fc-28, fc-14, fc-24, fc-03, fc-07, fc-13, fc-34).
        let leadingSentence: String
        let remainingAfterLead: String
        if let periodIndex = text.firstIndex(of: "。") {
            leadingSentence = String(text[..<periodIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            remainingAfterLead = String(text[text.index(after: periodIndex)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            leadingSentence = text
            remainingAfterLead = ""
        }

        let clauses = splitSemicolonClauses(leadingSentence)
        if !clauses.isEmpty {
            var extracted: [FlashcardSignatureEntry] = []
            var allMatched = true
            for (idx, clause) in clauses.enumerated() {
                if let entry = parseSignatureClause(clause, id: idx, allowTrailingProse: true) {
                    extracted.append(entry)
                } else {
                    allMatched = false
                    break
                }
            }

            if allMatched && !extracted.isEmpty {
                let proseParagraphs = splitParagraphs(remainingAfterLead)
                return FlashcardAnswerSections(
                    signatures: extracted,
                    proseParagraphs: proseParagraphs
                )
            }
        }

        // 3. Default pure editorial prose (preserving explicit paragraph / bullet line breaks like fc-54)
        return FlashcardAnswerSections(
            signatures: [],
            proseParagraphs: splitParagraphs(text)
        )
    }

    private static func splitParagraphs(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        return text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func splitSemicolonClauses(_ sentence: String) -> [String] {
        var result: [String] = []
        var current = ""
        var parenDepth = 0

        for ch in sentence {
            if ch == "(" || ch == "（" {
                parenDepth += 1
                current.append(ch)
            } else if ch == ")" || ch == "）" {
                parenDepth = max(0, parenDepth - 1)
                current.append(ch)
            } else if parenDepth == 0 && (ch == ";" || ch == "；") {
                let piece = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !piece.isEmpty {
                    result.append(piece)
                }
                current.removeAll(keepingCapacity: true)
            } else {
                current.append(ch)
            }
        }

        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty {
            result.append(tail)
        }
        return result
    }

    private static func parseSignatureClause(
        _ clause: String,
        id: Int,
        allowTrailingProse: Bool
    ) -> FlashcardSignatureEntry? {
        guard let colonRange = clause.range(of: "::") else { return nil }

        let lhs = clause[..<colonRange.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lhs.isEmpty, lhs.count <= 28 else { return nil }
        guard !containsCJKOrFullWidthPunctuation(lhs) else { return nil }
        // Guard against prose sentences before `::` (e.g. "A 展开为 ..." or "GHC 会为...")
        let lhsWords = lhs.split(whereSeparator: { $0.isWhitespace })
        guard lhsWords.count <= 2 else { return nil }

        let rhsRaw = String(clause[colonRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rhsRaw.isEmpty else { return nil }

        // Split RHS at the first CJK scalar or full-width opening punctuation so pure Haskell type stays razor-clean.
        if let splitIdx = firstNonSignatureIndex(in: rhsRaw) {
            let typePart = String(rhsRaw[..<splitIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            let noteRaw = String(rhsRaw[splitIdx...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !typePart.isEmpty else { return nil }

            let cleanedNote = cleanClauseNote(noteRaw)
            if !allowTrailingProse && cleanedNote != nil {
                return nil
            }
            return FlashcardSignatureEntry(
                id: id,
                signature: "\(lhs) :: \(typePart)",
                note: cleanedNote
            )
        } else {
            return FlashcardSignatureEntry(
                id: id,
                signature: "\(lhs) :: \(rhsRaw)",
                note: nil
            )
        }
    }

    private static func containsCJKOrFullWidthPunctuation(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            if isCJKOrFullWidthBreak(scalar) {
                return true
            }
        }
        return false
    }

    private static func firstNonSignatureIndex(in text: String) -> String.Index? {
        var idx = text.startIndex
        while idx < text.endIndex {
            let ch = text[idx]
            if ch.unicodeScalars.contains(where: isCJKOrFullWidthBreak) {
                return idx
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private static func isCJKOrFullWidthBreak(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        if v >= 0x2E80 && v <= 0x9FFF { return true }
        if v >= 0xF900 && v <= 0xFAFF { return true }
        if v >= 0xFF00 && v <= 0xFFEF { return true }
        return false
    }

    private static func cleanClauseNote(_ raw: String) -> String? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Unwrap a single clean parenthetical annotation like `（即 traverse id）` -> `即 traverse id`
        if trimmed.hasPrefix("（") && trimmed.hasSuffix("）") {
            var depth = 0
            var wrapsEntireString = true
            for (offset, ch) in trimmed.enumerated() {
                if ch == "（" {
                    depth += 1
                } else if ch == "）" {
                    depth -= 1
                    if depth == 0 && offset < trimmed.count - 1 {
                        wrapsEntireString = false
                        break
                    }
                }
            }
            if wrapsEntireString {
                trimmed = String(trimmed.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        while trimmed.hasPrefix("，") || trimmed.hasPrefix(",") {
            trimmed = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - Pure Matte Weighted 3D Book-Flip Modifier (Zero Glare, Zero Refraction)

private struct FlashcardFlipModifier: ViewModifier, Animatable {
    var angleDegrees: Double
    let isBack: Bool
    let shadowColor: Color
    let shadowMultiplier: CGFloat

    var animatableData: Double {
        get { angleDegrees }
        set { angleDegrees = newValue }
    }

    func body(content: Content) -> some View {
        let safeAngle = angleDegrees.isFinite ? angleDegrees : 0.0
        let safeMultiplier = shadowMultiplier.isFinite ? min(max(Double(shadowMultiplier), 0.0), 2.0) : 1.0
        let clamped = min(max(safeAngle, 0.0), 180.0)
        let displayedAngle = isBack ? (clamped - 180.0) : clamped
        let isVisible = isBack ? (clamped >= 90.0) : (clamped < 90.0)

        let progress = clamped / 180.0
        let sinMid = sin(progress * .pi)

        // Realistic physical midpoint depth tuck + gentle elevation off the stacked deck
        let depthScale = 1.0 - 0.045 * sinMid
        let liftOffsetY = -10.0 * sinMid * safeMultiplier
        let shadowRadius = (14.0 + 10.0 * sinMid) * safeMultiplier
        let shadowY = (6.0 + 8.0 * sinMid) * safeMultiplier
        let shadowAlpha = min(1.0, max(0.0, 0.85 + 0.15 * sinMid))

        return content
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
                color: isVisible ? shadowColor.opacity(shadowAlpha) : .clear,
                radius: shadowRadius,
                x: 0,
                y: shadowY
            )
    }
}

// MARK: - Pure Matte Physical Card Surface Shell (Tactile Cardstock + Top Hairline Rim, Zero Glare)

private struct FlashcardSurfaceBackdrop: View {
    let preset: FlashcardSurfacePreset
    let cardPalette: FlashcardResolvedPalette
    let isBackFace: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: preset.cornerRadius, style: .continuous)

        ZStack {
            LinearGradient(
                colors: [
                    cardPalette.surfaceGradientTop,
                    cardPalette.surfaceGradientBottom
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Delicate matte cardstock top hairline rim (zero glare, zero refraction)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var searchText: String = ""
    @State private var segmentedFilterMode: FlashcardFilterMode = .all
    @State private var groupedCards: [FlashcardChapterGroup] = []
    @State private var hasComputedGroups: Bool = false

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

    /// Derived deterministically from `allCards` (~64 items, < 0.05ms) so `StudioSidebarFilterStrip`
    /// is mounted stably on Frame 0 instead of popping into List Section 0 during `onAppear`.
    private var chapterDeckOptions: [StudioSidebarFilterOption] {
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
        return options
    }

    /// Syncs `segmentedFilterMode` (whose `StudioSlidingSegmentedControl` thumb glides at 120fps)
    /// with `store.flashcardFilterMode` inside a non-animated transaction so List sections update
    /// cleanly without animated UICollectionView structural-diff crashes on real iPadOS.
    private func commitFilterModeChange(_ newValue: FlashcardFilterMode) {
        guard store.flashcardFilterMode != newValue else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            store.flashcardFilterMode = newValue
        }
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
                let targetChapter = (newValue == "ALL") ? nil : Int(newValue)
                guard store.selectedFlashcardDeckChapterId != targetChapter else { return }
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) {
                    store.selectedFlashcardDeckChapterId = targetChapter
                }
            }
        )
    }

    private var displayedGroups: [FlashcardChapterGroup] {
        if hasComputedGroups {
            return groupedCards
        }
        return buildGroupedCards(
            chapterId: store.selectedFlashcardDeckChapterId,
            filterMode: store.flashcardFilterMode,
            searchQuery: searchText
        )
    }

    private var activeCardId: String? {
        store.selectedFlashcardId ?? displayedGroups.first?.cards.first?.id
    }

    private var filterTaskKey: String {
        "\(searchText)|\(store.selectedFlashcardDeckChapterId ?? -1)|\(store.flashcardFilterMode.rawValue)|\(allCards.count)|\(store.masteredFlashcardCount)"
    }

    public var body: some View {
        let deckOptions = chapterDeckOptions
        let groupsToRender = displayedGroups

        List {
            Section {
                StudioSidebarHeader(
                    subtitle: "已掌握 \(masteredTotalCount) / \(allCards.count) 张核心概念",
                    progress: masteryFraction,
                    controls: {
                        VStack(alignment: .leading, spacing: 8) {
                            StudioSlidingSegmentedControl(
                                options: FlashcardFilterMode.allCases,
                                selection: $segmentedFilterMode,
                                style: .fullWidth,
                                accessibilityTitle: "掌握状态",
                                title: { $0.title }
                            )

                            if deckOptions.count > 1 {
                                StudioSidebarFilterStrip(
                                    options: deckOptions,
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

            if groupsToRender.isEmpty {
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
                ForEach(groupsToRender) { group in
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
            if segmentedFilterMode != store.flashcardFilterMode {
                segmentedFilterMode = store.flashcardFilterMode
            }
        }
        .onChange(of: segmentedFilterMode) { _, newValue in
            commitFilterModeChange(newValue)
        }
        .onChange(of: store.flashcardFilterMode) { _, newValue in
            guard segmentedFilterMode != newValue else { return }
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                segmentedFilterMode = newValue
            }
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

    private func buildGroupedCards(
        chapterId: Int?,
        filterMode: FlashcardFilterMode,
        searchQuery: String
    ) -> [FlashcardChapterGroup] {
        let matched = FlashcardDeckQuery.filter(
            cards: allCards,
            chapterId: chapterId,
            filterMode: filterMode,
            mastery: store.flashcardMastery,
            searchQuery: searchQuery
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

        return chapterOrder.map { chId in
            let chTitle = repository.chapter(id: chId)?.title ?? "第 \(String(format: "%02d", chId)) 章"
            return FlashcardChapterGroup(
                chapterId: chId,
                title: "第 \(String(format: "%02d", chId)) 章 · \(chTitle)",
                cards: buckets[chId] ?? []
            )
        }
    }

    private func rebuildGroupedCards(autoSelectIfMissing: Bool) {
        let groups = buildGroupedCards(
            chapterId: store.selectedFlashcardDeckChapterId,
            filterMode: store.flashcardFilterMode,
            searchQuery: searchText
        )
        groupedCards = groups
        hasComputedGroups = true

        if autoSelectIfMissing {
            let matched = groups.flatMap(\.cards)
            if let current = store.selectedFlashcardId, matched.contains(where: { $0.id == current }) {
                return
            }
            #if DEBUG
            if let debugIdx = store.debugFlashcardIndex, matched.indices.contains(debugIdx) {
                let targetId = matched[debugIdx].id
                if store.selectedFlashcardId != targetId {
                    store.selectedFlashcardId = targetId
                }
                return
            }
            #endif
            if let first = matched.first, store.selectedFlashcardId != first.id {
                store.selectedFlashcardId = first.id
            }
        }
    }
}

// MARK: - Flashcards Detail View (Pure Matte 3D Physical Deck + Minimal 4-Preset Popover + Zero Glare + 0px Occlusion)

public struct FlashcardsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var activeDeck: [FlashcardItem] = []
    @State private var hasInitializedDeck: Bool = false
    @State private var isFlipped: Bool = false
    @State private var reviewedIdsInSession: Set<String> = []
    @State private var sessionMasteredStreak: Int = 0
    @State private var isSessionCompleted: Bool = false
    @State private var isWideCanvas: Bool = true

    // Physical drag-to-swipe & 3D deck choreography state
    @State private var cardDragOffsetX: CGFloat = 0
    @State private var cardLaunchOffsetY: CGFloat = 0
    @State private var incomingSettleScale: CGFloat = 1.0
    @State private var incomingSettleOffsetY: CGFloat = 0
    @State private var isHorizontalSwiping: Bool = false
    @State private var isAdvancingLaunch: Bool = false
    @State private var didCrossSwipeThreshold: Bool = false
    @State private var isTransitioningCard: Bool = false
    @State private var outgoingCardOpacity: Double = 1.0
    @State private var ratingPulseTone: Color? = nil
    @State private var ratingPulseScale: CGFloat = 1.0
    @State private var ratingIconBounce: [Int: Int] = [:]
    @State private var cardTransitionTask: Task<Void, Never>? = nil

    // Whisper-clean 4-preset card popover state
    @State private var isCardPresetPopoverPresented: Bool = false

    #if DEBUG
    @State private var didApplyDebugLaunchState: Bool = false
    @State private var pendingDebugFlipCardId: String? = nil
    #endif

    private static let stageMaxWidth: CGFloat = 688
    private static let swipeCommitThreshold: CGFloat = 96

    public init() {}

    private var activePreset: FlashcardSurfacePreset {
        store.flashcardPreset
    }

    private var cardPalette: FlashcardResolvedPalette {
        activePreset.resolvedPalette(for: palette)
    }

    private var cardCornerRadius: CGFloat {
        activePreset.cornerRadius
    }

    private var presetPaletteSymbolName: String {
        if #available(iOS 18.0, *) {
            return "swatchpalette"
        }
        return "paintpalette"
    }

    private var effectiveDeck: [FlashcardItem] {
        if hasInitializedDeck {
            return activeDeck
        }
        return FlashcardDeckQuery.filter(
            cards: allCards,
            chapterId: store.selectedFlashcardDeckChapterId,
            filterMode: store.flashcardFilterMode,
            mastery: store.flashcardMastery
        )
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
        let deck = effectiveDeck
        guard !deck.isEmpty else { return 0 }
        if let selectedId = store.selectedFlashcardId,
           let idx = deck.firstIndex(where: { $0.id == selectedId }) {
            return idx
        }
        return 0
    }

    private var currentCard: FlashcardItem? {
        let deck = effectiveDeck
        let idx = currentIndex
        guard deck.indices.contains(idx) else { return nil }
        return deck[idx]
    }

    private var remainingAheadCount: Int {
        max(0, effectiveDeck.count - 1 - currentIndex)
    }

    private var deckPeekBottomReserve: CGFloat {
        if remainingAheadCount >= 2 { return 28 }
        if remainingAheadCount == 1 { return 16 }
        return 4
    }

    /// Mathematically bounds the active card height directly from Zone 2's live `GeometryReader` budget
    /// without mutating `@State` (0% layout recursion risk, 0px bottom-dock occlusion on every preset & font scale).
    private func resolvedCardHeight(for availableZone2Height: CGFloat) -> CGFloat {
        let ceiling: CGFloat = isWideCanvas ? 584 : 556
        let breathing: CGFloat = 14
        let safeHeight = availableZone2Height.isFinite ? max(availableZone2Height, 0) : 0
        guard safeHeight > 40 else {
            return isWideCanvas ? 480 : 440
        }
        let strictBudget = max(safeHeight - deckPeekBottomReserve - breathing, 120)
        return min(strictBudget, ceiling)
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

                    if effectiveDeck.isEmpty {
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

                        // Zone 2: Flexible bounded matte 3D physical card deck stage
                        // Pure non-mutating GeometryReader prevents any @State geometry feedback loop.
                        GeometryReader { zone2Geo in
                            boundedPhysicalCardStage(
                                for: card,
                                cardHeight: resolvedCardHeight(for: zone2Geo.size.height)
                            )
                            .frame(width: max(zone2Geo.size.width, 1), height: max(zone2Geo.size.height, 1), alignment: .center)
                        }
                        .frame(maxWidth: Self.stageMaxWidth, maxHeight: .infinity)
                        .padding(.horizontal, isWideCanvas ? 36 : 18)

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
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width.isFinite && proxy.size.width >= 660
        } action: { nextIsWide in
            if isWideCanvas != nextIsWide {
                isWideCanvas = nextIsWide
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    StudioHaptics.tap()
                    isCardPresetPopoverPresented.toggle()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: presetPaletteSymbolName)
                            .font(.subheadline.weight(.medium))
                            .symbolEffect(.bounce, value: activePreset)
                            .symbolEffectsRemoved(reduceMotion)
                        if isWideCanvas {
                            Text("卡片风格")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                }
                .hoverEffect(.highlight)
                .accessibilityLabel("卡片风格")
                .accessibilityValue(activePreset.displayName)
                .accessibilityHint("切换四款精选哑光卡片主题风格")
                .popover(isPresented: $isCardPresetPopoverPresented, arrowEdge: .top) {
                    FlashcardPresetPopover()
                        .environment(store)
                        .environment(\.editorialPalette, palette)
                        .environment(\.studioFontScale, fontScale)
                        .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                        .presentationCompactAdaptation(.popover)
                }
            }

            if !reviewedIdsInSession.isEmpty || isSessionCompleted {
                ToolbarItem(placement: .topBarTrailing) {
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
                EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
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
            isCardPresetPopoverPresented = true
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
                        .animation(EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion), value: currentIndex)

                    Text("/ \(String(format: "%02d", effectiveDeck.count))")
                        .font(EditorialFonts.scaledCode(13, weight: .regular, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                        .contentTransition(.numericText())
                        .animation(EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion), value: effectiveDeck.count)

                    Text("·")
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)

                    Text(deckScopeLabel)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                            value: deckScopeLabel
                        )

                    if sessionMasteredStreak >= 2 {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .symbolEffect(.bounce.up, value: sessionMasteredStreak)
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                            Text("\(sessionMasteredStreak) 连胜")
                                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                                .contentTransition(.numericText())
                        }
                        .foregroundStyle(palette.jade)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(palette.jadeTint, in: Capsule())
                        .fixedSize(horizontal: true, vertical: false)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.85).combined(with: .opacity))
                    }
                }
                .animation(EditorialMotion.resolve(EditorialMotion.hudPop, reduceMotion: reduceMotion), value: sessionMasteredStreak)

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
        let deck = effectiveDeck
        let count = deck.count
        guard count > 0 else { return (0, [], nil) }
        let maxDots = 12
        let windowSize = min(count, maxDots)
        let start = max(0, min(currentIndex - (windowSize / 2), count - windowSize))
        var completed: Set<Int> = []
        for offset in 0..<windowSize {
            let deckIdx = start + offset
            guard deck.indices.contains(deckIdx) else { continue }
            let cardId = deck[deckIdx].id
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

    // MARK: - Zone 2: Bounded Pure-Matte 3D Stacked Physical Deck Stage (Zero Overflow, Zero Glare)

    private func boundedPhysicalCardStage(for card: FlashcardItem, cardHeight: CGFloat) -> some View {
        let deckCount = effectiveDeck.count
        let resolvedPalette = cardPalette
        let preset = activePreset
        let radius = preset.cornerRadius
        let dragProgress = min(abs(cardDragOffsetX) / 110.0, 1.0)
        let forwardDragProgress = max(0.0, min(-cardDragOffsetX / 110.0, 1.0))
        let canSwipeLeft = currentIndex < deckCount - 1
        let canSwipeRight = currentIndex > 0
        // Peeking deck underneath only rises when advancing forward (left swipe or any rating launch)
        let effectiveDeckRise: CGFloat = reduceMotion ? 0 : (isAdvancingLaunch ? dragProgress : forwardDragProgress)

        // Depth-2 card (2nd upcoming): smoothly rises from (scale 0.91, offsetY 24) -> (0.955, 12)
        let depth2Scale: CGFloat = 0.91 + 0.045 * effectiveDeckRise
        let depth2OffsetY: CGFloat = 24.0 - 12.0 * effectiveDeckRise

        // Depth-1 card (next upcoming): smoothly rises from (scale 0.955, offsetY 12) -> (1.0, 0)
        let depth1Scale: CGFloat = 0.955 + 0.045 * effectiveDeckRise
        let depth1OffsetY: CGFloat = 12.0 - 12.0 * effectiveDeckRise

        // Active card continuous physics
        let dragTiltZ: Double = reduceMotion ? 0 : Double(cardDragOffsetX) / 28.0
        let dragTiltY: Double = reduceMotion ? 0 : Double(cardDragOffsetX) / 24.0
        let dragArcY: CGFloat = reduceMotion ? 0 : (-min(abs(cardDragOffsetX) * 0.045, 7.0) + cardLaunchOffsetY + incomingSettleOffsetY)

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

            // Stacked Card Depth 1 (next upcoming card — rises dynamically as user drags)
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

            // Active Interactive Pure-Matte 3D Physical Card
            Group {
                if reduceMotion {
                    ZStack {
                        if isFlipped {
                            cardBackFace(card, preset: preset, cardPalette: resolvedPalette)
                                .transition(.opacity)
                        } else {
                            cardFrontFace(card, preset: preset, cardPalette: resolvedPalette)
                                .transition(.opacity)
                        }
                    }
                    .shadow(color: resolvedPalette.shadowColor, radius: 14, x: 0, y: 6)
                    .animation(.easeInOut(duration: 0.18), value: isFlipped)
                } else {
                    ZStack {
                        cardFrontFace(card, preset: preset, cardPalette: resolvedPalette)
                            .modifier(
                                FlashcardFlipModifier(
                                    angleDegrees: isFlipped ? 180.0 : 0.0,
                                    isBack: false,
                                    shadowColor: resolvedPalette.shadowColor,
                                    shadowMultiplier: 1.0
                                )
                            )

                        cardBackFace(card, preset: preset, cardPalette: resolvedPalette)
                            .modifier(
                                FlashcardFlipModifier(
                                    angleDegrees: isFlipped ? 180.0 : 0.0,
                                    isBack: true,
                                    shadowColor: resolvedPalette.shadowColor,
                                    shadowMultiplier: 1.0
                                )
                            )
                    }
                    .animation(EditorialMotion.cardFlip, value: isFlipped)
                }
            }
            .id(card.id)
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: activePreset
            )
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
            .scaleEffect(ratingPulseScale * incomingSettleScale)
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
                    let atEndEdge = currentIndex >= effectiveDeck.count - 1 && dx < 0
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
                            EditorialMotion.perform(EditorialMotion.deckPromote, reduceMotion: reduceMotion) {
                                cardDragOffsetX = 0
                            }
                        }
                        return
                    }

                    let predictedDx = value.predictedEndTranslation.width
                    if (cardDragOffsetX <= -Self.swipeCommitThreshold || predictedDx < -180)
                        && currentIndex < effectiveDeck.count - 1 {
                        moveCardAnimated(delta: 1, fromSwipe: true)
                    } else if (cardDragOffsetX >= Self.swipeCommitThreshold || predictedDx > 180)
                        && currentIndex > 0 {
                        moveCardAnimated(delta: -1, fromSwipe: true)
                    } else {
                        EditorialMotion.perform(EditorialMotion.deckPromote, reduceMotion: reduceMotion) {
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
                    .symbolEffect(.bounce.up, value: committed)
                    .symbolEffectsRemoved(reduceMotion)
            }
            Text(title)
                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
            if !leadingIcon {
                Image(systemName: systemImage)
                    .font(.caption.weight(.bold))
                    .symbolEffect(.bounce.up, value: committed)
                    .symbolEffectsRemoved(reduceMotion)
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
        .animation(EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion), value: committed)
    }

    // MARK: Card Front Face (Internal Vertical ScrollView — Never Overflows)

    private func cardFrontFace(
        _ card: FlashcardItem,
        preset: FlashcardSurfacePreset,
        cardPalette: FlashcardResolvedPalette
    ) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0
        let padH: CGFloat = isWideCanvas ? 32 : 20
        let innerRadius = preset.innerCornerRadius
        let outerRadius = preset.cornerRadius

        return VStack(alignment: .leading, spacing: 0) {
            // Pinned card top index bar
            HStack(alignment: .center, spacing: 8) {
                Text(card.category)
                    .font(preset.metaFont(scale: fontScale, weight: .semibold))
                    .foregroundStyle(cardPalette.accent)
                    .lineLimit(1)

                Text("·")
                    .foregroundStyle(cardPalette.mutedInk)
                    .accessibilityHidden(true)

                Text(card.stageLabel)
                    .font(preset.metaFont(scale: fontScale, weight: .regular))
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
                        font: preset.titleFont(scale: fontScale),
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
                        font: preset.leadFont(scale: fontScale),
                        color: cardPalette.secondaryInk,
                        codePointSize: 15.5,
                        lineSpacing: 7.5,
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
                    .font(preset.metaFont(scale: fontScale, weight: .regular))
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
                preset: preset,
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

    // MARK: Card Back Face (Structured Signatures + Airy Prose — 100% Scannable & 0px Dock Occlusion!)

    private func cardBackFace(
        _ card: FlashcardItem,
        preset: FlashcardSurfacePreset,
        cardPalette: FlashcardResolvedPalette
    ) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0
        let padH: CGFloat = isWideCanvas ? 32 : 20
        let innerRadius = preset.innerCornerRadius
        let outerRadius = preset.cornerRadius
        let sections = FlashcardAnswerParser.parse(card.backAnswer)

        return VStack(alignment: .leading, spacing: 0) {
            // Pinned compact answer header (calm monochrome structural label; reserves Sage strictly for mastery)
            HStack(alignment: .center, spacing: 8) {
                Capsule(style: .continuous)
                    .fill(cardPalette.accent.opacity(0.85))
                    .frame(width: 2.5, height: 11)
                    .accessibilityHidden(true)

                Text("答案与解析")
                    .font(preset.metaFont(scale: fontScale, weight: .semibold))
                    .foregroundStyle(cardPalette.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                masteryStatusTag(level: level, cardPalette: cardPalette)
            }
            .padding(.horizontal, padH)
            .padding(.top, isWideCanvas ? 20 : 16)
            .padding(.bottom, 12)

            HairlineDivider(color: cardPalette.hairline)
                .padding(.horizontal, padH)

            // Internally scrollable back body — cleanly separates leading Haskell signatures from airy Chinese prose!
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 15) {
                    EditorialInlineText(
                        card.frontTitle,
                        font: preset.backTitleFont(scale: fontScale),
                        color: cardPalette.ink,
                        codePointSize: 16.5,
                        lineSpacing: 3.5,
                        showCodeBackground: false,
                        inlineCodeInk: cardPalette.inlineCodeInk,
                        inlineCodeBackground: cardPalette.inlineCodeBackground
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    // 1. Unified hairline-ruled declaration plate for leading Haskell type signatures (when present)
                    if !sections.signatures.isEmpty {
                        FlashcardSignaturePlate(
                            entries: sections.signatures,
                            cardPalette: cardPalette,
                            cornerRadius: max(10, innerRadius - 1)
                        )
                    }

                    // 2. Airy, comfortable Chinese editorial prose (supports clean hanging-indent bullets like fc-54)
                    if !sections.proseParagraphs.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(sections.proseParagraphs.enumerated()), id: \.offset) { _, paragraph in
                                flashcardProseRow(
                                    paragraph,
                                    preset: preset,
                                    cardPalette: cardPalette
                                )
                            }
                        }
                    }

                    // 3. Example code block (if present)
                    if let backCode = card.backCode,
                       !backCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        FlashcardCodeWell(
                            code: backCode,
                            cardPalette: cardPalette,
                            cornerRadius: innerRadius
                        )
                    }

                    // 4. Quiet Swiss-Japanese left-ruled intuition note
                    HStack(alignment: .top, spacing: 0) {
                        Rectangle()
                            .fill(cardPalette.accent)
                            .frame(width: 2.5)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 5) {
                            Text("核心直觉")
                                .font(preset.metaFont(scale: fontScale, weight: .semibold))
                                .foregroundStyle(cardPalette.accent)

                            EditorialInlineText(
                                card.intuitionNote,
                                font: preset.captionFont(scale: fontScale),
                                color: cardPalette.ink.opacity(cardPalette.isDarkSurface ? 0.88 : 0.84),
                                codePointSize: 13.5,
                                lineSpacing: 6.2,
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
                    .overlay(
                        RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                            .strokeBorder(cardPalette.hairline, lineWidth: cardPalette.isHighContrast ? 0.9 : 0.5)
                    )
                }
                .padding(.horizontal, padH)
                .padding(.top, 16)
                .padding(.bottom, 22)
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
                preset: preset,
                cardPalette: cardPalette,
                isBackFace: true
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .environment(\.editorialPalette, cardPalette.asEditorialPalette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("概念卡片背面解析：\(card.backAnswer)。核心直觉：\(card.intuitionNote)")
    }

    @ViewBuilder
    private func flashcardProseRow(
        _ paragraph: String,
        preset: FlashcardSurfacePreset,
        cardPalette: FlashcardResolvedPalette
    ) -> some View {
        let strippedBullet: String? = {
            if paragraph.hasPrefix("• ") {
                return String(paragraph.dropFirst(2))
            }
            if paragraph.hasPrefix("- ") {
                return String(paragraph.dropFirst(2))
            }
            return nil
        }()

        if let bulletBody = strippedBullet {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(cardPalette.accent.opacity(0.75))
                    .frame(width: 5, height: 5)
                    .padding(.top, 9 * fontScale.scaleMultiplier)
                    .accessibilityHidden(true)

                EditorialInlineText(
                    bulletBody,
                    font: preset.bodyFont(scale: fontScale),
                    color: cardPalette.ink,
                    codePointSize: 14.5,
                    lineSpacing: 8.0,
                    inlineCodeInk: cardPalette.inlineCodeInk,
                    inlineCodeBackground: cardPalette.inlineCodeBackground
                )
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            }
        } else {
            EditorialInlineText(
                paragraph,
                font: preset.bodyFont(scale: fontScale),
                color: cardPalette.ink,
                codePointSize: 14.5,
                lineSpacing: 8.5,
                inlineCodeInk: cardPalette.inlineCodeInk,
                inlineCodeBackground: cardPalette.inlineCodeBackground
            )
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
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
                .contentTransition(.numericText())
        }
        .animation(EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion), value: level)
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Zone 3: Permanently Visible, Non-Overlapping Bottom Control Dock

    private func bottomControlDock(for card: FlashcardItem) -> some View {
        VStack(spacing: 8) {
            if isFlipped {
                // Clean 3-button touch-first spaced-repetition rating strip (`生疏` / `熟悉` / `已掌握`)
                HStack(spacing: 10) {
                    ratingPill(
                        level: 1,
                        title: "生疏",
                        systemImage: "arrow.clockwise",
                        tint: palette.vermilion,
                        tintBg: palette.vermilionTint
                    ) {
                        rateCurrentCard(card, level: 1)
                    }

                    ratingPill(
                        level: 2,
                        title: "熟悉",
                        systemImage: "sparkles",
                        tint: palette.accent,
                        tintBg: palette.accentTint
                    ) {
                        rateCurrentCard(card, level: 2)
                    }

                    ratingPill(
                        level: 3,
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
                        .contentTransition(.symbolEffect(.replace))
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
                .disabled(currentIndex >= effectiveDeck.count - 1 || isTransitioningCard)
                .opacity(currentIndex >= effectiveDeck.count - 1 ? 0.42 : 1.0)
                .accessibilityLabel("下一张卡片")
            }
        }
        .animation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion), value: isFlipped)
    }

    private func ratingPill(
        level: Int,
        title: String,
        systemImage: String,
        tint: Color,
        tintBg: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            ratingIconBounce[level, default: 0] += 1
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: max(12, round(12 * fontScale.scaleMultiplier)), weight: .semibold))
                    .symbolEffect(.bounce.up, value: ratingIconBounce[level, default: 0])
                    .symbolEffectsRemoved(reduceMotion)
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
                    .symbolEffect(.bounce.up, value: isSessionCompleted)
                    .symbolEffectsRemoved(reduceMotion)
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
        hasInitializedDeck = true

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
            if store.selectedFlashcardId != nil {
                store.selectedFlashcardId = nil
            }
            isFlipped = false
        } else if let selectedId = store.selectedFlashcardId,
                  nextDeck.contains(where: { $0.id == selectedId }) {
            return
        } else if let firstId = nextDeck.first?.id, store.selectedFlashcardId != firstId {
            store.selectedFlashcardId = firstId
        }
    }

    private func flipCard() {
        guard !isTransitioningCard else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.cardFlip, reduceMotion: reduceMotion) {
            isFlipped.toggle()
        }
    }

    private func moveCardAnimated(delta: Int, fromSwipe: Bool) {
        let deck = effectiveDeck
        if !hasInitializedDeck {
            activeDeck = deck
            hasInitializedDeck = true
        }
        let target = currentIndex + delta
        guard deck.indices.contains(target), !isTransitioningCard else { return }
        let targetId = deck[target].id

        if !fromSwipe {
            StudioHaptics.selection()
        }

        if reduceMotion {
            cardDragOffsetX = 0
            cardLaunchOffsetY = 0
            incomingSettleScale = 1.0
            incomingSettleOffsetY = 0
            isAdvancingLaunch = false
            outgoingCardOpacity = 1.0
            isFlipped = false
            isSessionCompleted = false
            store.selectedFlashcardId = targetId
            return
        }

        isTransitioningCard = true
        isAdvancingLaunch = delta > 0
        let exitX: CGFloat = delta > 0 ? -520 : 520

        withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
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
                isAdvancingLaunch = false
                store.selectedFlashcardId = targetId
                cardDragOffsetX = delta > 0 ? 0 : -28
                cardLaunchOffsetY = 0
                incomingSettleScale = delta > 0 ? 0.988 : 1.0
                incomingSettleOffsetY = delta > 0 ? 4 : 0
                outgoingCardOpacity = delta > 0 ? 0.96 : 0.86
            }

            withAnimation(EditorialMotion.deckPromote) {
                cardDragOffsetX = 0
                incomingSettleScale = 1.0
                incomingSettleOffsetY = 0
                outgoingCardOpacity = 1.0
            }
            isTransitioningCard = false
        }
    }

    private func rateCurrentCard(_ card: FlashcardItem, level: Int) {
        guard !isTransitioningCard else { return }

        let previousIndex = currentIndex
        let wasLast = previousIndex >= effectiveDeck.count - 1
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
            guard !shouldComplete, !updatedDeck.isEmpty else { return nil }
            if store.flashcardFilterMode == .unmastered && level == 3 {
                let clamped = max(0, min(previousIndex, updatedDeck.count - 1))
                return updatedDeck.indices.contains(clamped) ? updatedDeck[clamped].id : updatedDeck.first?.id
            } else {
                let nextIdx = max(0, min(previousIndex + 1, updatedDeck.count - 1))
                return updatedDeck.indices.contains(nextIdx) ? updatedDeck[nextIdx].id : updatedDeck.first?.id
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

        // Tactile rating choreography: crisp semantic pulse -> directional spring launch (生疏 left-tuck / 熟悉 forward / 已掌握 lifted right-launch)
        isTransitioningCard = true
        isAdvancingLaunch = true
        let launchExitX: CGFloat = (level == 3) ? 520 : -520
        let launchExitY: CGFloat = {
            switch level {
            case 3: return -18
            case 1: return 14
            default: return 0
            }
        }()

        withAnimation(EditorialMotion.tactilePress) {
            ratingPulseTone = pulseColor
            ratingPulseScale = 1.02
        }

        cardTransitionTask?.cancel()
        cardTransitionTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 110_000_000)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                ratingPulseScale = 0.98
                cardDragOffsetX = launchExitX
                cardLaunchOffsetY = launchExitY
                outgoingCardOpacity = 0.0
            }

            try? await Task.sleep(nanoseconds: 195_000_000)
            guard !Task.isCancelled else { return }

            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                activeDeck = updatedDeck
                isFlipped = false
                isAdvancingLaunch = false
                cardDragOffsetX = 0
                cardLaunchOffsetY = 0
                incomingSettleScale = 0.986
                incomingSettleOffsetY = 5
                outgoingCardOpacity = 0.96
                ratingPulseTone = nil
                ratingPulseScale = 1.0
                if let nextTargetId {
                    store.selectedFlashcardId = nextTargetId
                }
            }

            withAnimation(EditorialMotion.deckPromote) {
                incomingSettleScale = 1.0
                incomingSettleOffsetY = 0
                outgoingCardOpacity = 1.0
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
        isAdvancingLaunch = false
        cardDragOffsetX = 0
        cardLaunchOffsetY = 0
        incomingSettleScale = 1.0
        incomingSettleOffsetY = 0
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

// MARK: - Whisper-Clean 4-Preset Matte Card Theme Popover (Matches StudioAppearancePopover Restraint)

private struct FlashcardPresetPopover: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("卡片风格")
                    .font(EditorialFonts.footnote)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                Text(store.flashcardPreset.displayName)
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.mutedInk)
                    .contentTransition(.numericText())
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                        value: store.flashcardPreset
                    )
            }

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(FlashcardSurfacePreset.allCases) { preset in
                    presetSwatchTile(preset)
                }
            }
        }
        .padding(16)
        .frame(width: 280)
        .background(palette.elevatedSurface)
    }

    private func presetSwatchTile(_ preset: FlashcardSurfacePreset) -> some View {
        let isSelected = store.flashcardPreset == preset
        let swatchPalette = preset.resolvedPalette(for: palette)
        let tileShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        return Button {
            guard store.flashcardPreset != preset else { return }
            EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                store.selectFlashcardPreset(preset)
            }
        } label: {
            VStack(spacing: 7) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        tileShape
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
                            .frame(height: 60)
                            .overlay(
                                tileShape
                                    .strokeBorder(
                                        isSelected ? palette.accent : swatchPalette.border,
                                        lineWidth: isSelected ? 2.2 : 0.85
                                    )
                            )

                        VStack(spacing: 5) {
                            Text("λ")
                                .font(.system(size: 19, weight: .semibold, design: preset.titleFontDesign))
                                .foregroundStyle(swatchPalette.ink)

                            HStack(spacing: 4) {
                                Capsule(style: .continuous)
                                    .fill(swatchPalette.accent)
                                    .frame(width: 18, height: 2.5)
                                Capsule(style: .continuous)
                                    .fill(swatchPalette.mutedInk.opacity(0.45))
                                    .frame(width: 12, height: 2.5)
                            }
                        }
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .background(Circle().fill(swatchPalette.surface).padding(1))
                            .padding(6)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .scale(scale: 0.55).combined(with: .opacity)
                            )
                            .accessibilityHidden(true)
                    }
                }
                .animation(
                    EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                    value: isSelected
                )

                VStack(spacing: 1.5) {
                    Text(preset.displayName)
                        .font(EditorialFonts.footnote)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accent : palette.ink)
                        .lineLimit(1)

                    Text(preset.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("\(preset.displayName)，\(preset.subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Unified Hairline-Ruled Type Signature Plate for Card Backs (Scannable, Quiet 3-Tone Syntax, Matte)

private struct FlashcardSignaturePlate: View {
    let entries: [FlashcardSignatureEntry]
    let cardPalette: FlashcardResolvedPalette
    let cornerRadius: CGFloat

    @Environment(\.studioFontScale) private var fontScale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                let highlighted = HaskellSyntaxHighlighter.highlight(
                    entry.signature,
                    onDarkWell: cardPalette.isDarkSurface
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(highlighted)
                        .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(cardPalette.codeInk)
                        .lineSpacing(4.2 * fontScale.codeScaleMultiplier)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)

                    if let note = entry.note, !note.isEmpty {
                        EditorialInlineText(
                            note,
                            font: EditorialFonts.scaled(13.0, scale: fontScale),
                            color: cardPalette.secondaryInk,
                            codePointSize: 12.5,
                            lineSpacing: 4.5,
                            inlineCodeInk: cardPalette.inlineCodeInk,
                            inlineCodeBackground: cardPalette.inlineCodeBackground
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9.5)
                .frame(maxWidth: .infinity, alignment: .leading)

                if index < entries.count - 1 {
                    HairlineDivider(color: cardPalette.hairline)
                        .padding(.horizontal, 14)
                }
            }
        }
        .padding(.leading, 2.5)
        .background(cardPalette.codeWell)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(cardPalette.accent.opacity(0.82))
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                cardPalette.codeWellBorder,
                lineWidth: cardPalette.isHighContrast ? 1.0 : 0.65
            )
        )
    }
}

// MARK: - Layout-Stable Tactile Rating Button Style (>= 44pt, Spring Compression)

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
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.965 : 1.0))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

// MARK: - Adaptive Syntax-Highlighted Code Well for Flashcards (Zero Copy Clutter, Pure Matte)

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
