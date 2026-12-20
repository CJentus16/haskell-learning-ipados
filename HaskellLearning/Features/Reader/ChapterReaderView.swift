import SwiftUI
import UIKit

// MARK: - Chapter Reader View (Apple Books + Craft + Apple Developer Docs)

public struct ChapterReaderView: View {
    private let chapterIdOverride: Int?
    @Binding private var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var standaloneChapterId: Int?
    @State private var isLearningGoalsExpanded: Bool = true
    @State private var hasSavedScratchpad: Bool = false
    @State private var readingProgress: Double = 0
    @State private var activeSectionId: String? = nil
    @State private var isWideDetail: Bool = true

    @State private var showAppearancePopover: Bool = false
    @State private var showOutlinePopover: Bool = false
    @State private var showLocalScratchpad: Bool = false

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

    private var proseMaxWidth: CGFloat {
        store.readerColumnMaxWidth
    }

    private var breakoutMaxWidth: CGFloat {
        min(store.readerColumnMaxWidth + 96, EditorialMetrics.breakoutMaxWidth)
    }

    private var proseHorizontalPadding: CGFloat {
        isRegularWidth ? 44 : 20
    }

    private var breakoutHorizontalPadding: CGFloat {
        isRegularWidth ? 32 : 16
    }

    private var fontScale: ReaderFontScale {
        store.readerFontScale
    }

    private var useSerif: Bool {
        store.readerUseSerif
    }

    private var bodyCodePointSize: CGFloat {
        max(12.5, fontScale.codePointSize - 0.5)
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
                VStack(spacing: 14) {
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
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width >= 720
        } action: { wide in
            if isWideDetail != wide {
                isWideDetail = wide
            }
        }
        .toolbar {
            readerToolbarContent
        }
        .sheet(isPresented: $showLocalScratchpad) {
            PencilScratchpadView(chapterId: effectiveChapterId)
                .presentationDetents([.large])
        }
        .onAppear {
            refreshScratchpadStatus()
            if activeSectionId == nil {
                activeSectionId = activeChapter?.sections.first?.id
            }
        }
        .onChange(of: effectiveChapterId) { _, _ in
            readingProgress = 0
            activeSectionId = activeChapter?.sections.first?.id
            refreshScratchpadStatus()
        }
        .onChange(of: store.showScratchpad) { _, isPresented in
            if !isPresented {
                refreshScratchpadStatus()
            }
        }
        .onChange(of: showLocalScratchpad) { _, isPresented in
            if !isPresented {
                refreshScratchpadStatus()
            }
        }
    }

    // MARK: - Native iPadOS Reader Toolbar (Zero Web-Style In-Page Button Rows)

    @ToolbarContentBuilder
    private var readerToolbarContent: some ToolbarContent {
        if let chapter = activeChapter {
            let isBookmarked = store.bookmarkedChapterIds.contains(chapter.id)
            let isCompleted = store.completedChapterIds.contains(chapter.id)

            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showOutlinePopover.toggle()
                } label: {
                    Image(systemName: "list.bullet.indent")
                        .foregroundStyle(showOutlinePopover ? palette.accent : palette.ink)
                }
                .hoverEffect(.highlight)
                .accessibilityLabel("本章大纲与小节跳转")
                .help("本章大纲")
                .popover(isPresented: $showOutlinePopover, arrowEdge: .top) {
                    ReaderOutlinePopoverView(
                        chapter: chapter,
                        hasAppendix: hasAppendixContent(chapter: chapter, knowledge: activeKnowledge),
                        readingProgress: readingProgress,
                        activeSectionId: activeSectionId ?? scrollTargetSectionId,
                        onJump: { targetId in
                            showOutlinePopover = false
                            activeSectionId = targetId
                            scrollTargetSectionId = targetId
                        }
                    )
                    .environment(\.editorialPalette, palette)
                }

                Button {
                    showAppearancePopover.toggle()
                } label: {
                    Image(systemName: "textformat.size")
                        .foregroundStyle(showAppearancePopover ? palette.accent : palette.ink)
                }
                .hoverEffect(.highlight)
                .accessibilityLabel("阅读外观与排版设置")
                .help("外观与排版 (aA)")
                .popover(isPresented: $showAppearancePopover, arrowEdge: .top) {
                    ReaderAppearancePopoverView()
                        .environment(store)
                        .environment(\.editorialPalette, palette)
                }

                Button {
                    openScratchpad(for: chapter.id)
                } label: {
                    Image(systemName: hasSavedScratchpad ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
                        .foregroundStyle(hasSavedScratchpad ? palette.accent : palette.ink)
                }
                .hoverEffect(.highlight)
                .accessibilityLabel(hasSavedScratchpad ? "打开本章 Apple Pencil 草稿纸（已有笔记）" : "打开本章 Apple Pencil 草稿纸")
                .help("Apple Pencil 草稿纸")

                Menu {
                    Button {
                        store.toggleChapterBookmarked(chapter.id)
                    } label: {
                        Label(
                            isBookmarked ? "取消收藏本章" : "收藏本章",
                            systemImage: isBookmarked ? "bookmark.fill" : "bookmark"
                        )
                    }

                    Button {
                        store.toggleChapterCompleted(chapter.id, chapterTitle: chapter.title)
                    } label: {
                        Label(
                            isCompleted ? "取消已精读标记" : "标记本章已精读",
                            systemImage: isCompleted ? "checkmark.circle.fill" : "checkmark.circle"
                        )
                    }

                    Divider()

                    Button {
                        openWindow(id: "chapter-window", value: chapter.id)
                    } label: {
                        Label("在新窗口中精读", systemImage: "macwindow.badge.plus")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(palette.ink)
                }
                .hoverEffect(.highlight)
                .accessibilityLabel("更多章节操作：收藏、标记已读与新窗口")
                .help("更多章节操作")
            }
        }
    }

    // MARK: - Main ScrollViewReader Canvas + Top 2pt Reading Progress Hairline

