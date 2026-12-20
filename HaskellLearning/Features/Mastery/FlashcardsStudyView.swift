import SwiftUI

// MARK: - Flashcard Mastery Filter

private enum FlashcardMasteryFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case due = "待复习"
    case mastered = "已掌握"

    var id: String { rawValue }
}

// MARK: - 3D Card Flip Animatable Modifier (iPadOS 17.0+)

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
            .opacity(isVisible ? 1.0 : 0.0)
            .allowsHitTesting(isVisible)
            .rotation3DEffect(
                .degrees(displayedAngle),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.55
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

    @State private var selectedStage: String = "ALL"
    @State private var selectedCategory: String = "ALL"
    @State private var masteryFilter: FlashcardMasteryFilter = .all

    @State private var currentIndex: Int = 0
    @State private var isFlipped: Bool = false
    @State private var reviewedIdsInSession: Set<String> = []
    @State private var isSessionCompleted: Bool = false

    public init() {}

    private var allCards: [FlashcardItem] {
        repository.flashcards
    }

    private var stageOptions: [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for card in allCards {
            if !seen.contains(card.stageLabel) {
                seen.insert(card.stageLabel)
                ordered.append(card.stageLabel)
            }
        }
        return ordered
    }

    private var categoryOptions: [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for card in allCards {
            if !seen.contains(card.category) {
                seen.insert(card.category)
                ordered.append(card.category)
            }
        }
        return ordered
    }

    private var filteredDeck: [FlashcardItem] {
        allCards.filter { card in
            if selectedStage != "ALL" && card.stageLabel != selectedStage {
                return false
            }
            if selectedCategory != "ALL" && card.category != selectedCategory {
                return false
            }
            let level = store.flashcardMastery[card.id] ?? 0
            switch masteryFilter {
            case .all:
                return true
            case .due:
                return level < 3
            case .mastered:
                return level == 3
            }
        }
    }

    private var safeIndex: Int {
        guard !filteredDeck.isEmpty else { return 0 }
        return min(max(currentIndex, 0), filteredDeck.count - 1)
    }

    private var currentCard: FlashcardItem? {
        guard !filteredDeck.isEmpty else { return nil }
        return filteredDeck[safeIndex]
    }

    private var masteredTotalCount: Int {
        allCards.filter { (store.flashcardMastery[$0.id] ?? 0) == 3 }.count
    }

    private var dueTotalCount: Int {
        max(0, allCards.count - masteredTotalCount)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                mastheadHeaderSection
                filterControlSection
                HairlineDivider()

                if allCards.isEmpty {
                    loadingStateView
                } else if filteredDeck.isEmpty {
                    emptyDeckCard
                } else if isSessionCompleted {
                    sessionCompletionCard
                } else if let card = currentCard {
                    studyDeckSection(for: card)
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
            .padding(.vertical, 22)
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(palette.canvas.ignoresSafeArea())
        .onChange(of: selectedStage) { _, _ in resetSessionPointer() }
        .onChange(of: selectedCategory) { _, _ in resetSessionPointer() }
        .onChange(of: masteryFilter) { _, _ in resetSessionPointer() }
    }

    // MARK: - Editorial Masthead with Lottie Colophon

    private var mastheadHeaderSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                LottieAnimationView(
                    name: "lambda_masthead_pulse",
                    loopMode: .loop,
                    speed: 0.85,
                    isPlaying: true,
                    isDarkTheme: palette.isDark
                )
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("SPACED REPETITION · 36 CORE CONCEPTS")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)
                    Text("核心概念间隔记忆卡")
                        .font(EditorialFonts.sectionHeading)
                        .foregroundStyle(palette.ink)
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    EditorialBadge("已掌握 \(masteredTotalCount) / \(allCards.count)", tone: masteredTotalCount > 0 ? .verified : .neutral)
                    if horizontalSizeClass == .regular {
                        EditorialBadge("待复习 \(dueTotalCount)", tone: dueTotalCount > 0 ? .warn : .verified)
                    }
                }
            }

            // Overall mastery progress bar
            GeometryReader { geo in
                let ratio = allCards.isEmpty ? 0 : CGFloat(masteredTotalCount) / CGFloat(allCards.count)
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.linen)
                    Capsule()
                        .fill(palette.verified)
                        .frame(width: geo.size.width * min(1, max(0, ratio)))
                }
            }
            .frame(height: 5)
            .accessibilityLabel("总掌握进度 \(masteredTotalCount) / \(allCards.count)")
        }
    }

    // MARK: - Filters & Session Progress

    private var filterControlSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Picker("掌握程度筛选", selection: $masteryFilter) {
                    ForEach(FlashcardMasteryFilter.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: horizontalSizeClass == .regular ? 320 : .infinity)

                if horizontalSizeClass == .regular {
                    Spacer()
                    sessionCounterBadge
                }
            }

            // Stage filter pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    filterChip(title: "全部阶段", isSelected: selectedStage == "ALL") {
                        selectedStage = "ALL"
                    }
                    ForEach(stageOptions, id: \.self) { stage in
                        filterChip(title: stage, isSelected: selectedStage == stage) {
                            selectedStage = stage
                        }
                    }
                }
            }

            // Category filter pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    filterChip(title: "全部分类", isSelected: selectedCategory == "ALL") {
                        selectedCategory = "ALL"
                    }
                    ForEach(categoryOptions, id: \.self) { category in
                        filterChip(title: category, isSelected: selectedCategory == category) {
                            selectedCategory = category
                        }
                    }
                }
            }

            if horizontalSizeClass != .regular {
                sessionCounterBadge
            }
        }
    }

    private var sessionCounterBadge: some View {
        HStack(spacing: 10) {
            Text("本轮卡组：\(filteredDeck.isEmpty ? 0 : safeIndex + 1) / \(filteredDeck.count)")
                .font(EditorialFonts.monoNumeral)
                .foregroundStyle(palette.secondaryInk)

            Text("· 已评估 \(reviewedIdsInSession.count) 张")
                .font(EditorialFonts.monoNumeral)
                .foregroundStyle(palette.accent)

            Spacer(minLength: 4)

            if !reviewedIdsInSession.isEmpty || currentIndex > 0 {
                Button("重新开始") {
                    resetSessionPointer()
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
            }
        }
    }

    // MARK: - Interactive 3D Card Stage

    private func studyDeckSection(for card: FlashcardItem) -> some View {
        VStack(spacing: 18) {
            // Card Deck Container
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
                    .animation(.spring(response: 0.48, dampingFraction: 0.82), value: isFlipped)
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity, alignment: .center)

            // Rating Bar (visible when flipped)
            if isFlipped {
                ratingBar(for: card)
                    .frame(maxWidth: 760)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }

            // Navigation & Keyboard Shortcut Controls
            navigationControlBar(for: card)
                .frame(maxWidth: 760)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Card Front Face

    private func cardFrontFace(_ card: FlashcardItem) -> some View {
        let level = store.flashcardMastery[card.id] ?? 0

        return VStack(alignment: .leading, spacing: 18) {
            // Top Metadata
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

            // Front Title & Prompt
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
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(frontCode)
                        .font(EditorialFonts.codeBody)
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .draggable(frontCode)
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
        .frame(maxWidth: .infinity, minHeight: 390, alignment: .topLeading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.28 : 0.07), radius: 14, y: 6)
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
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(backCode)
                        .font(EditorialFonts.codeInline)
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .draggable(backCode)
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

            if let ghciCheck = card.ghciCheck, !ghciCheck.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack(spacing: 10) {
                    Button {
                        store.openInGhci(code: ghciCheck, command: .eval, autoRun: true)
                    } label: {
                        Label("在 GHCi 实测", systemImage: "play.fill")
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    .accessibilityLabel("在 GHCi 中实测此概念代码")

                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(ghciCheck)
                            .font(EditorialFonts.codeCaption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                }
            }
        }
        .padding(horizontalSizeClass == .regular ? 28 : 20)
        .frame(maxWidth: .infinity, minHeight: 390, alignment: .topLeading)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.72 : 0.40), lineWidth: palette.isHighContrast ? 1.5 : 1.2)
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.28 : 0.07), radius: 14, y: 6)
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
            VStack(spacing: 3) {
                Text("\(title) (\(shortcutLabel))")
                    .font(EditorialFonts.captionProse)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(tint)
            }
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

    // MARK: - Session Completion Celebration Card

    private var sessionCompletionCard: some View {
        VStack(spacing: 16) {
            LottieAnimationView(
                name: "chapter_complete_seal",
                loopMode: .playOnce,
                isPlaying: true,
                isDarkTheme: palette.isDark
            )
            .frame(width: 96, height: 96)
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
                        masteryFilter = .due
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
        VStack(spacing: 12) {
            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
            Text("当前筛选条件下暂无卡片")
                .font(EditorialFonts.subheading)
                .foregroundStyle(palette.ink)
            Text("可以切换阶段、分类或选择「全部」掌握状态来浏览所有 36 张核心概念卡片。")
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
            Button("查看全部 36 张卡片") {
                selectedStage = "ALL"
                selectedCategory = "ALL"
                masteryFilter = .all
                resetSessionPointer()
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private var loadingStateView: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("正在载入概念卡片…")
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: - Actions & Helpers

    private func flipCard() {
        if reduceMotion {
            isFlipped.toggle()
        } else {
            withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) {
                isFlipped.toggle()
            }
        }
    }

    private func moveCard(delta: Int) {
        let target = safeIndex + delta
        guard filteredDeck.indices.contains(target) else { return }
        isFlipped = false
        currentIndex = target
    }

    private func rateCurrentCard(_ card: FlashcardItem, level: Int) {
        let isLastCardInCurrentDeck = safeIndex >= filteredDeck.count - 1
        reviewedIdsInSession.insert(card.id)
        store.setFlashcardMastery(level, for: card.id)

        isFlipped = false

        // Note: if masteryFilter == .due and user rated 3, filteredDeck shrinks by 1,
        // so check deck completion carefully.
        let updatedDeck = filteredDeck
        if updatedDeck.isEmpty || isLastCardInCurrentDeck {
            isSessionCompleted = true
            store.triggerCelebration("完成本轮卡片复习")
        } else if masteryFilter == .due && level == 3 {
            // Card moved out of due deck; keep same index clamped to new deck bounds.
            currentIndex = min(safeIndex, updatedDeck.count - 1)
        } else {
            currentIndex = min(safeIndex + 1, updatedDeck.count - 1)
        }
    }

    private func resetSessionPointer() {
        currentIndex = 0
        isFlipped = false
        reviewedIdsInSession.removeAll()
        isSessionCompleted = false
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(isSelected ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8")) : palette.secondaryInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(isSelected ? palette.accent : palette.folio)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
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
