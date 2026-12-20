import SwiftUI
import UIKit

// MARK: - Chapter Reader View

public struct ChapterReaderView: View {
    private let chapterIdOverride: Int?
    @Binding private var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var standaloneChapterId: Int?
    @State private var isLearningGoalsExpanded: Bool = true
    @State private var hasSavedScratchpad: Bool = false

    public init(
        chapterIdOverride: Int? = nil,
        scrollTargetSectionId: Binding<String?> = .constant(nil)
    ) {
        self.chapterIdOverride = chapterIdOverride
        self._scrollTargetSectionId = scrollTargetSectionId
        self._standaloneChapterId = State(initialValue: chapterIdOverride)
    }

    private var effectiveChapterId: Int {
        standaloneChapterId ?? chapterIdOverride ?? store.activeChapterId
    }

    private var activeChapter: Chapter? {
        repository.chapter(id: effectiveChapterId)
    }

    private var activeKnowledge: ChapterKnowledge? {
        repository.knowledge(forChapter: effectiveChapterId)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var proseHorizontalPadding: CGFloat {
        isRegularWidth ? 36 : 18
    }

    private var breakoutHorizontalPadding: CGFloat {
        isRegularWidth ? 28 : 16
    }

    public var body: some View {
        Group {
            if let chapter = activeChapter {
                chapterScrollCanvas(chapter)
            } else if !repository.isCoreLoaded {
                VStack(spacing: 14) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在排版 Haskell 精读正文…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "book.closed")
                        .font(.largeTitle)
                        .foregroundStyle(palette.mutedInk)
                    Text("未找到第 \(effectiveChapterId) 章内容")
                        .font(EditorialFonts.sectionHeading)
                        .foregroundStyle(palette.ink)
                    Button("返回第 01 章") {
                        navigateToChapter(1)
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas)
            }
        }
        .background(palette.canvas)
        .onAppear {
            refreshScratchpadStatus()
        }
        .onChange(of: effectiveChapterId) { _, _ in
            refreshScratchpadStatus()
        }
        .onChange(of: store.showScratchpad) { _, isPresented in
            if !isPresented {
                refreshScratchpadStatus()
            }
        }
    }

    // MARK: - Main ScrollViewReader Canvas

