import SwiftUI
import UIKit

// MARK: - Flashcard Mastery Filter

private enum FlashcardMasteryFilter: String, CaseIterable, Identifiable {
    case all
    case due
    case mastered

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全部"
        case .due: return "待复习"
        case .mastered: return "已掌握"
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

// MARK: - Flashcards Study View

public struct FlashcardsStudyView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var searchText: String = ""
    @State private var selectedCategory: String = "ALL"
    @State private var masteryFilterId: String = FlashcardMasteryFilter.all.rawValue
    @State private var isCompactCatalogPresented: Bool = false

    // Cached derived lists (never recomputed synchronously inside body)
    @State private var cachedCategoryOptions: [EditorialCatalogFilterOption] = []
    @State private var filteredDeck: [FlashcardItem] = []

    // Study session state
    @State private var currentIndex: Int = 0
    @State private var isFlipped: Bool = false
    @State private var reviewedIdsInSession: Set<String> = []
    @State private var isSessionCompleted: Bool = false

    public init() {}

    private var allCards: [FlashcardItem] {
        repository.flashcards
    }

    private var masteryFilter: FlashcardMasteryFilter {
        FlashcardMasteryFilter(rawValue: masteryFilterId) ?? .all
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

    private var safeIndex: Int {
        guard !filteredDeck.isEmpty else { return 0 }
        return min(max(currentIndex, 0), filteredDeck.count - 1)
    }

    private var currentCard: FlashcardItem? {
        guard !filteredDeck.isEmpty else { return nil }
        return filteredDeck[safeIndex]
    }

    private var masteryFilterOptions: [EditorialCatalogFilterOption] {
        [
            EditorialCatalogFilterOption(id: FlashcardMasteryFilter.all.rawValue, title: "全部", count: allCards.count),
            EditorialCatalogFilterOption(id: FlashcardMasteryFilter.due.rawValue, title: "待复习", count: dueTotalCount),
            EditorialCatalogFilterOption(id: FlashcardMasteryFilter.mastered.rawValue, title: "已掌握", count: masteredTotalCount)
        ]
    }

    private var filterSignature: String {
        "\(searchText)|\(selectedCategory)|\(masteryFilterId)|\(allCards.count)|\(store.masteredFlashcardCount)"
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
                .background(palette.canvas.ignoresSafeArea())
            } else {
                EditorialCatalogLayout(
                    compactTitle: "概念卡片目录",
                    compactSelectionTitle: currentCard.map { "\(safeIndex + 1)/\(filteredDeck.count) · \($0.frontTitle)" },
                    isCompactCatalogPresented: $isCompactCatalogPresented
                ) {
                    catalogSidebar
                } detail: {
                    studyDetailCanvas
                }
            }
        }
        .onAppear {
            rebuildCategoryOptions()
            rebuildFilteredDeck(resetPointer: false)
        }
        .onChange(of: allCards.count) { _, _ in
            rebuildCategoryOptions()
            rebuildFilteredDeck(resetPointer: false)
        }
        .onChange(of: selectedCategory) { _, _ in
            rebuildFilteredDeck(resetPointer: true)
        }
        .onChange(of: masteryFilterId) { _, _ in
            rebuildFilteredDeck(resetPointer: true)
        }
        .task(id: filterSignature) {
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildFilteredDeck(resetPointer: false)
        }
    }

    // MARK: - Unified Catalog Sidebar

    private var catalogSidebar: some View {
        VStack(spacing: 0) {
            EditorialCatalogHeader(
                eyebrow: "SPACED REPETITION",
                title: "概念卡片目录",
                subtitle: "已掌握 \(masteredTotalCount) / \(allCards.count) 张核心概念",
                progress: masteryFraction
            ) {
                EditorialBadge("\(filteredDeck.count) 张", tone: .accent)
            } controls: {
                VStack(spacing: 8) {
                    EditorialCatalogSearchBar(
                        text: $searchText,
                        placeholder: "搜索概念、签名或直觉…"
                    )

                    EditorialCatalogFilterStrip(
                        options: masteryFilterOptions,
                        selection: $masteryFilterId
                    )

                    if cachedCategoryOptions.count > 1 {
                        EditorialCatalogFilterStrip(
                            options: cachedCategoryOptions,
                            selection: $selectedCategory
                        )
                    }
                }
            }

            HairlineDivider()

            if filteredDeck.isEmpty {
                EditorialEmptyCatalogState(
                    systemImage: "rectangle.on.rectangle.angled",
                    title: "暂无匹配卡片",
                    message: "尝试切换掌握状态或清空搜索关键词。",
                    resetLabel: "查看全部卡片"
                ) {
                    searchText = ""
                    selectedCategory = "ALL"
                    masteryFilterId = FlashcardMasteryFilter.all.rawValue
                    resetSessionPointer()
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        EditorialCatalogSectionHeader(
                            selectedCategory == "ALL" ? "当前卡组" : selectedCategory,
                            countText: "\(filteredDeck.count) 张"
                        )

                        ForEach(Array(filteredDeck.enumerated()), id: \.element.id) { index, card in
                            let isSelected = !isSessionCompleted && safeIndex == index
                            let level = store.flashcardMastery[card.id] ?? 0

                            EditorialCatalogRow(
                                title: card.frontTitle,
                                subtitle: card.stageLabel,
                                tags: ["Ch.\(String(format: "%02d", card.chapterId))", card.category, masteryLabel(for: level)],
                                isSelected: isSelected,
                                action: {
                                    jumpToCard(at: index)
                                },
                                leading: {
                                    EditorialCatalogIndexBadge(
                                        String(format: "%02d", index + 1),
                                        isSelected: isSelected,
                                        isCompleted: level == 3
                                    )
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(palette.folio)
    }

    // MARK: - Study Detail Canvas

    private var studyDetailCanvas: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                studyHeaderBar
                HairlineDivider()

                if filteredDeck.isEmpty {
                    emptyDeckCard
                } else if isSessionCompleted {
                    sessionCompletionCard
                } else if let card = currentCard {
                    studyDeckSection(for: card)
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 16)
            .padding(.vertical, 22)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(palette.canvas)
    }

    // MARK: - Calm Editorial Study Header (Zero Looping Animation)

    private var studyHeaderBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                EditorialStaticBrandMark(size: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text("SPACED REPETITION · \(allCards.count) CORE CONCEPTS")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)
                    Text("核心概念间隔记忆卡")
                        .font(EditorialFonts.sectionHeading)
                        .foregroundStyle(palette.ink)
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    EditorialBadge(
                        "已掌握 \(masteredTotalCount) / \(allCards.count)",
                        tone: masteredTotalCount > 0 ? .verified : .neutral
                    )
                    if horizontalSizeClass == .regular {
                        EditorialBadge(
                            "本轮 \(filteredDeck.isEmpty ? 0 : safeIndex + 1)/\(filteredDeck.count)",
                            tone: .accent
                        )
                    }
                }
            }

            // GPU-scaled progress track (no GeometryReader layout churn)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(palette.linen)
                    .frame(height: 4)
                Capsule()
                    .fill(palette.verified)
                    .frame(height: 4)
                    .scaleEffect(x: max(0.001, masteryFraction), y: 1, anchor: .leading)
                    .animation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion), value: masteryFraction)
            }
            .accessibilityLabel("总掌握进度 \(masteredTotalCount) / \(allCards.count)")

            HStack(spacing: 10) {
                Text("本轮卡组：\(filteredDeck.isEmpty ? 0 : safeIndex + 1) / \(filteredDeck.count)")
                    .font(EditorialFonts.monoNumeral)
                    .foregroundStyle(palette.secondaryInk)

                Text("· 已评估 \(reviewedIdsInSession.count) 张")
                    .font(EditorialFonts.monoNumeral)
                    .foregroundStyle(palette.accent)

                Spacer(minLength: 4)

                if !reviewedIdsInSession.isEmpty || currentIndex > 0 || isSessionCompleted {
                    Button("重新开始") {
                        resetSessionPointer()
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }
        }
    }

    // MARK: - Interactive GPU-Composited 3D Card Stage

    private func studyDeckSection(for card: FlashcardItem) -> some View {
        VStack(spacing: 18) {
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

            // Spaced-Repetition Rating Bar (visible when flipped)
            if isFlipped {
                ratingBar(for: card)
                    .frame(maxWidth: 740)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }

            // Navigation & Keyboard Shortcut Controls
            navigationControlBar(for: card)
                .frame(maxWidth: 740)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Card Front Face

    private func cardFrontFace(_ card: FlashcardItem) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0

        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 8) {
                EditorialBadge(card.category, tone: .accent)

                Button {
                    store.jumpToChapter(card.chapterId)
                } label: {
                    EditorialBadge("第 \(String(format: "%02d", card.chapterId)) 章", tone: .neutral, systemImage: "book.closed")
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("跳转到第 \(card.chapterId) 章精读")

                Spacer(minLength: 6)

                EditorialBadge(masteryLabel(for: level), tone: masteryTone(for: level))
            }

            Text(card.stageLabel)
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.mutedInk)

            Spacer(minLength: 4)

            Text(card.frontTitle)
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.leading)

            Text(card.frontPrompt)
                .font(EditorialFonts.leadProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(6)
                .multilineTextAlignment(.leading)

            if let frontCode = card.frontCode, !frontCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                FlashcardCodeWell(code: frontCode)
            }

            Spacer(minLength: 10)

            HairlineDivider()

            HStack {
                Label("轻点卡片或按 Space 查看解析", systemImage: "arrow.triangle.2.circlepath")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.accent)
                Spacer()
                Text("正面 · Question")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .padding(horizontalSizeClass == .regular ? 28 : 20)
        .frame(maxWidth: .infinity, minHeight: 400, alignment: .topLeading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                EditorialBadge("解析与直觉", tone: .verified, systemImage: "lightbulb")
                EditorialBadge(masteryLabel(for: level), tone: masteryTone(for: level))

                Spacer()

                Button {
                    flipCard()
                } label: {
                    Label("翻回正面", systemImage: "arrow.uturn.backward")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("翻转回卡片正面")
            }

            Text(card.frontTitle)
                .font(EditorialFonts.subheading)
                .foregroundStyle(palette.ink)

            Text(card.backAnswer)
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.ink)
                .lineSpacing(6)
                .textSelection(.enabled)

            if let backCode = card.backCode, !backCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                FlashcardCodeWell(code: backCode)
            }

            // Intuition Callout
            HStack(alignment: .top, spacing: 0) {
                Rectangle()
                    .fill(palette.accent)
                    .frame(width: 3)

                VStack(alignment: .leading, spacing: 4) {
                    Text("核心直觉 · Intuition")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.accent)
                    Text(card.intuitionNote)
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(palette.accentTint)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            Spacer(minLength: 4)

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

                Text("背面 · Answer")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .padding(horizontalSizeClass == .regular ? 28 : 20)
        .frame(maxWidth: .infinity, minHeight: 400, alignment: .topLeading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.72 : 0.44), lineWidth: palette.isHighContrast ? 1.5 : 1.25)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("概念卡片背面解析：\(card.backAnswer)。核心直觉：\(card.intuitionNote)")
    }

    // MARK: - Spaced-Repetition Rating Bar (1 / 2 / 3)

    private func ratingBar(for card: FlashcardItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("自评掌握程度（快捷键 1 / 2 / 3）")
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.secondaryInk)

            HStack(spacing: 10) {
                ratingButton(
                    title: "再看一次",
                    shortcutLabel: "1",
                    key: "1",
                    tint: palette.warn,
                    tintBg: palette.warnTint
                ) {
                    rateCurrentCard(card, level: 1)
                }

                ratingButton(
                    title: "已熟悉",
                    shortcutLabel: "2",
                    key: "2",
                    tint: palette.accent,
                    tintBg: palette.accentTint
                ) {
                    rateCurrentCard(card, level: 2)
                }

                ratingButton(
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
        .padding(14)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private func ratingButton(
        title: String,
        shortcutLabel: String,
        key: KeyEquivalent,
        tint: Color,
        tintBg: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text("\(title) (\(shortcutLabel))")
                .font(EditorialFonts.captionProse)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(tintBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(tint.opacity(palette.isHighContrast ? 0.72 : 0.36), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .keyboardShortcut(key, modifiers: [])
        .accessibilityLabel("\(title)，快捷键 \(shortcutLabel)")
    }

    // MARK: - Navigation & Shortcut Bar

    private func navigationControlBar(for card: FlashcardItem) -> some View {
        HStack(spacing: 12) {
            Button {
                moveCard(delta: -1)
            } label: {
                Label("上一张", systemImage: "chevron.left")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(safeIndex <= 0)
            .keyboardShortcut(.leftArrow, modifiers: [])
            .accessibilityLabel("上一张卡片，左方向键")

            Spacer()

            Button {
                flipCard()
            } label: {
                Label(isFlipped ? "翻回正面 (Space)" : "翻转查看答案 (Space)", systemImage: "rectangle.2.swap")
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(isFlipped ? "翻转回正面，空格键" : "翻转查看答案，空格键")

            Spacer()

            Button {
                moveCard(delta: 1)
            } label: {
                HStack(spacing: 4) {
                    Text("下一张")
                    Image(systemName: "chevron.right")
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(safeIndex >= filteredDeck.count - 1)
            .keyboardShortcut(.rightArrow, modifiers: [])
            .accessibilityLabel("下一张卡片，右方向键")
        }
    }

    // MARK: - Session Completion Celebration Card (Zero Looping Lottie)

    private var sessionCompletionCard: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(palette.verifiedTint)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(palette.verified)
            }
            .frame(width: 76, height: 76)
            .accessibilityHidden(true)

            Text("完成本轮卡片复习")
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)

            Text("本轮已评估 \(reviewedIdsInSession.count) 张概念卡片。当前累计完全掌握 \(masteredTotalCount) / \(allCards.count) 张核心概念。")
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)

            HStack(spacing: 12) {
                Button("重新开始本轮") {
                    resetSessionPointer()
                }
                .buttonStyle(EditorialPrimaryButtonStyle())

                if dueTotalCount > 0 && masteryFilter != .due {
                    Button("仅复习待巩固卡片 (\(dueTotalCount))") {
                        masteryFilterId = FlashcardMasteryFilter.due.rawValue
                        resetSessionPointer()
                    }
                    .buttonStyle(EditorialOutlineButtonStyle())
                }
            }
        }
        .padding(32)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.verified.opacity(0.42), lineWidth: 1.2)
        )
    }

    private var emptyDeckCard: some View {
        EditorialEmptyCatalogState(
            systemImage: "rectangle.on.rectangle.angled",
            title: "当前筛选条件下暂无卡片",
            message: "可以切换分类、清除搜索词或选择「全部」掌握状态来浏览所有 \(allCards.count) 张核心概念卡片。",
            resetLabel: "查看全部 \(allCards.count) 张卡片"
        ) {
            searchText = ""
            selectedCategory = "ALL"
            masteryFilterId = FlashcardMasteryFilter.all.rawValue
            resetSessionPointer()
        }
        .frame(minHeight: 320)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    // MARK: - Cached Deck Rebuilding & Actions

    private func rebuildCategoryOptions() {
        var seen: Set<String> = []
        var options: [EditorialCatalogFilterOption] = [
            EditorialCatalogFilterOption(id: "ALL", title: "全部分类")
        ]
        for card in allCards where seen.insert(card.category).inserted {
            options.append(EditorialCatalogFilterOption(id: card.category, title: card.category))
        }
        cachedCategoryOptions = options
    }

    private func rebuildFilteredDeck(resetPointer: Bool) {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filter = masteryFilter
        let masteryMap = store.flashcardMastery

        let nextDeck = allCards.filter { card in
            if selectedCategory != "ALL" && card.category != selectedCategory {
                return false
            }
            let level = masteryMap[card.id] ?? 0
            switch filter {
            case .all:
                break
            case .due:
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

        filteredDeck = nextDeck
        if resetPointer {
            resetSessionPointer()
        } else if !nextDeck.isEmpty {
            currentIndex = min(currentIndex, nextDeck.count - 1)
        } else {
            currentIndex = 0
            isFlipped = false
        }
    }

    private func jumpToCard(at index: Int) {
        guard filteredDeck.indices.contains(index) else { return }
        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
            isFlipped = false
            isSessionCompleted = false
            currentIndex = index
        }
        isCompactCatalogPresented = false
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
        let target = safeIndex + delta
        guard filteredDeck.indices.contains(target) else { return }
        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
            isFlipped = false
            currentIndex = target
        }
    }

    private func rateCurrentCard(_ card: FlashcardItem, level: Int) {
        let isLastCardInCurrentDeck = safeIndex >= filteredDeck.count - 1
        reviewedIdsInSession.insert(card.id)
        store.setFlashcardMastery(level, for: card.id)

        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
            isFlipped = false
        }

        // Rebuild deck immediately to reflect updated mastery
        rebuildFilteredDeck(resetPointer: false)

        if filteredDeck.isEmpty || isLastCardInCurrentDeck {
            withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
                isSessionCompleted = true
            }
            store.triggerCelebration("完成本轮卡片复习")
        } else if masteryFilter == .due && level == 3 {
            currentIndex = min(safeIndex, filteredDeck.count - 1)
        } else {
            currentIndex = min(safeIndex + 1, filteredDeck.count - 1)
        }
    }

    private func resetSessionPointer() {
        currentIndex = 0
        isFlipped = false
        reviewedIdsInSession.removeAll()
        isSessionCompleted = false
    }

    private func masteryLabel(for level: Int) -> String {
        switch level {
        case 1: return "需重温"
        case 2: return "已熟悉"
        case 3: return "完全掌握"
        default: return "新卡片"
        }
    }

    private func masteryTone(for level: Int) -> EditorialBadgeTone {
        switch level {
        case 1: return .warn
        case 2: return .accent
        case 3: return .verified
        default: return .neutral
        }
    }
}

// MARK: - Isolated Syntax-Highlighted Code Well for Flashcards

private struct FlashcardCodeWell: View {
    let code: String

    @Environment(\.editorialPalette) private var palette
    @State private var didCopy: Bool = false

    var body: some View {
        let highlighted = HaskellSyntaxHighlighter.highlight(code, onDarkWell: true)

        HStack(alignment: .top, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                Text(highlighted)
                    .font(EditorialFonts.codeInline)
                    .foregroundStyle(palette.codeInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.vertical, 12)
                    .padding(.leading, 14)
            }

            Button {
                UIPasteboard.general.string = code
                didCopy = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    await MainActor.run { didCopy = false }
                }
            } label: {
                Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                    .font(.caption)
                    .foregroundStyle(didCopy ? palette.codeAccent : palette.codeMuted)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .padding(.top, 6)
            .padding(.trailing, 6)
            .accessibilityLabel("复制示例代码")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .draggable(code)
    }
}