    private func chapterScrollCanvas(_ chapter: Chapter) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .center, spacing: 30) {
                    // Top scroll anchor
                    Color.clear
                        .frame(height: 1)
                        .id(topAnchorId(for: chapter.id))

                    // 1. Editorial Book Chapter Opener
                    proseContainer {
                        chapterOpener(chapter)
                    }

                    // 2. Main Sections — flattened inside LazyVStack for lazy materialization
                    ForEach(Array(chapter.sections.enumerated()), id: \.element.id) { index, section in
                        chapterSectionItems(section, index: index, totalSections: chapter.sections.count)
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
                        .id(anchorId("pitfalls", chapterId: chapter.id))
                    }

                    // 5. Takeaways Self-Check Checklist (isolated state)
                    if let takeaways = chapter.takeaways, !takeaways.isEmpty {
                        proseContainer {
                            ChapterTakeawaysChecklistView(
                                chapterId: chapter.id,
                                takeaways: takeaways,
                                fontScale: fontScale,
                                useSerif: useSerif
                            )
                        }
                        .id(anchorId("takeaways", chapterId: chapter.id))
                    }

                    // 6. Interactive Quizzes (isolated card state)
                    if !chapter.quizzes.isEmpty {
                        breakoutContainer {
                            quizzesSection(chapter.quizzes)
                        }
                        .id(anchorId("quizzes", chapterId: chapter.id))
                    }

                    // 7. Interactive Exercises (isolated card state)
                    if !chapter.exercises.isEmpty {
                        breakoutContainer {
                            exercisesSection(exercises: chapter.exercises)
                        }
                        .id(anchorId("exercises", chapterId: chapter.id))
                    }

                    // 8. Per-Chapter Study Notes & Apple Pencil Scratchpad (isolated editor state)
                    proseContainer {
                        ChapterNotesSectionView(
                            chapterId: chapter.id,
                            hasSavedScratchpad: hasSavedScratchpad,
                            fontScale: fontScale,
                            useSerif: useSerif,
                            onOpenScratchpad: {
                                openScratchpad(for: chapter.id)
                            }
                        )
                    }
                    .id(anchorId("notes", chapterId: chapter.id))

                    // 9. Next Chapter Preview
                    if let preview = chapter.nextChapterPreview, !preview.isEmpty {
                        proseContainer {
                            nextChapterPreviewCard(chapter: chapter, previewText: preview)
                        }
                    }

                    // 10. Editorial Spread Previous / Next Chapter Footer
                    proseContainer {
                        chapterFooterNavigation(chapter)
                    }
                }
                .padding(.top, isRegularWidth ? 36 : 20)
                .padding(.bottom, 76)
                .frame(maxWidth: .infinity)
            }
            .modifier(ReaderScrollProgressModifier(progress: $readingProgress))
            .modifier(ReaderSoftScrollEdgeModifier())
            .background(palette.canvas)
            .overlay(alignment: .top) {
                ReaderProgressHairline(progress: readingProgress)
            }
            .onChange(of: scrollTargetSectionId) { _, targetId in
                guard let targetId, !targetId.isEmpty else { return }
                activeSectionId = targetId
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

    private func anchorId(_ slug: String, chapterId: Int) -> String {
        "chapter-\(chapterId)-\(slug)"
    }

    private func hasAppendixContent(chapter: Chapter, knowledge: ChapterKnowledge?) -> Bool {
        guard let knowledge else { return !chapter.hackageRefs.isEmpty }
        return !knowledge.ghcExtensions.isEmpty
            || !knowledge.deepInsights.isEmpty
            || !knowledge.relatedReductionIds.isEmpty
            || !knowledge.relatedTypeclassIds.isEmpty
            || !chapter.hackageRefs.isEmpty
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

    private func openScratchpad(for chapterId: Int) {
        if chapterIdOverride != nil {
            showLocalScratchpad = true
        } else {
            store.activeChapterId = chapterId
            store.showScratchpad = true
        }
    }

    // MARK: - Centered Editorial Measure Containers

    private func proseContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: proseMaxWidth, alignment: .leading)
            .padding(.horizontal, proseHorizontalPadding)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func breakoutContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: breakoutMaxWidth, alignment: .leading)
            .padding(.horizontal, breakoutHorizontalPadding)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - 1. Editorial Book Chapter Opener (Zero Pill Pile, Zero Web Button Row)

    private func chapterOpener(_ chapter: Chapter) -> some View {
        let isCompleted = store.completedChapterIds.contains(chapter.id)

        return VStack(alignment: .leading, spacing: 22) {
            // Quiet small-caps editorial kicker line (middle-dot separated, no pill soup)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(chapterKickerText(chapter))
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                    .foregroundStyle(palette.mutedInk)
                    .tracking(0.3)

                if isCompleted {
                    Text("·")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)

                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                        Text("已精读")
                            .font(EditorialFonts.monoNumeral)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.verified)
                    .accessibilityLabel("本章已精读完成")
                }

                Spacer(minLength: 4)
            }

            // Expressive Book Title + Calm Lead Deck
            VStack(alignment: .leading, spacing: 12) {
                EditorialInlineText(
                    chapter.title,
                    font: EditorialFonts.readerTitle(scale: fontScale, useSerif: useSerif),
                    color: palette.ink,
                    codePointSize: round(24 * fontScale.scaleFactor),
                    lineSpacing: 4,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

                if !chapter.subtitle.isEmpty {
                    EditorialInlineText(
                        chapter.subtitle,
                        font: EditorialFonts.readerLead(scale: fontScale, useSerif: false),
                        color: palette.secondaryInk,
                        codePointSize: max(14, fontScale.codePointSize),
                        lineSpacing: 6,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Refined Book Pull-Quote Epigraph (2pt hairline bar, zero box chrome)
            if let epigraph = chapter.epigraph {
                HStack(alignment: .top, spacing: 14) {
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(palette.accent.opacity(palette.isHighContrast ? 0.85 : 0.50))
                        .frame(width: 2)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 6) {
                        EditorialInlineText(
                            "「\(epigraph.quote)」",
                            font: .system(size: round(16.5 * fontScale.scaleFactor), weight: .regular, design: .serif).italic(),
                            color: palette.ink.opacity(0.86),
                            codePointSize: bodyCodePointSize,
                            lineSpacing: 6,
                            showCodeBackground: false
                        )
                        .fixedSize(horizontal: false, vertical: true)

                        if let source = epigraph.source, !source.isEmpty {
                            Text("— \(source)")
                                .font(EditorialFonts.footnote)
                                .foregroundStyle(palette.mutedInk)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            // Collapsible Editorial Book Preface: Learning Objectives (Zero heavy outer box)
            if !chapter.learningGoals.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HairlineDivider()

                    Button {
                        if reduceMotion {
                            isLearningGoalsExpanded.toggle()
                        } else {
                            withAnimation(EditorialMotion.snappy) {
                                isLearningGoalsExpanded.toggle()
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Text("本章研读目标")
                                .font(EditorialFonts.footnote.weight(.semibold))
                                .foregroundStyle(palette.ink)

                            Text("\(chapter.learningGoals.count) 项")
                                .font(EditorialFonts.monoNumeral)
                                .foregroundStyle(palette.mutedInk)

                            Spacer(minLength: 8)

                            Image(systemName: isLearningGoalsExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.mutedInk)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isLearningGoalsExpanded ? "折叠本章研读目标" : "展开本章研读目标")

                    if isLearningGoalsExpanded {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(chapter.learningGoals.enumerated()), id: \.offset) { idx, goal in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(String(format: "%02d", idx + 1))
                                        .font(EditorialFonts.monoNumeral)
                                        .foregroundStyle(palette.accent)
                                        .frame(width: 20, alignment: .leading)
                                        .accessibilityHidden(true)

                                    EditorialInlineText(
                                        goal,
                                        font: .system(
                                            size: max(14.5, fontScale.bodyPointSize - 1.5),
                                            weight: .regular,
                                            design: useSerif ? .serif : .default
                                        ),
                                        color: palette.secondaryInk,
                                        codePointSize: max(12.5, bodyCodePointSize - 0.5),
                                        lineSpacing: 5
                                    )
                                    .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(.bottom, 16)
                    }

                    HairlineDivider(structural: true)
                }
                .padding(.top, 4)
            } else {
                HairlineDivider(structural: true)
                    .padding(.top, 4)
            }
        }
    }

    private func chapterKickerText(_ chapter: Chapter) -> String {
        var parts: [String] = [
            "第 \(chapter.formattedNumber) 章",
            chapter.stageLabel,
            chapter.difficulty,
            "\(chapter.readingMinutes) 分钟精读"
        ]
        parts.removeAll { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return parts.joined(separator: " · ")
    }

    // MARK: - 2. Chapter Section Items (Flattened for LazyVStack Virtualization)

    @ViewBuilder
    private func chapterSectionItems(_ section: ChapterSection, index: Int, totalSections: Int) -> some View {
        // Heading, lead, prose paragraphs, and keyPoints in centered editorial column
        proseContainer {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(String(format: "%02d", index + 1))
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)

                    EditorialInlineText(
                        section.heading,
                        font: EditorialFonts.readerHeading(scale: fontScale, useSerif: useSerif),
                        color: palette.ink,
                        codePointSize: round(18 * fontScale.scaleFactor),
                        lineSpacing: 4,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                    HairlineDivider()
                        .padding(.top, 4)
                }

                if let lead = section.lead, !lead.isEmpty {
                    EditorialInlineText(
                        lead,
                        font: EditorialFonts.readerLead(scale: fontScale, useSerif: useSerif),
                        color: palette.ink.opacity(0.90),
                        codePointSize: fontScale.codePointSize,
                        lineSpacing: fontScale.lineSpacing
                    )
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(Array(section.content.enumerated()), id: \.offset) { _, paragraph in
                    EditorialInlineText(
                        paragraph,
                        font: EditorialFonts.readerBody(scale: fontScale, useSerif: useSerif),
                        color: palette.ink.opacity(0.90),
                        codePointSize: bodyCodePointSize,
                        lineSpacing: fontScale.lineSpacing
                    )
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                }

                if let keyPoints = section.keyPoints, !keyPoints.isEmpty {
                    keyPointsCallout(keyPoints)
                        .padding(.top, 4)
                }
            }
            .padding(.top, index == 0 ? 4 : 16)
        }
        .id(section.id)
        .onAppear {
            activeSectionId = section.id
            if #unavailable(iOS 18.0) {
                let estimated = Double(index + 1) / Double(max(totalSections, 1))
                readingProgress = max(readingProgress, min(1.0, estimated))
            }
        }

        // Imperative Contrast Plate
        if let contrast = section.imperativeContrast {
            breakoutContainer {
                imperativeContrastPlate(contrast)
            }
        }

        // Equational Derivation Plate
        if let derivation = section.derivation {
            proseContainer {
                derivationPlate(derivation)
            }
        }

        // Pitfall Callout
        if let pitfall = section.pitfall {
            proseContainer {
                PitfallCalloutView(pitfall: pitfall)
            }
        }

        // Primary Code Plate
        if let code = section.code {
            proseContainer {
                CodePlateView(
                    snippet: code,
                    codeFont: EditorialFonts.readerCode(scale: fontScale)
                )
            }
        }

        // Extra Code Plates
        if let extraCodes = section.extraCodes, !extraCodes.isEmpty {
            ForEach(extraCodes) { extra in
                proseContainer {
                    CodePlateView(
                        snippet: extra,
                        codeFont: EditorialFonts.readerCode(scale: fontScale)
                    )
                }
            }
        }

        // Calm Native Reduction Lab Handoff Callout (ultra-fast reading flow)
        if let reductionId = section.embedReduction,
           let scenario = repository.reductionScenario(id: reductionId) {
            proseContainer {
                reductionHandoffCard(scenario)
            }
        }
    }

    // MARK: - Editorial Section Plates (Tonal Surfaces — Zero Heavy CSS Borders)

    private func keyPointsCallout(_ points: [String]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 10) {
                Text("本节要点")
                    .font(EditorialFonts.footnote.weight(.semibold))
                    .foregroundStyle(palette.accent)

                ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("•")
                            .font(EditorialFonts.captionProse.weight(.bold))
                            .foregroundStyle(palette.accent.opacity(0.75))
                            .accessibilityHidden(true)

                        EditorialInlineText(
                            point,
                            font: .system(
                                size: max(14.5, fontScale.bodyPointSize - 1.5),
                                weight: .regular,
                                design: useSerif ? .serif : .default
                            ),
                            color: palette.secondaryInk,
                            codePointSize: max(12.5, bodyCodePointSize - 0.5),
                            lineSpacing: 5
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
    }

    private func imperativeContrastPlate(_ contrast: ImperativeContrast) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("范式对照")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)

                EditorialInlineText(
                    contrast.title,
                    font: EditorialFonts.cardTitle,
                    color: palette.ink,
                    codePointSize: 14,
                    lineSpacing: 3,
                    showCodeBackground: false
                )
            }

            if isWideDetail {
                HStack(alignment: .top, spacing: 12) {
                    ChapterContrastCodePane(
                        label: contrast.imperativeLabel ?? "命令式写法",
                        code: contrast.imperative,
                        isHaskell: false,
                        codeFont: EditorialFonts.readerCode(scale: fontScale)
                    )
                    ChapterContrastCodePane(
                        label: "Haskell 纯函数式",
                        code: contrast.haskell,
                        isHaskell: true,
                        codeFont: EditorialFonts.readerCode(scale: fontScale)
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ChapterContrastCodePane(
                        label: contrast.imperativeLabel ?? "命令式写法",
                        code: contrast.imperative,
                        isHaskell: false,
                        codeFont: EditorialFonts.readerCode(scale: fontScale)
                    )
                    ChapterContrastCodePane(
                        label: "Haskell 纯函数式",
                        code: contrast.haskell,
                        isHaskell: true,
                        codeFont: EditorialFonts.readerCode(scale: fontScale)
                    )
                }
            }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(palette.accent)
                    .padding(.top, 3)
                    .accessibilityHidden(true)

                EditorialInlineText(
                    contrast.insight,
                    font: EditorialFonts.captionProse,
                    color: palette.secondaryInk,
                    codePointSize: max(12.5, bodyCodePointSize - 0.5),
                    lineSpacing: 5
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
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
    }

    private func derivationPlate(_ derivation: SectionDerivation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("等式推导 · EQUATIONAL REASONING")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)

                EditorialInlineText(
                    derivation.title,
                    font: EditorialFonts.cardTitle,
                    color: palette.ink,
                    codePointSize: 14,
                    lineSpacing: 3,
                    showCodeBackground: false
                )
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(derivation.steps.enumerated()), id: \.offset) { idx, step in
                    let highlightedExpr = HaskellSyntaxHighlighter.highlight(step.expression, onDarkWell: palette.isDark)

                    HStack(alignment: .top, spacing: 12) {
                        Text(String(format: "%02d", idx + 1))
                            .font(EditorialFonts.monoNumeral)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accent)
                            .frame(width: 24, height: 24)
                            .background(palette.accentTint, in: Circle())
                            .padding(.top, 3)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 5) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                Text(highlightedExpr)
                                    .font(EditorialFonts.readerCode(scale: fontScale))
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .fill(palette.codeWell)
                            )

                            EditorialInlineText(
                                step.note,
                                font: EditorialFonts.footnote,
                                color: palette.secondaryInk,
                                codePointSize: max(12, bodyCodePointSize - 1),
                                lineSpacing: 4
                            )
                            .fixedSize(horizontal: false, vertical: true)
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
    }

    private func reductionHandoffCard(_ scenario: ReductionScenario) -> some View {
        let primaryVariant = scenario.variants.first
        let totalSteps = primaryVariant?.steps.count ?? 0

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Label("交互式归约推演 · \(scenario.num)", systemImage: "arrow.triangle.branch")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)

                Spacer(minLength: 8)

                if totalSteps > 0 {
                    Text("\(totalSteps) 步等式展开")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.mutedInk)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                EditorialInlineText(
                    scenario.title,
                    font: EditorialFonts.cardTitle,
                    color: palette.ink,
                    codePointSize: 14.5,
                    lineSpacing: 3,
                    showCodeBackground: false
                )

                if !scenario.tagline.isEmpty {
                    EditorialInlineText(
                        scenario.tagline,
                        font: EditorialFonts.captionProse,
                        color: palette.secondaryInk,
                        codePointSize: 13,
                        lineSpacing: 4
                    )
                }
            }

            if let expr = primaryVariant?.expression, !expr.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(HaskellSyntaxHighlighter.highlight(expr, onDarkWell: palette.isDark))
                        .font(EditorialFonts.readerCode(scale: fontScale))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                        .fill(palette.codeWell)
                )
            }

            HStack {
                Spacer()
                Button {
                    store.jumpToReduction(scenario.id)
                } label: {
                    HStack(spacing: 6) {
                        Text("在归约步进中推演")
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .accessibilityLabel("在归约步进实验台推演 \(scenario.title)")
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.55 : 0.16), lineWidth: palette.isHighContrast ? 1.25 : 0.75)
        )
    }

    // MARK: - 3. Chapter Knowledge Appendix (Flattened for LazyVStack)

    @ViewBuilder
    private func knowledgeAppendixItems(chapter: Chapter, knowledge: ChapterKnowledge) -> some View {
        let hasExtensions = !knowledge.ghcExtensions.isEmpty
        let hasInsights = !knowledge.deepInsights.isEmpty
        let hasLinks = !knowledge.relatedReductionIds.isEmpty
            || !knowledge.relatedTypeclassIds.isEmpty
            || !chapter.hackageRefs.isEmpty

        if hasExtensions || hasInsights || hasLinks {
            proseContainer {
                EditorialSectionHeader(
                    eyebrow: "APPENDIX · 延伸典籍与生态联动",
                    title: "GHC 扩展、深度洞察与跨模块跳转",
                    subtitle: "结合 GHC User's Guide、HaskellWiki 经典讨论与站内交互模块巩固本章抽象。"
                )
                .padding(.top, 12)
            }
            .id(anchorId("appendix", chapterId: chapter.id))

            if hasLinks {
                proseContainer {
                    crossLinksCard(chapter: chapter, knowledge: knowledge)
                }
            }

            if hasExtensions {
                proseContainer {
                    Text("GHC 语言扩展")
                        .font(EditorialFonts.subheading)
                        .foregroundStyle(palette.ink)
                }

                ForEach(knowledge.ghcExtensions) { ext in
                    proseContainer {
                        ghcExtensionCard(ext)
                    }
                }
            }

            if hasInsights {
                proseContainer {
                    Text("HaskellWiki 深度洞察")
                        .font(EditorialFonts.subheading)
                        .foregroundStyle(palette.ink)
                }

                ForEach(knowledge.deepInsights) { insight in
                    proseContainer {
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
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
    }

    private func ghcExtensionCard(_ ext: GhcExtensionItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ext.name)
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                Text("\(ext.status) · Since \(ext.since)")
                    .font(EditorialFonts.monoNumeral)
                    .foregroundStyle(ext.status.contains("默认") ? palette.verified : palette.mutedInk)
            }

            Text(ext.pragma)
                .font(EditorialFonts.codeCaption)
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .textSelection(.enabled)

            EditorialInlineText(
                ext.summary,
                font: EditorialFonts.captionProse,
                color: palette.secondaryInk,
                codePointSize: max(12.5, bodyCodePointSize - 0.5),
                lineSpacing: 5
            )
            .fixedSize(horizontal: false, vertical: true)

            CodePlateView(
                title: "\(ext.name) 示例",
                code: ext.example,
                codeFont: EditorialFonts.readerCode(scale: fontScale)
            )
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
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

            EditorialInlineText(
                insight.title,
                font: EditorialFonts.cardTitle,
                color: palette.ink,
                codePointSize: 14.5,
                lineSpacing: 3,
                showCodeBackground: false
            )

            EditorialInlineText(
                insight.body,
                font: EditorialFonts.readerBody(scale: fontScale, useSerif: useSerif),
                color: palette.secondaryInk,
                codePointSize: bodyCodePointSize,
                lineSpacing: fontScale.lineSpacing
            )
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)

            if let code = insight.code, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CodePlateView(
                    title: "示例代码",
                    code: code,
                    codeFont: EditorialFonts.readerCode(scale: fontScale)
                )
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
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

                        VStack(alignment: .leading, spacing: 5) {
                            EditorialInlineText(
                                item.title,
                                font: EditorialFonts.cardTitle,
                                color: palette.ink,
                                codePointSize: 14,
                                lineSpacing: 3,
                                showCodeBackground: false
                            )

                            EditorialInlineText(
                                item.detail,
                                font: EditorialFonts.captionProse,
                                color: palette.secondaryInk,
                                codePointSize: max(12.5, bodyCodePointSize - 0.5),
                                lineSpacing: 5
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(palette.folio)
                    .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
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

            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(quizzes.enumerated()), id: \.element.id) { index, quiz in
                    ChapterQuizCardView(
                        quiz: quiz,
                        number: index + 1,
                        fontScale: fontScale
                    )
                }
            }
        }
    }

    // MARK: - 7. Interactive Exercises

    private func exercisesSection(exercises: [ChapterExercise]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            EditorialSectionHeader(
                eyebrow: "HANDS-ON EXERCISES · 动手实践",
                title: "章节实战练习"
            )

            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(exercises.enumerated()), id: \.offset) { idx, exercise in
                    ChapterExerciseCardView(
                        exercise: exercise,
                        number: idx + 1,
                        fontScale: fontScale,
                        useSerif: useSerif
                    )
                }
            }
        }
    }

    // MARK: - 9. Next Chapter Preview

    private func nextChapterPreviewCard(chapter: Chapter, previewText: String) -> some View {
        let nextChapter = repository.chapter(id: chapter.id + 1)

        return HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 7) {
                Text("下一章预告")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)

                if let nextChapter {
                    EditorialInlineText(
                        "第 \(nextChapter.formattedNumber) 章 · \(nextChapter.title)",
                        font: EditorialFonts.cardTitle,
                        color: palette.ink,
                        codePointSize: 14,
                        lineSpacing: 3,
                        showCodeBackground: false
                    )
                }

                EditorialInlineText(
                    previewText,
                    font: EditorialFonts.captionProse,
                    color: palette.secondaryInk,
                    codePointSize: max(12.5, bodyCodePointSize - 0.5),
                    lineSpacing: 5
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
    }

    // MARK: - 10. Editorial Spread Previous / Next Chapter Footer

    private func chapterFooterNavigation(_ chapter: Chapter) -> some View {
        let prevChapter = repository.chapter(id: chapter.id - 1)
        let nextChapter = repository.chapter(id: chapter.id + 1)
        let isCompleted = store.completedChapterIds.contains(chapter.id)

        return VStack(spacing: 18) {
            HairlineDivider(structural: true)

            HStack {
                Spacer()
                Button {
                    store.toggleChapterCompleted(chapter.id, chapterTitle: chapter.title)
                } label: {
                    Label(
                        isCompleted ? "已完成本章精读" : "标记本章已精读",
                        systemImage: isCompleted ? "checkmark.circle.fill" : "checkmark.circle"
                    )
                }
                .buttonStyle(
                    EditorialOutlineButtonStyle(
                        compact: false,
                        tint: isCompleted ? palette.verified : palette.accent
                    )
                )
                .accessibilityLabel(isCompleted ? "取消本章完成标记" : "标记第 \(chapter.id) 章精读完成")
                Spacer()
            }

            HStack(spacing: 12) {
                footerNavButton(chapter: prevChapter, direction: .previous)
                footerNavButton(chapter: nextChapter, direction: .next)
            }
        }
        .padding(.top, 8)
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

                        EditorialInlineText(
                            target.title,
                            font: EditorialFonts.captionProse.weight(.medium),
                            color: palette.ink,
                            codePointSize: 13,
                            lineSpacing: 1,
                            lineLimit: 1,
                            alignment: direction == .previous ? .leading : .trailing,
                            showCodeBackground: false
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: direction == .previous ? .leading : .trailing)

                    if direction == .next {
                        Image(systemName: "arrow.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .fill(palette.folio)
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

// MARK: - Top 2pt Reading Progress Hairline (GPU Scale, Zero Layout Churn)

private struct ReaderProgressHairline: View {
    let progress: Double

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let clamped = min(max(progress, 0.0), 1.0)
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(palette.hairline.opacity(0.65))
            Rectangle()
                .fill(palette.accent)
                .scaleEffect(x: clamped, y: 1, anchor: .leading)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion),
                    value: clamped
                )
        }
        .frame(height: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Quantized Scroll Progress & Edge Modifiers (iOS 17 / 18 / 26 Safe)

private struct ReaderScrollProgressModifier: ViewModifier {
    @Binding var progress: Double

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: Int.self) { geo in
                let maxOffset = max(1, geo.contentSize.height - geo.containerSize.height)
                let raw = (geo.contentOffset.y + geo.contentInsets.top) / maxOffset
                let clamped = min(max(raw, 0.0), 1.0)
                return Int((clamped * 200).rounded())
            } action: { _, bucket in
                let next = Double(bucket) / 200.0
                if abs(next - progress) >= 0.004 {
                    progress = next
                }
            }
        } else {
            content
        }
    }
}

private struct ReaderSoftScrollEdgeModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

// MARK: - Apple Books-Style `aA` Appearance Popover

private struct ReaderAppearancePopoverView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // 1. Surface Theme Swatches
            VStack(alignment: .leading, spacing: 10) {
                Text("阅读纸面")
                    .font(EditorialFonts.footnote.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)

                HStack(spacing: 8) {
                    ForEach(ReaderAppearance.allCases) { appearance in
                        surfaceSwatch(appearance)
                    }
                }
            }

            HairlineDivider()

            // 2. Font Size Segmented Control
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("字号大小")
                        .font(EditorialFonts.footnote.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                    Spacer()
                    Text("\(Int(store.readerFontScale.bodyPointSize.rounded())) pt")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.mutedInk)
                }

                HStack(spacing: 4) {
                    ForEach(ReaderFontScale.allCases) { scale in
                        let isSelected = store.readerFontScale == scale
                        Button {
                            updatePreference { store.readerFontScale = scale }
                        } label: {
                            Text(scale.displayName)
                                .font(.system(size: scale == .compact ? 12 : (scale == .large ? 15 : 13.5), weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? palette.accentForeground : palette.ink)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                        .fill(isSelected ? palette.accent : Color.clear)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.linen)
                )
            }

            HairlineDivider()

            // 3. Typography Family (Serif vs Sans)
            VStack(alignment: .leading, spacing: 10) {
                Text("正文字体")
                    .font(EditorialFonts.footnote.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)

                HStack(spacing: 8) {
                    typographyOption(title: "典籍衬线", sample: "文", serif: true, isSelected: store.readerUseSerif) {
                        updatePreference { store.readerUseSerif = true }
                    }
                    typographyOption(title: "现代无衬线", sample: "文", serif: false, isSelected: !store.readerUseSerif) {
                        updatePreference { store.readerUseSerif = false }
                    }
                }
            }

            HairlineDivider()

            // 4. Column Width (Focused 680pt vs Spacious 780pt)
            VStack(alignment: .leading, spacing: 10) {
                Text("版面栏宽")
                    .font(EditorialFonts.footnote.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)

                HStack(spacing: 8) {
                    columnWidthOption(
                        title: "专注",
                        subtitle: "680 pt",
                        icon: "text.alignleft",
                        isSelected: store.readerComfortableWidth
                    ) {
                        updatePreference { store.readerComfortableWidth = true }
                    }
                    columnWidthOption(
                        title: "舒展",
                        subtitle: "780 pt",
                        icon: "text.justify",
                        isSelected: !store.readerComfortableWidth
                    ) {
                        updatePreference { store.readerComfortableWidth = false }
                    }
                }
            }
        }
        .padding(18)
        .frame(width: 312)
        .background(palette.elevatedSurface)
    }

    private func surfaceSwatch(_ appearance: ReaderAppearance) -> some View {
        let isSelected = store.readerAppearance == appearance
        let preview = swatchColors(for: appearance)

        return Button {
            updatePreference { store.readerAppearance = appearance }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    if appearance == .system {
                        HStack(spacing: 0) {
                            Color(hex: 0xFFFFFF)
                            Color(hex: 0x181A20)
                        }
                    } else {
                        preview.bg
                    }

                    Text("Aa")
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .foregroundStyle(appearance == .system ? palette.accent : preview.fg)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            appearance == .system
                                ? RoundedRectangle(cornerRadius: 4, style: .continuous).fill(palette.elevatedSurface.opacity(0.88))
                                : RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.clear)
                        )
                }
                .frame(height: 36)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isSelected ? palette.accent : palette.hairline,
                            lineWidth: isSelected ? 2 : 0.75
                        )
                )

                Text(appearance.displayName)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("外观：\(appearance.displayName)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatchColors(for appearance: ReaderAppearance) -> (bg: Color, fg: Color) {
        switch appearance {
        case .system: return (palette.canvas, palette.ink)
        case .light: return (Color(hex: 0xFFFFFF), Color(hex: 0x1D1D1F))
        case .paper: return (Color(hex: 0xF8F4EB), Color(hex: 0x241F18))
        case .dark: return (Color(hex: 0x14161A), Color(hex: 0xF2F3F7))
        }
    }

    private func typographyOption(
        title: String,
        sample: String,
        serif: Bool,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(sample)
                    .font(.system(size: 16, weight: .semibold, design: serif ? .serif : .default))
                    .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)

                Text(title)
                    .font(EditorialFonts.footnote.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? palette.accent : palette.ink)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .strokeBorder(isSelected ? palette.accent.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func columnWidthOption(
        title: String,
        subtitle: String,
        icon: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(EditorialFonts.footnote.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? palette.accent : palette.ink)
                    Text(subtitle)
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .strokeBorder(isSelected ? palette.accent.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func updatePreference(_ change: () -> Void) {
        if reduceMotion {
            change()
        } else {
            withAnimation(EditorialMotion.quick) {
                change()
            }
        }
    }
}

// MARK: - Table of Contents / Outline Popover

private struct ReaderOutlinePopoverView: View {
    let chapter: Chapter
    let hasAppendix: Bool
    let readingProgress: Double
    let activeSectionId: String?
    let onJump: (String) -> Void

    @Environment(\.editorialPalette) private var palette

    private var percentText: String {
        "\(Int((min(max(readingProgress, 0), 1) * 100).rounded()))%"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Chapter Header + Live Reading Progress
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("第 \(chapter.formattedNumber) 章 · 本章大纲")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.accent)
                    Spacer()
                    Text("进度 \(percentText)")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.mutedInk)
                }

                EditorialInlineText(
                    chapter.title,
                    font: EditorialFonts.cardTitle,
                    color: palette.ink,
                    codePointSize: 14,
                    lineSpacing: 2,
                    lineLimit: 2,
                    showCodeBackground: false
                )

                ZStack(alignment: .leading) {
                    Capsule().fill(palette.linen)
                    Capsule()
                        .fill(palette.accent)
                        .scaleEffect(x: min(max(readingProgress, 0.02), 1.0), y: 1, anchor: .leading)
                }
                .frame(height: 3)
            }
            .padding(16)

            HairlineDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(chapter.sections.enumerated()), id: \.element.id) { index, section in
                        let isActive = activeSectionId == section.id
                        Button {
                            onJump(section.id)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(String(format: "%02d", index + 1))
                                    .font(EditorialFonts.monoNumeral)
                                    .foregroundStyle(isActive ? palette.accent : palette.mutedInk)
                                    .frame(width: 20, alignment: .leading)

                                EditorialInlineText(
                                    section.heading,
                                    font: EditorialFonts.captionProse.weight(isActive ? .semibold : .regular),
                                    color: isActive ? palette.accent : palette.ink,
                                    codePointSize: 12.5,
                                    lineSpacing: 2,
                                    lineLimit: 2,
                                    showCodeBackground: false
                                )

                                Spacer(minLength: 4)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .fill(isActive ? palette.accentTint : Color.clear)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                    }

                    // Quick Appendix / Study Anchors
                    let extras = extraJumpItems
                    if !extras.isEmpty {
                        HairlineDivider()
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)

                        ForEach(extras, id: \.id) { item in
                            Button {
                                onJump(item.id)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: item.icon)
                                        .font(.caption)
                                        .foregroundStyle(palette.mutedInk)
                                        .frame(width: 20)

                                    Text(item.title)
                                        .font(EditorialFonts.footnote.weight(.medium))
                                        .foregroundStyle(palette.secondaryInk)

                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                        }
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 380)
        }
        .frame(width: 328)
        .background(palette.elevatedSurface)
    }

    private var extraJumpItems: [(id: String, title: String, icon: String)] {
        var items: [(String, String, String)] = []
        if hasAppendix {
            items.append(("chapter-\(chapter.id)-appendix", "延伸典籍与 GHC 扩展", "books.vertical"))
        }
        if !chapter.quizzes.isEmpty {
            items.append(("chapter-\(chapter.id)-quizzes", "互动概念测验（\(chapter.quizzes.count) 题）", "checkmark.seal"))
        }
        if !chapter.exercises.isEmpty {
            items.append(("chapter-\(chapter.id)-exercises", "章节实战练习（\(chapter.exercises.count) 题）", "chevron.left.forwardslash.chevron.right"))
        }
        items.append(("chapter-\(chapter.id)-notes", "学习笔记与草稿纸", "pencil.and.outline"))
        return items
    }
}

