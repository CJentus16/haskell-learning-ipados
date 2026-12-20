import SwiftUI
import UIKit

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
        case 1: return "需重温"
        case 2: return "已熟悉"
        case 3: return "已掌握"
        default: return "新卡片"
        }
    }

    static func masteryTone(for level: Int) -> EditorialBadgeTone {
        switch level {
        case 1: return .warn
        case 2: return .accent
        case 3: return .verified
        default: return .neutral
        }
    }

    static func masteryDotColor(for level: Int, palette: EditorialPalette) -> Color {
        switch level {
        case 1: return palette.warn
        case 2: return palette.accent
        case 3: return palette.verified
        default: return palette.mutedInk.opacity(0.32)
        }
    }
}

// MARK: - GPU-Composited 3D Card Flip Modifier (iPadOS 17.0+)

private struct FlashcardFlipModifier: ViewModifier, Animatable {
    var angle: Double
    let isBack: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let displayedAngle = isBack ? (angle - 180.0) : angle
        let isVisible = isBack ? (angle >= 90.0) : (angle < 90.0)

        return content
            .compositingGroup()
            .opacity(isVisible ? 1.0 : 0.0)
            .allowsHitTesting(isVisible)
            .rotation3DEffect(
                .degrees(displayedAngle),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.45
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
    @State private var filteredTotal: Int = 0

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
            set: { store.flashcardFilterMode = $0 }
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
                                    store.selectedFlashcardId = card.id
                                },
                                trailing: {
                                    Circle()
                                        .fill(FlashcardDeckQuery.masteryDotColor(for: level, palette: palette))
                                        .frame(width: 8, height: 8)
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
                    title: "Ch.\(String(format: "%02d", chId))",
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
                title: "Ch.\(String(format: "%02d", chId)) · \(chTitle)",
                cards: buckets[chId] ?? []
            )
        }
        filteredTotal = matched.count

        if autoSelectIfMissing {
            if let current = store.selectedFlashcardId, matched.contains(where: { $0.id == current }) {
                return
            }
            if let first = matched.first {
                store.selectedFlashcardId = first.id
            }
        }
    }
}

// MARK: - Flashcards Detail View (Calm Anki / Apple Studio Study Stage)