    private func chapterScrollCanvas(_ chapter: Chapter) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .center, spacing: 26) {
                    // Top scroll anchor
                    Color.clear
                        .frame(height: 1)
                        .id(topAnchorId(for: chapter.id))

                    // 1. Asymmetric Editorial Opener
                    proseContainer {
                        chapterOpener(chapter)
                    }

                    // Compact quick section index strip
                    if !isRegularWidth && !chapter.sections.isEmpty {
                        proseContainer {
                            compactSectionStrip(chapter, proxy: proxy)
                        }
                    }

                    // 2. Main Sections — flattened inside LazyVStack so each heavy plate materializes lazily on scroll
                    ForEach(Array(chapter.sections.enumerated()), id: \.element.id) { index, section in
                        chapterSectionItems(section, index: index)
                    }

                    // 3. Chapter Knowledge Appendix (GHC Extensions, Deep Insights, Cross-Links)
                    if let knowledge = activeKnowledge {
                        knowledgeAppendixItems(chapter: chapter, knowledge: knowledge)
                    }

                    // 4. Pitfalls Summary
                    if let pitfalls = chapter.pitfallsSummary, !pitfalls.isEmpty {
                        proseContainer {
                            pitfallsSummarySection(pitfalls)
                        }
                    }

                    // 5. Takeaways Self-Check Checklist (isolated state)
                    if let takeaways = chapter.takeaways, !takeaways.isEmpty {
                        proseContainer {
                            ChapterTakeawaysChecklistView(
                                chapterId: chapter.id,
                                takeaways: takeaways
                            )
                        }
                    }

                    // 6. Interactive Quizzes (isolated card state)
                    if !chapter.quizzes.isEmpty {
                        breakoutContainer {
                            quizzesSection(chapter.quizzes)
                        }
                    }

                    // 7. Interactive Exercises (isolated card state)
                    if !chapter.exercises.isEmpty {
                        breakoutContainer {
                            exercisesSection(chapterId: chapter.id, exercises: chapter.exercises)
                        }
                    }

                    // 8. Per-Chapter Study Notes & Apple Pencil Scratchpad (isolated editor state)
                    proseContainer {
                        ChapterNotesSectionView(
                            chapterId: chapter.id,
                            hasSavedScratchpad: hasSavedScratchpad,
                            onOpenScratchpad: {
                                if chapterIdOverride == nil {
                                    store.activeChapterId = chapter.id
                                }
                                store.showScratchpad = true
                            }
                        )
                    }

                    // 9. Next Chapter Preview
                    if let preview = chapter.nextChapterPreview, !preview.isEmpty {
                        proseContainer {
                            nextChapterPreviewCard(chapter: chapter, previewText: preview)
                        }
                    }

                    // 10. Previous / Next Chapter Footer Navigation
                    breakoutContainer {
                        chapterFooterNavigation(chapter)
                    }
                }
                .padding(.top, isRegularWidth ? 28 : 16)
                .padding(.bottom, 64)
                .frame(maxWidth: .infinity)
            }
            .background(palette.canvas)
            .onChange(of: scrollTargetSectionId) { _, targetId in
                guard let targetId, !targetId.isEmpty else { return }
                scrollToTarget(targetId, using: proxy)
            }
            .onChange(of: effectiveChapterId) { _, newChapterId in
                scrollToTarget(topAnchorId(for: newChapterId), using: proxy)
            }
        }
    }

    private func topAnchorId(for chapterId: Int) -> String {
        "chapter-top-\(chapterId)"
    }

    private func scrollToTarget(_ targetId: String, using proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(targetId, anchor: .top)
        } else {
            withAnimation(EditorialMotion.smooth) {
                proxy.scrollTo(targetId, anchor: .top)
            }
        }
    }

    // MARK: - Dual Measure Containers

    private func proseContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: EditorialMetrics.proseMaxWidth, alignment: .leading)
            .padding(.horizontal, proseHorizontalPadding)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func breakoutContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
            .padding(.horizontal, breakoutHorizontalPadding)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - 1. Asymmetric Chapter Opener

    private func chapterOpener(_ chapter: Chapter) -> some View {
        let isCompleted = store.completedChapterIds.contains(chapter.id)
        let isBookmarked = store.bookmarkedChapterIds.contains(chapter.id)

        return VStack(alignment: .leading, spacing: 18) {
            // Top eyebrow + chapter index plate
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(chapter.lyahTitle.isEmpty ? chapter.partNumber : "\(chapter.partNumber) · \(chapter.lyahTitle)")
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                    .foregroundStyle(palette.accent)
                    .textCase(.uppercase)

                Spacer(minLength: 8)

                if isCompleted {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.verified)
                            .accessibilityHidden(true)

                        Text("已精读")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.verified)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.verifiedTint, in: Capsule())
                    .accessibilityLabel("本章已精读完成")
                }
            }

            // Asymmetric Chinese serif display title & subtitle
            VStack(alignment: .leading, spacing: 10) {
                Text(chapter.title)
                    .font(EditorialFonts.displayTitle)
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                if !chapter.subtitle.isEmpty {
                    Text(chapter.subtitle)
                        .font(EditorialFonts.leadProse)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.trailing, isRegularWidth ? 44 : 0)

            // Optional Epigraph with left hairline rule
            if let epigraph = chapter.epigraph {
                HStack(alignment: .top, spacing: 14) {
                    Rectangle()
                        .fill(palette.accent.opacity(palette.isHighContrast ? 0.85 : 0.55))
                        .frame(width: 2.5)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("「\(epigraph.quote)」")
                            .font(.system(.callout, design: .serif).italic())
                            .foregroundStyle(palette.ink.opacity(0.92))
                            .lineSpacing(5)

                        if let source = epigraph.source, !source.isEmpty {
                            Text("— \(source)")
                                .font(EditorialFonts.footnote)
                                .foregroundStyle(palette.mutedInk)
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            // Metadata badges & primary reader actions
            EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                EditorialBadge(chapter.stageLabel, tone: .neutral)
                EditorialBadge(chapter.difficulty, tone: difficultyTone(chapter.difficulty))
                EditorialBadge("\(chapter.readingMinutes) 分钟精读", tone: .neutral, systemImage: "clock")

                Button {
                    store.toggleChapterBookmarked(chapter.id)
                } label: {
                    Label(
                        isBookmarked ? "已收藏" : "收藏本章",
                        systemImage: isBookmarked ? "bookmark.fill" : "bookmark"
                    )
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: isBookmarked ? palette.accent : nil))
                .accessibilityLabel(isBookmarked ? "取消收藏本章" : "收藏本章")

                Button {
                    if chapterIdOverride == nil {
                        store.activeChapterId = chapter.id
                    }
                    store.showScratchpad = true
                } label: {
                    Label(
                        hasSavedScratchpad ? "草稿纸 · 有笔记" : "Pencil 草稿纸",
                        systemImage: "pencil.tip.crop.circle"
                    )
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .accessibilityLabel("打开本章 Apple Pencil 草稿纸")

                Button {
                    store.toggleChapterCompleted(chapter.id, chapterTitle: chapter.title)
                } label: {
                    Label(
                        isCompleted ? "已完成精读" : "标记本章已读",
                        systemImage: isCompleted ? "checkmark.seal.fill" : "checkmark.seal"
                    )
                }
                .buttonStyle(
                    EditorialOutlineButtonStyle(
                        compact: true,
                        tint: isCompleted ? palette.verified : palette.accent
                    )
                )
                .accessibilityLabel(isCompleted ? "取消本章已完成标记" : "标记本章为已完成精读")
            }

            // Collapsible Learning Goals
            if !chapter.learningGoals.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                            isLearningGoalsExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "target")
                                .font(.subheadline)
                                .foregroundStyle(palette.accent)
                                .accessibilityHidden(true)

                            Text("本章研读目标")
                                .font(EditorialFonts.cardTitle)
                                .foregroundStyle(palette.ink)

                            EditorialBadge("\(chapter.learningGoals.count) 项", tone: .accent)

                            Spacer(minLength: 8)

                            Image(systemName: isLearningGoalsExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.mutedInk)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isLearningGoalsExpanded ? "折叠本章研读目标" : "展开本章研读目标")

                    if isLearningGoalsExpanded {
                        HairlineDivider()

                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(chapter.learningGoals.enumerated()), id: \.offset) { idx, goal in
                                HStack(alignment: .top, spacing: 10) {
                                    Text(String(format: "%02d", idx + 1))
                                        .font(EditorialFonts.monoNumeral)
                                        .foregroundStyle(palette.accent)
                                        .padding(.top, 2)

                                    Text(goal)
                                        .font(EditorialFonts.captionProse)
                                        .foregroundStyle(palette.secondaryInk)
                                        .lineSpacing(4)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(16)
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .fill(palette.folio)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
                )
            }

            HairlineDivider(structural: true)
                .padding(.top, 4)
        }
    }

    private func difficultyTone(_ difficulty: String) -> EditorialBadgeTone {
        if difficulty.contains("核心") || difficulty.contains("难点") {
            return .warn
        } else if difficulty.contains("进阶") {
            return .accent
        }
        return .verified
    }

    // MARK: - Compact Quick Section Jump Strip

    private func compactSectionStrip(_ chapter: Chapter, proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("本章小节导航")
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(chapter.sections.enumerated()), id: \.element.id) { idx, section in
                        Button {
                            scrollTargetSectionId = section.id
                            scrollToTarget(section.id, using: proxy)
                        } label: {
                            HStack(spacing: 5) {
                                Text(String(format: "%02d", idx + 1))
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(palette.accent)
                                Text(section.heading)
                                    .font(EditorialFonts.footnote)
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(palette.folio, in: Capsule())
                            .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("跳转至第 \(idx + 1) 节：\(section.heading)")
                    }
                }
            }
        }
    }

    // MARK: - 2. Chapter Section Items (Flattened for LazyVStack Virtualization)

    @ViewBuilder
    private func chapterSectionItems(_ section: ChapterSection, index: Int) -> some View {
        // Heading, lead, paragraphs, and keyPoints in prose measure
        proseContainer {
            VStack(alignment: .leading, spacing: 16) {
                EditorialSectionHeader(
                    eyebrow: "SECTION \(String(format: "%02d", index + 1))",
                    title: section.heading,
                    subtitle: nil
                )

                if let lead = section.lead, !lead.isEmpty {
                    Text(lead)
                        .font(EditorialFonts.leadProse)
                        .foregroundStyle(palette.ink.opacity(0.92))
                        .lineSpacing(6)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(Array(section.content.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(EditorialFonts.bodyProse)
                        .foregroundStyle(palette.ink.opacity(0.90))
                        .lineSpacing(7)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let keyPoints = section.keyPoints, !keyPoints.isEmpty {
                    keyPointsCallout(keyPoints)
                }
            }
            .padding(.top, index == 0 ? 0 : 10)
        }
        .id(section.id)

        // Breakout Plates: Imperative Contrast
        if let contrast = section.imperativeContrast {
            breakoutContainer {
                imperativeContrastPlate(contrast)
            }
        }

        // Breakout Plates: Equational Derivation
        if let derivation = section.derivation {
            breakoutContainer {
                derivationPlate(derivation)
            }
        }

        // Breakout Plates: Pitfall Callout
        if let pitfall = section.pitfall {
            breakoutContainer {
                PitfallCalloutView(pitfall: pitfall)
            }
        }

        // Breakout Plates: Primary Code Snippet
        if let code = section.code {
            breakoutContainer {
                CodePlateView(snippet: code)
            }
        }

        // Breakout Plates: Extra Code Snippets
        if let extraCodes = section.extraCodes, !extraCodes.isEmpty {
            ForEach(extraCodes) { extra in
                breakoutContainer {
                    CodePlateView(snippet: extra)
                }
            }
        }

        // Breakout Plates: Embedded Reduction Stepper
        if let reductionId = section.embedReduction,
           let scenario = repository.reductionScenario(id: reductionId) {
            breakoutContainer {
                embeddedReductionPlate(scenario)
            }
        }

        // Breakout Plates: Embedded Lottie Interactive Animation
        if let animationKey = section.embedAnimation {
            breakoutContainer {
                embeddedAnimationPlate(for: animationKey)
            }
        }
    }

    // MARK: - Section Sub-Plates

    private func keyPointsCallout(_ points: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "bookmark.square")
                    .font(.subheadline)
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text("本节要点")
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)
            }

            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(palette.accent)
                        .frame(width: 5, height: 5)
                        .padding(.top, 8)
                        .accessibilityHidden(true)
                    Text(point)
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }

    private func imperativeContrastPlate(_ contrast: ImperativeContrast) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                EditorialBadge("范式对照", tone: .accent, systemImage: "arrow.left.arrow.right")
                Text(contrast.title)
                    .font(EditorialFonts.subheading)
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 4)
            }

            if isRegularWidth {
                HStack(alignment: .top, spacing: 14) {
                    ChapterContrastCodePane(
                        label: contrast.imperativeLabel ?? "命令式写法",
                        code: contrast.imperative,
                        isHaskell: false
                    )
                    ChapterContrastCodePane(
                        label: "Haskell 纯函数式",
                        code: contrast.haskell,
                        isHaskell: true
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ChapterContrastCodePane(
                        label: contrast.imperativeLabel ?? "命令式写法",
                        code: contrast.imperative,
                        isHaskell: false
                    )
                    ChapterContrastCodePane(
                        label: "Haskell 纯函数式",
                        code: contrast.haskell,
                        isHaskell: true
                    )
                }
            }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lightbulb")
                    .font(.subheadline)
                    .foregroundStyle(palette.accent)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                Text(contrast.insight)
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(palette.accentTint)
            )
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }

    private func derivationPlate(_ derivation: SectionDerivation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                EditorialBadge("等式推导", tone: .accent, systemImage: "function")
                Text(derivation.title)
                    .font(EditorialFonts.subheading)
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 4)
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(derivation.steps.enumerated()), id: \.offset) { idx, step in
                    let highlightedExpr = HaskellSyntaxHighlighter.highlight(step.expression, onDarkWell: palette.isDark)
                    HStack(alignment: .top, spacing: 12) {
                        Text(String(format: "%02d", idx + 1))
                            .font(EditorialFonts.monoNumeral)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accent)
                            .frame(width: 26, height: 26)
                            .background(palette.accentTint, in: Circle())
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 5) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                Text(highlightedExpr)
                                    .font(EditorialFonts.codeInline)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .fill(palette.linen)
                            )

                            Text(step.note)
                                .font(EditorialFonts.footnote)
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(4)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("第 \(idx + 1) 步：\(step.expression)，说明：\(step.note)")
                }
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }

    private func embeddedReductionPlate(_ scenario: ReductionScenario) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                EditorialBadge("交互式归约图板 · \(scenario.num)", tone: .accent, systemImage: "arrow.triangle.branch")
                Text(scenario.title)
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)

                Spacer(minLength: 8)

                Button {
                    store.jumpToReduction(scenario.id)
                } label: {
                    Label("全屏实验台", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                .accessibilityLabel("在归约步进实验台打开 \(scenario.title)")
            }

            ReductionStepperView(scenario: scenario, compact: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 2, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 2, style: .continuous)
                .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.65 : 0.28), lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }

    private func embeddedAnimationPlate(for animationKey: String) -> some View {
        let resolved = resolveEmbeddedAnimation(for: animationKey)
        return LottieInteractivePlateView(
            name: resolved.lottieName,
            title: resolved.title,
            subtitle: resolved.subtitle,
            concepts: resolved.concepts,
            isDarkTheme: palette.isDark
        )
    }

    private func resolveEmbeddedAnimation(
        for key: String
    ) -> (lottieName: String, title: String, subtitle: String, concepts: [String]) {
        let lottieName: String
        let fallbackTitle: String
        let fallbackSubtitle: String
        let fallbackConcepts: [String]

        switch key {
        case "fold-reduction":
            lottieName = "fold_reduction_flow"
            fallbackTitle = "Fold 归约轨迹：foldr 与 foldl' 实时对比"
            fallbackSubtitle = "右结合构造括号 vs 严格滑动累加器"
            fallbackConcepts = ["foldr", "foldl'", "WHNF", "Thunk"]
        case "functor-applicative-monad":
            lottieName = "functor_applicative_monad"
            fallbackTitle = "Functor → Applicative → Monad 三重提升"
            fallbackSubtitle = "fmap · (<*>) · (>>=)"
            fallbackConcepts = ["Functor", "Applicative", "Monad", "Context"]
        case "zipper-navigation":
            lottieName = "zipper_tree_focus"
            fallbackTitle = "Zipper 二叉树焦点滑移与面包屑栈"
            fallbackSubtitle = "Focus Ring · Breadcrumbs 结构共享"
            fallbackConcepts = ["Zipper", "Breadcrumbs", "O(1) 局部更新"]
        default:
            if let direct = repository.lottieAnimations.first(where: {
                $0.id == key || $0.resourceName == key
            }) {
                return (direct.resourceName, direct.title, direct.subtitle, direct.concepts)
            }
            lottieName = "fold_reduction_flow"
            fallbackTitle = "等式归约与惰性求值示意"
            fallbackSubtitle = "Equational Reasoning · Call-by-Need"
            fallbackConcepts = ["Lazy Evaluation", "WHNF", "Thunk"]
        }

        if let manifest = repository.lottieAnimations.first(where: {
            $0.resourceName == lottieName
        }) {
            return (manifest.resourceName, manifest.title, manifest.subtitle, manifest.concepts)
        }
        return (lottieName, fallbackTitle, fallbackSubtitle, fallbackConcepts)
    }

    // MARK: - 3. Chapter Knowledge Appendix (Flattened for LazyVStack)

    @ViewBuilder
    private func knowledgeAppendixItems(chapter: Chapter, knowledge: ChapterKnowledge) -> some View {
        let hasExtensions = !knowledge.ghcExtensions.isEmpty
        let hasInsights = !knowledge.deepInsights.isEmpty
        let hasLinks = !knowledge.relatedReductionIds.isEmpty ||
            !knowledge.relatedTypeclassIds.isEmpty ||
            !chapter.hackageRefs.isEmpty

        if hasExtensions || hasInsights || hasLinks {
            proseContainer {
                EditorialSectionHeader(
                    eyebrow: "APPENDIX · 延伸典籍与生态联动",
                    title: "GHC 扩展、深度洞察与跨模块跳转",
                    subtitle: "结合 GHC User's Guide、HaskellWiki 经典讨论与站内交互模块巩固本章抽象。"
                )
            }

            if hasLinks {
                proseContainer {
                    crossLinksCard(chapter: chapter, knowledge: knowledge)
                }
            }

            if hasExtensions {
                breakoutContainer {
                    Text("GHC 语言扩展（GHC User's Guide）")
                        .font(EditorialFonts.subheading)
                        .foregroundStyle(palette.ink)
                }

                ForEach(knowledge.ghcExtensions) { ext in
                    breakoutContainer {
                        ghcExtensionCard(ext)
                    }
                }
            }

            if hasInsights {
                breakoutContainer {
                    Text("HaskellWiki 深度洞察")
                        .font(EditorialFonts.subheading)
                        .foregroundStyle(palette.ink)
                }

                ForEach(knowledge.deepInsights) { insight in
                    breakoutContainer {
                        deepInsightCard(insight)
                    }
                }
            }
        }
    }

    private func crossLinksCard(chapter: Chapter, knowledge: ChapterKnowledge) -> some View {
        let hackageItems = repository.hackageSignatures(for: chapter.hackageRefs)

        return VStack(alignment: .leading, spacing: 14) {
            if !knowledge.relatedReductionIds.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("关联归约步进场景")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)

                    EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(knowledge.relatedReductionIds, id: \.self) { reductionId in
                            let title = repository.reductionScenario(id: reductionId)?.shortTitle ?? reductionId
                            Button {
                                store.jumpToReduction(reductionId)
                            } label: {
                                Label(title, systemImage: "arrow.triangle.branch")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                            .accessibilityLabel("跳转至归约场景：\(title)")
                        }
                    }
                }
            }

            if !knowledge.relatedTypeclassIds.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("关联类型类图谱节点")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)

                    EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(knowledge.relatedTypeclassIds, id: \.self) { nodeId in
                            Button {
                                store.jumpToTypeclass(nodeId)
                            } label: {
                                Label(nodeId, systemImage: "point.3.connected.trianglepath.dotted")
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                            .accessibilityLabel("在类型类图谱中查看 \(nodeId)")
                        }
                    }
                }
            }

            if !hackageItems.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("本章核心 Hackage 签名")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)

                    EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(hackageItems) { sig in
                            Button {
                                store.jumpToHackage(query: sig.name)
                            } label: {
                                Text(sig.name)
                                    .font(EditorialFonts.codeCaption)
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                            .accessibilityLabel("在 Hackage 速查中查询 \(sig.name)")
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }

    private func ghcExtensionCard(_ ext: GhcExtensionItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                Text(ext.name)
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)

                EditorialBadge(ext.status, tone: ext.status.contains("默认") ? .verified : .neutral)
                EditorialBadge("Since \(ext.since)", tone: .neutral)
            }

            Text(ext.pragma)
                .font(EditorialFonts.codeCaption)
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .textSelection(.enabled)

            Text(ext.summary)
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)

            CodePlateView(
                title: "\(ext.name) 示例",
                code: ext.example
            )
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }

    private func deepInsightCard(_ insight: DeepInsightItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                EditorialBadge(insight.tag, tone: .accent)
                Text(insight.source)
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.mutedInk)
                Spacer(minLength: 4)
            }

            Text(insight.title)
                .font(EditorialFonts.cardTitle)
                .foregroundStyle(palette.ink)

            Text(insight.body)
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(6)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if let code = insight.code, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CodePlateView(
                    title: "示例代码",
                    code: code
                )
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }

    // MARK: - 4. Pitfalls Summary

    private func pitfallsSummarySection(_ pitfalls: [PitfallSummaryItem]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "PITFALLS RECAP",
                title: "本章高频易错点速览"
            )

            VStack(alignment: .leading, spacing: 10) {
                ForEach(pitfalls) { item in
                    HStack(alignment: .top, spacing: 0) {
                        Rectangle()
                            .fill(palette.warn)
                            .frame(width: 3)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(EditorialFonts.cardTitle)
                                .foregroundStyle(palette.ink)

                            Text(item.detail)
                                .font(EditorialFonts.captionProse)
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(5)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(palette.folio)
                    .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
                    )
                }
            }
        }
    }

    // MARK: - 6. Interactive Quizzes

    private func quizzesSection(_ quizzes: [QuizQuestion]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            EditorialSectionHeader(
                eyebrow: "CONCEPT CHECK · 随堂检验",
                title: "互动概念测验"
            ) {
                let correctCount = quizzes.filter { store.quizAnswers[$0.id] == $0.correctIndex }.count
                EditorialBadge(
                    "已答对 \(correctCount)/\(quizzes.count)",
                    tone: correctCount == quizzes.count ? .verified : .accent
                )
            }

            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(quizzes.enumerated()), id: \.element.id) { index, quiz in
                    ChapterQuizCardView(quiz: quiz, number: index + 1)
                }
            }
        }
    }

    // MARK: - 7. Interactive Exercises

    private func exercisesSection(chapterId: Int, exercises: [ChapterExercise]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            EditorialSectionHeader(
                eyebrow: "HANDS-ON EXERCISES · 动手实践",
                title: "章节实战练习"
            )

            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(exercises.enumerated()), id: \.offset) { idx, exercise in
                    ChapterExerciseCardView(
                        exercise: exercise,
                        number: idx + 1
                    )
                }
            }
        }
    }

    // MARK: - 9. Next Chapter Preview

    private func nextChapterPreviewCard(chapter: Chapter, previewText: String) -> some View {
        let nextChapter = repository.chapter(id: chapter.id + 1)

        return HStack(alignment: .top, spacing: 14) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                Text("下一章预告")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)

                if let nextChapter {
                    Text("第 \(nextChapter.formattedNumber) 章 · \(nextChapter.title)")
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(palette.ink)
                }

                Text(previewText)
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 14)
            .padding(.trailing, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }

    // MARK: - 10. Bottom Previous / Next Chapter Navigation Bar

    private func chapterFooterNavigation(_ chapter: Chapter) -> some View {
        let prevChapter = repository.chapter(id: chapter.id - 1)
        let nextChapter = repository.chapter(id: chapter.id + 1)
        let isCompleted = store.completedChapterIds.contains(chapter.id)

        return VStack(spacing: 16) {
            HairlineDivider(structural: true)

            if isRegularWidth {
                HStack(spacing: 14) {
                    footerNavButton(chapter: prevChapter, direction: .previous)

                    Button {
                        store.toggleChapterCompleted(chapter.id, chapterTitle: chapter.title)
                    } label: {
                        Label(
                            isCompleted ? "已精读" : "标记完成",
                            systemImage: isCompleted ? "checkmark.seal.fill" : "checkmark.seal"
                        )
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle())
                    .accessibilityLabel(isCompleted ? "取消本章完成标记" : "标记第 \(chapter.id) 章精读完成")

                    footerNavButton(chapter: nextChapter, direction: .next)
                }
            } else {
                VStack(spacing: 10) {
                    Button {
                        store.toggleChapterCompleted(chapter.id, chapterTitle: chapter.title)
                    } label: {
                        Label(
                            isCompleted ? "已完成本章精读" : "标记本章精读完成",
                            systemImage: isCompleted ? "checkmark.seal.fill" : "checkmark.seal"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle())

                    HStack(spacing: 10) {
                        footerNavButton(chapter: prevChapter, direction: .previous)
                        footerNavButton(chapter: nextChapter, direction: .next)
                    }
                }
            }
        }
    }

    private enum NavDirection {
        case previous
        case next
    }

    @ViewBuilder
    private func footerNavButton(chapter target: Chapter?, direction: NavDirection) -> some View {
        if let target {
            Button {
                navigateToChapter(target.id)
            } label: {
                HStack(spacing: 10) {
                    if direction == .previous {
                        Image(systemName: "arrow.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: direction == .previous ? .leading : .trailing, spacing: 3) {
                        Text(direction == .previous ? "上一章 · \(target.formattedNumber)" : "下一章 · \(target.formattedNumber)")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.mutedInk)

                        Text(target.title)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: direction == .previous ? .leading : .trailing)

                    if direction == .next {
                        Image(systemName: "arrow.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .fill(palette.folio)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel("\(direction == .previous ? "上一章" : "下一章")：第 \(target.id) 章 \(target.title)")
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 1)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Helpers

    private func navigateToChapter(_ targetId: Int) {
        let maxChapterId = max(repository.chapters.map(\.id).max() ?? 1, 1)
        let clamped = min(max(targetId, 1), maxChapterId)
        scrollTargetSectionId = nil
        if chapterIdOverride != nil {
            standaloneChapterId = clamped
        } else {
            store.jumpToChapter(clamped)
        }
    }

    private func refreshScratchpadStatus() {
        hasSavedScratchpad = ScratchpadStorage.hasSavedDrawing(for: effectiveChapterId)
    }
}

// MARK: - Isolated Subview: Contrast Code Pane

private struct ChapterContrastCodePane: View {
    let label: String
    let code: String
    let isHaskell: Bool

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var didCopy: Bool = false

    var body: some View {
        let rendered = isHaskell
            ? HaskellSyntaxHighlighter.highlight(code, onDarkWell: true)
            : AttributedString(code)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(label)
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(isHaskell ? palette.codeAccent : palette.codeMuted)

                Spacer(minLength: 4)

                Button {
                    copyCode()
                } label: {
                    Label(didCopy ? "已复制" : "复制", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(didCopy ? palette.codeAccent : palette.codeMuted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("复制\(label)代码")
            }

            ScrollView(.horizontal, showsIndicators: true) {
                Text(rendered)
                    .font(EditorialFonts.codeInline)
                    .foregroundStyle(palette.codeInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                .strokeBorder(
                    isHaskell ? palette.codeAccent.opacity(0.35) : Color.white.opacity(0.10),
                    lineWidth: 1
                )
        )
        .draggable(code)
    }

    private func copyCode() {
        UIPasteboard.general.string = code
        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
            didCopy = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    didCopy = false
                }
            }
        }
    }
}

// MARK: - Isolated Subview: Takeaways Checklist

private struct ChapterTakeawaysChecklistView: View {
    let chapterId: Int
    let takeaways: [String]

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var checkedKeys: Set<String> = []

    var body: some View {
        let checkedCount = takeaways.indices.filter {
            checkedKeys.contains("\(chapterId)::\($0)")
        }.count

        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "SELF-CHECK · 掌握度自测",
                title: "本章核心收获清单"
            ) {
                EditorialBadge(
                    "\(checkedCount) / \(takeaways.count)",
                    tone: checkedCount == takeaways.count ? .verified : .neutral
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(takeaways.enumerated()), id: \.offset) { idx, takeaway in
                    let key = "\(chapterId)::\(idx)"
                    let isChecked = checkedKeys.contains(key)

                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                            if isChecked {
                                checkedKeys.remove(key)
                            } else {
                                checkedKeys.insert(key)
                            }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                .font(.body)
                                .foregroundStyle(isChecked ? palette.verified : palette.mutedInk)
                                .padding(.top, 1)
                                .accessibilityHidden(true)

                            Text(takeaway)
                                .font(EditorialFonts.bodyProse)
                                .foregroundStyle(isChecked ? palette.secondaryInk : palette.ink)
                                .strikethrough(isChecked, color: palette.mutedInk)
                                .lineSpacing(5)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .fill(isChecked ? palette.verifiedTint : palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .strokeBorder(
                                    isChecked ? palette.verified.opacity(0.4) : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 1
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("收获项 \(idx + 1)：\(takeaway)，\(isChecked ? "已勾选掌握" : "未勾选")")
                    .accessibilityAddTraits(isChecked ? .isSelected : [])
                }
            }
        }
    }
}

// MARK: - Isolated Subview: Quiz Card

private struct ChapterQuizCardView: View {
    let quiz: QuizQuestion
    let number: Int

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showHint: Bool = false
    @State private var showCodeCheck: Bool = false
    @State private var copiedCheck: Bool = false

    private static let letters = ["A", "B", "C", "D", "E", "F"]

    var body: some View {
        let selectedIndex = store.quizAnswers[quiz.id]
        let isAnswered = selectedIndex != nil
        let isCorrect = selectedIndex == quiz.correctIndex

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                EditorialBadge("Q\(number)", tone: isAnswered ? (isCorrect ? .verified : .fault) : .accent)

                Text(quiz.question)
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(quiz.options.enumerated()), id: \.offset) { optIdx, optionText in
                    let isChosen = selectedIndex == optIdx
                    let isOptionCorrect = optIdx == quiz.correctIndex

                    let borderColor: Color = {
                        if isAnswered {
                            if isOptionCorrect { return palette.verified }
                            if isChosen && !isOptionCorrect { return palette.fault }
                        }
                        return palette.hairline
                    }()

                    let fillColor: Color = {
                        if isAnswered {
                            if isOptionCorrect { return palette.verifiedTint }
                            if isChosen && !isOptionCorrect { return palette.faultTint }
                        }
                        return palette.canvas
                    }()

                    Button {
                        let newlyCorrect = (optIdx == quiz.correctIndex) && (selectedIndex != quiz.correctIndex)
                        store.recordQuizAnswer(
                            optIdx,
                            for: quiz.id,
                            isCorrect: newlyCorrect ? true : nil
                        )
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            let letter = optIdx < Self.letters.count ? Self.letters[optIdx] : "\(optIdx + 1)"
                            Text(letter)
                                .font(EditorialFonts.monoBadge)
                                .fontWeight(.semibold)
                                .foregroundStyle(
                                    isAnswered && isOptionCorrect
                                        ? palette.verified
                                        : (isChosen ? palette.fault : palette.accent)
                                )
                                .frame(width: 24, height: 24)
                                .background(palette.folio, in: Circle())
                                .overlay(Circle().strokeBorder(borderColor, lineWidth: 1))

                            Text(optionText)
                                .font(EditorialFonts.codeInline)
                                .foregroundStyle(palette.ink)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 2)

                            Spacer(minLength: 6)

                            if isAnswered && isOptionCorrect {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(palette.verified)
                                    .accessibilityHidden(true)
                            } else if isAnswered && isChosen && !isOptionCorrect {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(palette.fault)
                                    .accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .fill(fillColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .strokeBorder(borderColor, lineWidth: (isChosen || (isAnswered && isOptionCorrect)) ? 1.5 : 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("选项 \(optIdx < Self.letters.count ? Self.letters[optIdx] : "\(optIdx + 1)")：\(optionText)")
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }

            // Action bar: Progressive Hint + Mental-Evaluation Expression Toggle + Retry
            EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                Button {
                    withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                        showHint.toggle()
                    }
                } label: {
                    Label(showHint ? "隐藏提示" : "渐进提示", systemImage: "lightbulb")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .accessibilityLabel(showHint ? "隐藏本题提示" : "显示本题提示")

                if let codeCheck = quiz.codeCheck, !codeCheck.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                            showCodeCheck.toggle()
                        }
                    } label: {
                        Label(showCodeCheck ? "收起推演式" : "心算推演表达式", systemImage: "function")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    .accessibilityLabel(showCodeCheck ? "收起心算推演表达式" : "展开心算推演表达式")
                }

                if isAnswered {
                    Button {
                        store.quizAnswers.removeValue(forKey: quiz.id)
                    } label: {
                        Label("重做", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                    .accessibilityLabel("清除本题作答记录")
                }
            }

            if showHint {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkle")
                        .font(.caption)
                        .foregroundStyle(palette.warn)
                        .padding(.top, 3)
                        .accessibilityHidden(true)
                    Text("提示：\(quiz.hint)")
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(4)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.warnTint, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            }

            if showCodeCheck, let codeCheck = quiz.codeCheck, !codeCheck.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack(spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(HaskellSyntaxHighlighter.highlight(codeCheck, onDarkWell: true))
                            .font(EditorialFonts.codeInline)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Button {
                        UIPasteboard.general.string = codeCheck
                        copiedCheck = true
                        Task {
                            try? await Task.sleep(nanoseconds: 1_500_000_000)
                            await MainActor.run { copiedCheck = false }
                        }
                    } label: {
                        Label(copiedCheck ? "已复制" : "复制", systemImage: copiedCheck ? "checkmark" : "doc.on.doc")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(copiedCheck ? palette.codeAccent : palette.codeMuted)
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            }

            if isAnswered {
                VStack(alignment: .leading, spacing: 6) {
                    Label(
                        isCorrect ? "回答正确" : "再对照一下解析",
                        systemImage: isCorrect ? "checkmark.seal.fill" : "info.circle.fill"
                    )
                    .font(EditorialFonts.captionProse)
                    .fontWeight(.semibold)
                    .foregroundStyle(isCorrect ? palette.verified : palette.fault)

                    Text(quiz.explanation)
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.ink.opacity(0.92))
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                        .fill(isCorrect ? palette.verifiedTint : palette.faultTint)
                )
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }
}

// MARK: - Isolated Subview: Exercise Card

private struct ChapterExerciseCardView: View {
    let exercise: ChapterExercise
    let number: Int

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var showHint: Bool = false
    @State private var showSolution: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                EditorialBadge("练习 \(number)", tone: .accent, systemImage: "chevron.left.forwardslash.chevron.right")
                Text(exercise.prompt)
                    .font(EditorialFonts.bodyProse)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                    .foregroundStyle(palette.ink)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }

            EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                Button {
                    withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                        showHint.toggle()
                    }
                } label: {
                    Label(showHint ? "隐藏思路提示" : "查看思路提示", systemImage: "lightbulb")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                Button {
                    withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                        showSolution.toggle()
                    }
                } label: {
                    Label(showSolution ? "收起参考解答" : "展开参考解答", systemImage: showSolution ? "eye.slash" : "eye")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
            }

            if showHint {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill")
                        .font(.caption)
                        .foregroundStyle(palette.warn)
                        .padding(.top, 3)
                        .accessibilityHidden(true)
                    Text(exercise.hint)
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(5)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.warnTint, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            }

            if showSolution {
                CodePlateView(
                    title: "参考解答",
                    code: exercise.solution
                )
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
    }
}

// MARK: - Isolated Subview: Study Notes & Pencil Scratchpad

private struct ChapterNotesSectionView: View {
    let chapterId: Int
    let hasSavedScratchpad: Bool
    let onOpenScratchpad: () -> Void

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    @State private var draftNote: String = ""
    @State private var syncTask: Task<Void, Never>? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                eyebrow: "MARGINALIA · 学习笔记与手写演算",
                title: "学习笔记 & Apple Pencil 草稿纸",
                subtitle: "文字笔记支持 Apple Pencil 随手写（Scribble）自动转文字；需要画归约树与类型图时可打开全屏草稿纸。"
            ) {
                Button(action: onOpenScratchpad) {
                    Label(
                        hasSavedScratchpad ? "继续手写草稿" : "打开草稿纸",
                        systemImage: "scribble.variable"
                    )
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .accessibilityLabel("打开第 \(chapterId) 章 Apple Pencil 草稿纸")
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $draftNote)
                    .font(EditorialFonts.bodyProse)
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 150)
                    .padding(12)
                    .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")

                if draftNote.isEmpty {
                    Text("在此记录你对本章的理解、类型推导心得或疑问（支持 Apple Pencil Scribble 手写输入）…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.mutedInk)
                        .padding(.horizontal, 17)
                        .padding(.vertical, 20)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
            )

            HStack(spacing: 10) {
                Image(systemName: hasSavedScratchpad ? "checkmark.circle.fill" : "applepencil")
                    .font(.caption)
                    .foregroundStyle(hasSavedScratchpad ? palette.verified : palette.mutedInk)
                    .accessibilityHidden(true)

                Text(
                    hasSavedScratchpad
                        ? "本章已保存 Apple Pencil 手写草稿"
                        : "手写草稿纸按章节独立持久保存，支持导出 PNG"
                )
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.mutedInk)

                Spacer(minLength: 4)

                if !draftNote.isEmpty {
                    Text("\(draftNote.count) 字")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
        .onAppear {
            draftNote = store.chapterNotes[chapterId] ?? ""
        }
        .onChange(of: chapterId) { oldChapterId, newChapterId in
            syncTask?.cancel()
            store.saveChapterNote(draftNote, for: oldChapterId)
            draftNote = store.chapterNotes[newChapterId] ?? ""
        }
        .onChange(of: draftNote) { _, newValue in
            syncTask?.cancel()
            let targetChapter = chapterId
            syncTask = Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    store.saveChapterNote(newValue, for: targetChapter)
                }
            }
        }
        .onDisappear {
            syncTask?.cancel()
            store.saveChapterNote(draftNote, for: chapterId)
        }
    }
}

// MARK: - Editorial Wrapping Layout (iPadOS 16+)

private struct EditorialWrapLayout: Layout {
    var horizontalSpacing: CGFloat = 8
    var verticalSpacing: CGFloat = 8

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
            maxUsedWidth = max(maxUsedWidth, currentX - horizontalSpacing)
        }

        let finalWidth = maxWidth.isFinite ? maxWidth : maxUsedWidth
        return CGSize(width: finalWidth, height: currentY + rowHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(size)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }
    }
}