// MARK: - Isolated Subview: Adaptive Contrast Code Pane (Matches Apple Docs Tonal Well)

private struct ChapterContrastCodePane: View {
    let label: String
    let code: String
    let isHaskell: Bool
    let codeFont: Font

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var didCopy: Bool = false

    var body: some View {
        let rendered = isHaskell
            ? HaskellSyntaxHighlighter.highlight(code, onDarkWell: palette.isDark)
            : AttributedString(code)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(label)
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(isHaskell ? palette.codeAccent : palette.codeMuted)

                Spacer(minLength: 4)

                Button(action: copyCode) {
                    Label(didCopy ? "已复制" : "复制", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(didCopy ? palette.verified : palette.codeMuted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(didCopy ? palette.verifiedTint : palette.canvas.opacity(palette.isDark ? 0.35 : 0.65))
                        )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("复制\(label)代码")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(palette.codeHeader)

            HairlineDivider()

            ScrollView(.horizontal, showsIndicators: true) {
                Text(rendered)
                    .font(codeFont)
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                .strokeBorder(
                    isHaskell ? palette.accent.opacity(palette.isHighContrast ? 0.55 : 0.22) : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                )
        )
        .draggable(code)
    }

    private func copyCode() {
        UIPasteboard.general.string = code
        if reduceMotion {
            didCopy = true
        } else {
            withAnimation(EditorialMotion.quick) { didCopy = true }
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await MainActor.run {
                if reduceMotion {
                    didCopy = false
                } else {
                    withAnimation(EditorialMotion.quick) { didCopy = false }
                }
            }
        }
    }
}

// MARK: - Isolated Subview: Takeaways Checklist

private struct ChapterTakeawaysChecklistView: View {
    let chapterId: Int
    let takeaways: [String]
    let fontScale: ReaderFontScale
    let useSerif: Bool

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

            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(takeaways.enumerated()), id: \.offset) { idx, takeaway in
                    let key = "\(chapterId)::\(idx)"
                    let isChecked = checkedKeys.contains(key)

                    Button {
                        if reduceMotion {
                            toggle(key, currentlyChecked: isChecked)
                        } else {
                            withAnimation(EditorialMotion.quick) {
                                toggle(key, currentlyChecked: isChecked)
                            }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.body)
                                .foregroundStyle(isChecked ? palette.verified : palette.mutedInk)
                                .padding(.top, 2)
                                .accessibilityHidden(true)

                            EditorialInlineText(
                                takeaway,
                                font: EditorialFonts.readerBody(scale: fontScale, useSerif: useSerif),
                                color: isChecked ? palette.mutedInk : palette.ink,
                                codePointSize: max(12.5, fontScale.codePointSize - 0.5),
                                lineSpacing: 5
                            )
                            .strikethrough(isChecked, color: palette.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                                .fill(isChecked ? palette.verifiedTint : palette.folio)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("收获项 \(idx + 1)：\(takeaway)，\(isChecked ? "已勾选掌握" : "未勾选")")
                    .accessibilityAddTraits(isChecked ? .isSelected : [])
                }
            }
        }
    }