public struct FlashcardsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var activeDeck: [FlashcardItem] = []
    @State private var isFlipped: Bool = false
    @State private var reviewedIdsInSession: Set<String> = []
    @State private var isSessionCompleted: Bool = false
    @State private var isWideCanvas: Bool = false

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
        Group {
            if allCards.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在载入概念卡片…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    // Ultra-thin GPU-scaled mastery progress line
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(palette.linen)
                            .frame(height: 2.5)
                        Rectangle()
                            .fill(palette.verified)
                            .frame(height: 2.5)
                            .scaleEffect(x: max(0.001, masteryFraction), y: 1, anchor: .leading)
                            .animation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion), value: masteryFraction)
                    }
                    .accessibilityLabel("总掌握进度 \(masteredTotalCount) / \(allCards.count)")

                    ScrollView {
                        VStack(spacing: 24) {
                            if activeDeck.isEmpty {
                                emptyDeckStage
                            } else if isSessionCompleted {
                                sessionCompletionStage
                            } else if let card = currentCard {
                                studyStage(for: card)
                            }
                        }
                        .padding(.horizontal, isWideCanvas ? 44 : 20)
                        .padding(.vertical, isWideCanvas ? 36 : 24)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width >= 680
        } action: { wide in
            isWideCanvas = wide
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !activeDeck.isEmpty {
                    toolbarProgressPill
                }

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
        .onChange(of: store.selectedFlashcardId) { _, _ in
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

    // MARK: - Clean Toolbar Progress Pill

    private var toolbarProgressPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(palette.verified)
                .frame(width: 6, height: 6)
            Text("\(currentIndex + 1) / \(activeDeck.count)")
                .font(EditorialFonts.monoNumeral)
                .fontWeight(.semibold)
                .foregroundStyle(palette.ink)
                .contentTransition(.numericText())
            Text("·")
                .foregroundStyle(palette.mutedInk)
            Text("已掌握 \(masteredTotalCount)")
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(palette.linen))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("当前第 \(currentIndex + 1) 张，共 \(activeDeck.count) 张，已掌握 \(masteredTotalCount) 张")
    }

    // MARK: - Centered Tactile Study Stage

    private func studyStage(for card: FlashcardItem) -> some View {
        VStack(spacing: 24) {
            // Quiet context metadata strip above the card
            HStack(spacing: 8) {
                Text(deckContextLabel)
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Button {
                    store.jumpToChapter(card.chapterId)
                } label: {
                    Label("第 \(String(format: "%02d", card.chapterId)) 章精读", systemImage: "book.closed")
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.accent)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
            }
            .frame(maxWidth: 740)

            // Tactile 3D Flip Card
            Group {
                if reduceMotion {
                    ZStack {
                        if isFlipped {
                            cardBackFace(card)
                                .transition(.opacity)
                        } else {
                            cardFrontFace(card)
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: isFlipped)
                } else {
                    ZStack {
                        cardFrontFace(card)
                            .modifier(FlashcardFlipModifier(angle: isFlipped ? 180.0 : 0.0, isBack: false))

                        cardBackFace(card)
                            .modifier(FlashcardFlipModifier(angle: isFlipped ? 180.0 : 0.0, isBack: true))
                    }
                    .animation(.spring(response: 0.42, dampingFraction: 0.84), value: isFlipped)
                }
            }
            .id(card.id)
            .frame(maxWidth: 740)
            .frame(maxWidth: .infinity, alignment: .center)

            // Spaced-Repetition Rating Controls (visible once flipped)
            if isFlipped {
                ratingDock(for: card)
                    .frame(maxWidth: 740)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }

            // Keyboard-Driven Navigation Controls
            navigationDock
                .frame(maxWidth: 740)
        }
        .frame(maxWidth: .infinity)
    }

    private var deckContextLabel: String {
        if let chId = store.selectedFlashcardDeckChapterId {
            return "CH.\(String(format: "%02d", chId)) 卡组 · \(store.flashcardFilterMode.title) · 本轮已评 \(reviewedIdsInSession.count) 张"
        }
        return "全套卡组 · \(store.flashcardFilterMode.title) · 本轮已评 \(reviewedIdsInSession.count) 张"
    }

    // MARK: Card Front Face

    private func cardFrontFace(_ card: FlashcardItem) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0

        return VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center, spacing: 8) {
                Text("\(card.category)  ·  \(card.stageLabel)")
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                EditorialBadge(
                    FlashcardDeckQuery.masteryLabel(for: level),
                    tone: FlashcardDeckQuery.masteryTone(for: level)
                )
            }

            Spacer(minLength: 10)

            EditorialInlineText(
                card.frontTitle,
                font: EditorialFonts.chapterTitle,
                color: palette.ink,
                codePointSize: 22,
                lineSpacing: 5,
                showCodeBackground: false
            )

            EditorialInlineText(
                card.frontPrompt,
                font: EditorialFonts.leadProse,
                color: palette.secondaryInk,
                codePointSize: 16,
                lineSpacing: 7
            )

            if let frontCode = card.frontCode, !frontCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                FlashcardCodeWell(code: frontCode)
                    .padding(.top, 4)
            }

            Spacer(minLength: 16)

            HairlineDivider()

            HStack {
                Label("轻点卡片或按 Space 查看解析", systemImage: "arrow.triangle.2.circlepath")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text("QUESTION")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)
                    .tracking(0.6)
            }
        }
        .padding(isWideCanvas ? 34 : 22)
        .frame(maxWidth: .infinity, minHeight: isWideCanvas ? 430 : 360, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            flipCard()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("概念卡片正面：\(card.frontTitle)。\(card.frontPrompt)")
        .accessibilityHint("轻点或按空格键翻转卡片查看答案与直觉解析")
    }

    // MARK: Card Back Face

    private func cardBackFace(_ card: FlashcardItem) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0

        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                EditorialBadge("解析与直觉", tone: .verified, systemImage: "lightbulb")
                EditorialBadge(
                    FlashcardDeckQuery.masteryLabel(for: level),
                    tone: FlashcardDeckQuery.masteryTone(for: level)
                )

                Spacer()

                Button {
                    flipCard()
                } label: {
                    Label("翻回正面", systemImage: "arrow.uturn.backward")
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.secondaryInk)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("翻转回卡片正面")
            }

            EditorialInlineText(
                card.frontTitle,
                font: EditorialFonts.subheading,
                color: palette.ink,
                codePointSize: 17,
                lineSpacing: 3,
                showCodeBackground: false
            )

            EditorialInlineText(
                card.backAnswer,
                font: EditorialFonts.bodyProse,
                color: palette.ink.opacity(0.92),
                codePointSize: 15,
                lineSpacing: 7
            )
            .textSelection(.enabled)

            if let backCode = card.backCode, !backCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                FlashcardCodeWell(code: backCode)
            }

            // Borderless Tonal Intuition Callout
            HStack(alignment: .top, spacing: 0) {
                Rectangle()
                    .fill(palette.accent)
                    .frame(width: 3)

                VStack(alignment: .leading, spacing: 5) {
                    Text("核心直觉 · INTUITION")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.accent)
                        .tracking(0.5)

                    EditorialInlineText(
                        card.intuitionNote,
                        font: EditorialFonts.captionProse,
                        color: palette.secondaryInk,
                        codePointSize: 13.5,
                        lineSpacing: 5
                    )
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(palette.accentTint)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            Spacer(minLength: 6)

            HairlineDivider()

            HStack {
                Button {
                    store.jumpToChapter(card.chapterId)
                } label: {
                    Label("回到第 \(String(format: "%02d", card.chapterId)) 章精读", systemImage: "book.closed")
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.accent)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)

                Spacer()

                Text("ANSWER")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)
                    .tracking(0.6)
            }
        }
        .padding(isWideCanvas ? 34 : 22)
        .frame(maxWidth: .infinity, minHeight: isWideCanvas ? 430 : 360, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.65 : 0.30), lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("概念卡片背面解析：\(card.backAnswer)。核心直觉：\(card.intuitionNote)")
    }

    // MARK: - Spaced-Repetition Rating Dock (1 / 2 / 3)

    private func ratingDock(for card: FlashcardItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("自评掌握程度 · 键盘快捷键 1 / 2 / 3")
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.mutedInk)

            HStack(spacing: 12) {
                ratingPill(
                    title: "再看一次",
                    shortcutLabel: "1",
                    key: "1",
                    tint: palette.warn,
                    tintBg: palette.warnTint
                ) {
                    rateCurrentCard(card, level: 1)
                }

                ratingPill(
                    title: "已熟悉",
                    shortcutLabel: "2",
                    key: "2",
                    tint: palette.accent,
                    tintBg: palette.accentTint
                ) {
                    rateCurrentCard(card, level: 2)
                }

                ratingPill(
                    title: "完全掌握",
                    shortcutLabel: "3",
                    key: "3",
                    tint: palette.verified,
                    tintBg: palette.verifiedTint
                ) {
                    rateCurrentCard(card, level: 3)
                }
            }
        }
    }

    private func ratingPill(
        title: String,
        shortcutLabel: String,
        key: KeyEquivalent,
        tint: Color,
        tintBg: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(EditorialFonts.captionProse)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .lineLimit(1)

                Text(shortcutLabel)
                    .font(EditorialFonts.monoBadge)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(tint.opacity(0.16)))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tintBg)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .keyboardShortcut(key, modifiers: [])
        .accessibilityLabel("\(title)，快捷键 \(shortcutLabel)")
    }

    // MARK: - Bottom Navigation & Keyboard Shortcut Dock

    private var navigationDock: some View {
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
            .keyboardShortcut(.leftArrow, modifiers: [])
            .accessibilityLabel("上一张卡片，左方向键")

            Spacer(minLength: 8)

            Button {
                flipCard()
            } label: {
                Label(isFlipped ? "翻回正面" : "翻转查看答案", systemImage: "rectangle.2.swap")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(isFlipped ? "翻转回正面，空格键" : "翻转查看答案，空格键")

            Spacer(minLength: 8)

            Button {
                moveCard(delta: 1)
            } label: {
                HStack(spacing: 4) {
                    Text("下一张")
                    Image(systemName: "chevron.right")
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(currentIndex >= activeDeck.count - 1)
            .keyboardShortcut(.rightArrow, modifiers: [])
            .accessibilityLabel("下一张卡片，右方向键")
        }
    }

    // MARK: - Calm Completion & Empty States

    private var sessionCompletionStage: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(palette.verifiedTint)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(palette.verified)
            }
            .frame(width: 72, height: 72)
            .accessibilityHidden(true)

            Text("完成本轮卡片复习")
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)

            Text("本轮已评估 \(reviewedIdsInSession.count) 张概念卡片，当前累计掌握 \(masteredTotalCount) / \(allCards.count) 张核心概念。")
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)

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
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(palette.folio)
        )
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
        if reduceMotion {
            isFlipped.toggle()
        } else {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                isFlipped.toggle()
            }
        }
    }

    private func moveCard(delta: Int) {
        let target = currentIndex + delta
        guard activeDeck.indices.contains(target) else { return }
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
        isFlipped = false
        reviewedIdsInSession.removeAll()
        isSessionCompleted = false
        rebuildActiveDeck(ensureSelection: false)
        store.selectedFlashcardId = activeDeck.first?.id
    }
}

// MARK: - Isolated Adaptive Syntax-Highlighted Code Well for Flashcards

private struct FlashcardCodeWell: View {
    let code: String

    @Environment(\.editorialPalette) private var palette
    @State private var didCopy: Bool = false

    private var isMultiLine: Bool {
        code.contains("\n")
    }

    var body: some View {
        let highlighted = HaskellSyntaxHighlighter.highlight(code, onDarkWell: palette.isDark)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("HASKELL")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.codeAccent)
                    .tracking(0.4)

                Spacer(minLength: 6)

                Button {
                    UIPasteboard.general.string = code
                    didCopy = true
                    Task {
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        await MainActor.run { didCopy = false }
                    }
                } label: {
                    Label(didCopy ? "已复制" : "复制", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(didCopy ? palette.verified : palette.codeMuted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(didCopy ? palette.verifiedTint : palette.canvas.opacity(palette.isDark ? 0.35 : 0.7))
                        )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("复制示例代码")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(palette.codeHeader)

            HairlineDivider()

            if isMultiLine {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(highlighted)
                        .font(EditorialFonts.codeInline)
                        .foregroundStyle(palette.codeInk)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(highlighted)
                    .font(EditorialFonts.codeInline)
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
        .draggable(code)
    }
}