    private func toggle(_ key: String, currentlyChecked: Bool) {
        if currentlyChecked {
            checkedKeys.remove(key)
        } else {
            checkedKeys.insert(key)
        }
    }
}

// MARK: - Isolated Subview: Quiz Card

private struct ChapterQuizCardView: View {
    let quiz: QuizQuestion
    let number: Int
    let fontScale: ReaderFontScale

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

                EditorialInlineText(
                    quiz.question,
                    font: EditorialFonts.cardTitle,
                    color: palette.ink,
                    codePointSize: max(13.5, fontScale.codePointSize - 0.5),
                    lineSpacing: 4
                )
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(quiz.options.enumerated()), id: \.offset) { optIdx, optionText in
                    let isChosen = selectedIndex == optIdx
                    let isOptionCorrect = optIdx == quiz.correctIndex

                    let accentStroke: Color = {
                        if isAnswered {
                            if isOptionCorrect { return palette.verified }
                            if isChosen && !isOptionCorrect { return palette.fault }
                        }
                        return Color.clear
                    }()

                    let fillColor: Color = {
                        if isAnswered {
                            if isOptionCorrect { return palette.verifiedTint }
                            if isChosen && !isOptionCorrect { return palette.faultTint }
                        }
                        return palette.elevatedSurface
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

                            EditorialInlineText(
                                optionText,
                                font: EditorialFonts.captionProse,
                                color: palette.ink,
                                codePointSize: max(13, fontScale.codePointSize - 0.5),
                                lineSpacing: 3
                            )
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
                        .padding(.horizontal, 13)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                                .fill(fillColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                                .strokeBorder(
                                    accentStroke == .clear ? palette.hairline : accentStroke,
                                    lineWidth: (isChosen || (isAnswered && isOptionCorrect)) ? 1.25 : 0.5
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("选项 \(optIdx < Self.letters.count ? Self.letters[optIdx] : "\(optIdx + 1)")：\(optionText)")
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }

            // Quiet Action Controls
            EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                Button {
                    toggleAnimated { showHint.toggle() }
                } label: {
                    Label(showHint ? "隐藏提示" : "渐进提示", systemImage: "lightbulb")
                }
                .buttonStyle(EditorialGhostButtonStyle(tint: palette.secondaryInk))
                .accessibilityLabel(showHint ? "隐藏本题提示" : "显示本题提示")

                if let codeCheck = quiz.codeCheck, !codeCheck.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        toggleAnimated { showCodeCheck.toggle() }
                    } label: {
                        Label(showCodeCheck ? "收起推演式" : "心算推演表达式", systemImage: "function")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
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

                    EditorialInlineText(
                        "提示：\(quiz.hint)",
                        font: EditorialFonts.footnote,
                        color: palette.secondaryInk,
                        codePointSize: 12.5,
                        lineSpacing: 4
                    )
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.warnTint, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            }

            if showCodeCheck, let codeCheck = quiz.codeCheck, !codeCheck.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack(spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(HaskellSyntaxHighlighter.highlight(codeCheck, onDarkWell: palette.isDark))
                            .font(EditorialFonts.readerCode(scale: fontScale))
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
                            .foregroundStyle(copiedCheck ? palette.verified : palette.codeMuted)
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
                        systemImage: isCorrect ? "checkmark.circle.fill" : "info.circle.fill"
                    )
                    .font(EditorialFonts.captionProse.weight(.semibold))
                    .foregroundStyle(isCorrect ? palette.verified : palette.fault)

                    EditorialInlineText(
                        quiz.explanation,
                        font: EditorialFonts.captionProse,
                        color: palette.ink.opacity(0.92),
                        codePointSize: max(12.5, fontScale.codePointSize - 1),
                        lineSpacing: 5
                    )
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
    }

    private func toggleAnimated(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.snappy) {
                action()
            }
        }
    }
}

// MARK: - Isolated Subview: Exercise Card

private struct ChapterExerciseCardView: View {
    let exercise: ChapterExercise
    let number: Int
    let fontScale: ReaderFontScale
    let useSerif: Bool

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showHint: Bool = false
    @State private var showSolution: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                EditorialBadge("练习 \(number)", tone: .accent, systemImage: "chevron.left.forwardslash.chevron.right")

                EditorialInlineText(
                    exercise.prompt,
                    font: EditorialFonts.readerBody(scale: fontScale, useSerif: useSerif),
                    color: palette.ink,
                    codePointSize: max(13, fontScale.codePointSize - 0.5),
                    lineSpacing: 5
                )
                .fixedSize(horizontal: false, vertical: true)
            }

            EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                Button {
                    toggleAnimated { showHint.toggle() }
                } label: {
                    Label(showHint ? "隐藏思路提示" : "查看思路提示", systemImage: "lightbulb")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                Button {
                    toggleAnimated { showSolution.toggle() }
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

                    EditorialInlineText(
                        exercise.hint,
                        font: EditorialFonts.captionProse,
                        color: palette.secondaryInk,
                        codePointSize: max(12.5, fontScale.codePointSize - 1),
                        lineSpacing: 5
                    )
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.warnTint, in: RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            }

            if showSolution {
                CodePlateView(
                    title: "参考解答",
                    code: exercise.solution,
                    codeFont: EditorialFonts.readerCode(scale: fontScale)
                )
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
    }

    private func toggleAnimated(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.snappy) {
                action()
            }
        }
    }
}

// MARK: - Isolated Subview: Study Notes & Pencil Scratchpad

private struct ChapterNotesSectionView: View {
    let chapterId: Int
    let hasSavedScratchpad: Bool
    let fontScale: ReaderFontScale
    let useSerif: Bool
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
                subtitle: "文字笔记支持 Apple Pencil 随手写（Scribble）自动转文字；需要画归约树与类型图时可随时打开草稿纸。"
            ) {
                Button(action: onOpenScratchpad) {
                    Label(
                        hasSavedScratchpad ? "继续手写草稿" : "打开草稿纸",
                        systemImage: "scribble.variable"
                    )
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                .accessibilityLabel("打开第 \(chapterId) 章 Apple Pencil 草稿纸")
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $draftNote)
                    .font(EditorialFonts.readerBody(scale: fontScale, useSerif: useSerif))
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 150)
                    .padding(14)
                    .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")

                if draftNote.isEmpty {
                    Text("在此记录你对本章的理解、类型推导心得或疑问（支持 Apple Pencil Scribble 手写输入）…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.mutedInk)
                        .padding(.horizontal, 19)
                        .padding(.vertical, 22)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                    .fill(palette.folio)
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
