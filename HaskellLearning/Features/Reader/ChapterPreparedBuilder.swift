import SwiftUI
import UIKit

/// Pure off-main-thread builder producing flat pre-rendered `AttributedString` blocks.
/// Zero UIKit/MainActor access; safe inside `Task.detached(priority: .userInitiated)`.
enum PreparedChapterBuilder {
    private static let quizLetters = ["A", "B", "C", "D", "E", "F"]

    struct Snapshot: Sendable {
        let chapter: Chapter
        let knowledge: ChapterKnowledge?
        let conceptMediaItems: [PreparedConceptMediaItem]
        let previousChapter: (id: Int, formattedNumber: String, title: String)?
        let nextChapter: (id: Int, formattedNumber: String, title: String)?
        let reductionsById: [String: ReductionScenario]
        let hackageItems: [HackageSignature]
        let typedHoles: [TypedHoleChallenge]
        let isHighContrast: Bool
        let fontScale: ReaderFontScale
        let dynamicTypeSize: DynamicTypeSize
    }

    private struct SectionBlockPosition {
        let section: ChapterSection
        let index: Int
        let blockIndex: Int
    }

    private struct BuildContext {
        let snapshot: Snapshot
        let chapter: Chapter
        let isHighContrast: Bool
        let fontScale: ReaderFontScale
        let dynamicTypeSize: DynamicTypeSize
        let dynamicTypeMultiplier: CGFloat
        let dynamicTypeBucket: Int

        let bodyCodeSize: CGFloat
        let smallCodeSize: CGFloat
        let headingCodeSize: CGFloat
        let titleCodeSize: CGFloat
        let cardTitleCodeSize: CGFloat
        let bridgeTitleCodeSize: CGFloat
        let plateTitleCodeSize: CGFloat
        let hintCodeSize: CGFloat
        let navTitleCodeSize: CGFloat
        let outputCodeSize: CGFloat

        let allChapterQuizIds: [String]
        let inlineFirstQuiz: QuizQuestion?
        let checkpointAnchorId: String?

        var blocks: [PreparedReaderBlock] = []
        var collectedCodeSurfaces: [PreparedCodeSurface] = []
        var collectedProseSurfaces: [PreparedProseSurface] = []

        init(snapshot: Snapshot) {
            self.snapshot = snapshot
            self.chapter = snapshot.chapter
            self.isHighContrast = snapshot.isHighContrast
            self.fontScale = snapshot.fontScale
            self.dynamicTypeSize = snapshot.dynamicTypeSize
            let multiplier = ReaderFontScale.dynamicTypeMultiplier(for: dynamicTypeSize)
            self.dynamicTypeMultiplier = multiplier
            self.dynamicTypeBucket = ReaderFontScale.dynamicTypeBucket(for: dynamicTypeSize)

            let bodyCode = fontScale.codePointSize(for: dynamicTypeSize)
            self.bodyCodeSize = bodyCode
            self.smallCodeSize = max(12.5, bodyCode - 1.0)
            self.headingCodeSize = round(18 * fontScale.scaleFactor * multiplier)
            self.titleCodeSize = round(24 * fontScale.scaleFactor * multiplier)
            self.cardTitleCodeSize = fontScale.scaledCodePoints(14, dynamicTypeSize: dynamicTypeSize)
            self.bridgeTitleCodeSize = fontScale.scaledCodePoints(14.5, dynamicTypeSize: dynamicTypeSize)
            self.plateTitleCodeSize = fontScale.scaledCodePoints(12, dynamicTypeSize: dynamicTypeSize)
            self.hintCodeSize = fontScale.scaledCodePoints(12.5, dynamicTypeSize: dynamicTypeSize)
            self.navTitleCodeSize = fontScale.scaledCodePoints(13, dynamicTypeSize: dynamicTypeSize)
            self.outputCodeSize = fontScale.scaledCodePoints(12.5, dynamicTypeSize: dynamicTypeSize)

            self.allChapterQuizIds = snapshot.chapter.quizzes.map(\.id)
            self.inlineFirstQuiz = (snapshot.chapter.sections.count >= 2 && !snapshot.chapter.quizzes.isEmpty)
                ? snapshot.chapter.quizzes[0]
                : nil
            self.checkpointAnchorId = snapshot.chapter.quizzes.isEmpty ? nil : "chapter-\(snapshot.chapter.id)-checkpoint"

            self.blocks.reserveCapacity(64)
            self.collectedCodeSurfaces.reserveCapacity(32)
            self.collectedProseSurfaces.reserveCapacity(96)
        }

        func inline(_ text: String, codeSize: CGFloat, showBackground: Bool = true) -> AttributedString {
            EditorialInlineMarkdown.attributedString(
                text,
                isHighContrast: isHighContrast,
                codePointSize: codeSize,
                showCodeBackground: showBackground
            )
        }

        func highlight(_ code: String) -> AttributedString {
            HaskellSyntaxHighlighter.highlight(code)
        }

        mutating func registerSurface(_ surface: PreparedCodeSurface, prewarm: Bool = true) -> PreparedCodeSurface {
            if prewarm {
                collectedCodeSurfaces.append(surface)
            }
            return surface
        }

        mutating func registerProse(
            _ rawText: String,
            style: ProseTypographyStyle,
            inkTone: ProseInkTone,
            background: ProseBackgroundKind,
            codeSize: CGFloat,
            isHeaderTrait: Bool = false,
            usesBreakoutWidth: Bool = false,
            widthInset: CGFloat = 0,
            prewarm: Bool = true
        ) -> PreparedProseSurface {
            let surface = PreparedProseSurface.make(
                rawText: rawText,
                style: style,
                inkTone: inkTone,
                background: background,
                fontScale: fontScale,
                dynamicTypeMultiplier: dynamicTypeMultiplier,
                codePointSize: codeSize,
                isHighContrast: isHighContrast,
                isHeaderTrait: isHeaderTrait,
                usesBreakoutWidth: usesBreakoutWidth,
                widthInset: widthInset,
                defaultWidthHint: usesBreakoutWidth ? 816 : 700
            )
            if prewarm {
                collectedProseSurfaces.append(surface)
            }
            return surface
        }

        mutating func buildCodePlate(
            title: String?,
            code: String,
            displayCode: String? = nil,
            expectedOutput: String? = nil,
            description: String? = nil,
            typeQuery: String? = nil,
            prewarm: Bool = true
        ) -> PreparedCodePlate {
            let visible: String
            if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                visible = displayCode
            } else {
                visible = code
            }
            let renderedTitle: AttributedString? = {
                guard let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return inline(title, codeSize: plateTitleCodeSize, showBackground: false)
            }()
            let renderedDesc: AttributedString? = {
                guard let description, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return inline(description, codeSize: smallCodeSize)
            }()
            let descSurface: PreparedProseSurface? = {
                guard let description, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return registerProse(
                    description,
                    style: .footnote,
                    inkTone: .codeMuted,
                    background: .codeHeader,
                    codeSize: smallCodeSize,
                    widthInset: 32,
                    prewarm: prewarm
                )
            }()
            let trimmedOutput = expectedOutput?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedOutput = (trimmedOutput?.isEmpty == false) ? expectedOutput : nil
            let trimmedTypeQuery = typeQuery?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTypeQuery = (trimmedTypeQuery?.isEmpty == false) ? trimmedTypeQuery : nil
            var count = 1
            for scalar in visible.unicodeScalars where scalar == "\n" {
                count += 1
            }
            let showsGutter = count >= 2
            let codeSurface = registerSurface(
                PreparedCodeSurface.make(
                    rawCode: visible,
                    isSyntaxHighlighted: true,
                    fontSize: bodyCodeSize,
                    lineSpacing: 5.5,
                    showsLeftRail: true,
                    showsGutter: showsGutter,
                    leadingPadding: showsGutter ? 14 : 13,
                    trailingPadding: 18,
                    topPadding: 16,
                    bottomPadding: 16,
                    showsScrollIndicators: true,
                    usesHeaderBackground: false
                ),
                prewarm: prewarm
            )
            let outputSurface: PreparedCodeSurface? = resolvedOutput.map { output in
                registerSurface(
                    PreparedCodeSurface.make(
                        rawCode: output,
                        isSyntaxHighlighted: false,
                        fontSize: outputCodeSize,
                        lineSpacing: 3.5,
                        showsLeftRail: false,
                        showsGutter: false,
                        leadingPadding: 0,
                        trailingPadding: 8,
                        topPadding: 1,
                        bottomPadding: 1,
                        showsScrollIndicators: false,
                        usesHeaderBackground: true
                    ),
                    prewarm: prewarm
                )
            }
            return PreparedCodePlate(
                title: renderedTitle,
                codeSurface: codeSurface,
                lineCount: count,
                outputSurface: outputSurface,
                description: renderedDesc,
                descriptionSurface: descSurface,
                typeQuery: resolvedTypeQuery
            )
        }

        mutating func buildPreparedQuiz(
            _ quiz: QuizQuestion,
            quizIndex: Int,
            isInlinePulse: Bool,
            nextScrollAnchorId: String?,
            nextScrollLabel: String?
        ) -> PreparedQuiz {
            let options = quiz.options.enumerated().map { optIdx, optText in
                let letter = optIdx < PreparedChapterBuilder.quizLetters.count
                    ? PreparedChapterBuilder.quizLetters[optIdx]
                    : "\(optIdx + 1)"
                let optCodeSize = max(13, bodyCodeSize)
                return PreparedQuizOption(
                    id: optIdx,
                    letter: letter,
                    text: inline(optText, codeSize: optCodeSize),
                    surface: registerProse(
                        optText,
                        style: .caption,
                        inkTone: .ink,
                        background: .canvas,
                        codeSize: optCodeSize,
                        usesBreakoutWidth: true,
                        widthInset: 128.5
                    ),
                    rawText: optText
                )
            }
            let trimmedCheck = quiz.codeCheck?.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasCodeCheck = trimmedCheck?.isEmpty == false
            let questionCodeSize = max(13.5, bodyCodeSize)
            return PreparedQuiz(
                chapterId: chapter.id,
                quizId: quiz.id,
                quizIndex: quizIndex,
                chapterQuizIds: allChapterQuizIds,
                numberLabel: String(format: "%02d", quizIndex + 1),
                isInlinePulse: isInlinePulse,
                nextScrollAnchorId: nextScrollAnchorId,
                nextScrollLabel: nextScrollLabel,
                question: inline(quiz.question, codeSize: questionCodeSize),
                questionSurface: registerProse(
                    quiz.question,
                    style: .cardTitle,
                    inkTone: .ink,
                    background: .folio,
                    codeSize: questionCodeSize,
                    usesBreakoutWidth: true,
                    widthInset: 42.5
                ),
                options: options,
                correctIndex: quiz.correctIndex,
                hint: inline(quiz.hint, codeSize: hintCodeSize),
                explanation: inline(quiz.explanation, codeSize: smallCodeSize),
                codeCheckSurface: hasCodeCheck
                    ? registerSurface(
                        PreparedCodeSurface.make(
                            rawCode: quiz.codeCheck!,
                            isSyntaxHighlighted: true,
                            fontSize: bodyCodeSize,
                            lineSpacing: 4.5,
                            showsScrollIndicators: false
                        ),
                        prewarm: false
                    )
                    : nil
            )
        }
    }

    static func build(from snapshot: Snapshot) -> PreparedChapterContent {
        var ctx = BuildContext(snapshot: snapshot)

        let openerTitle = appendOpenerBlocks(&ctx)
        let sectionBlockPositions = appendSectionBlocks(&ctx)
        let hasAppendix = appendAppendixBlocks(&ctx)
        appendQuizAndExerciseBlocks(&ctx)
        appendFooterBlocks(&ctx)

        return finalizePreparedContent(
            &ctx,
            openerTitle: openerTitle,
            sectionBlockPositions: sectionBlockPositions,
            hasAppendix: hasAppendix
        )
    }

    // MARK: - 1. Opener, Playground Bridge & Concept Media

    private static func appendOpenerBlocks(_ ctx: inout BuildContext) -> AttributedString {
        let chapter = ctx.chapter

        // 0. Top scroll anchor
        ctx.blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-top",
                topSpacing: 0,
                scrollAnchorId: "chapter-top-\(chapter.id)",
                kind: .topAnchor(chapterId: chapter.id)
            )
        )

        // 1. Sculptural Swiss-Japanese Monograph Opener
        let openerTitle = ctx.inline(chapter.title, codeSize: ctx.titleCodeSize, showBackground: false)
        let openerSubtitle: AttributedString? = chapter.subtitle.isEmpty
            ? nil
            : ctx.inline(chapter.subtitle, codeSize: max(14, ctx.fontScale.codePointSize), showBackground: false)
        let epigraphQuote: AttributedString? = chapter.epigraph.map {
            ctx.inline($0.quote, codeSize: ctx.bodyCodeSize, showBackground: false)
        }
        let epigraphQuoteWideSurface: PreparedProseSurface? = chapter.epigraph.map {
            ctx.registerProse(
                $0.quote,
                style: .epigraphWide,
                inkTone: .secondaryInk,
                background: .canvas,
                codeSize: ctx.bodyCodeSize,
                widthInset: 185,
                prewarm: true
            )
        }
        let epigraphQuoteNarrowSurface: PreparedProseSurface? = chapter.epigraph.map {
            ctx.registerProse(
                $0.quote,
                style: .epigraphNarrow,
                inkTone: .secondaryInk,
                background: .canvas,
                codeSize: ctx.bodyCodeSize,
                widthInset: 70,
                prewarm: false
            )
        }
        let epigraphSource: String? = {
            guard let source = chapter.epigraph?.source, !source.isEmpty else { return nil }
            return source
        }()

        let goals: [PreparedLearningGoal] = chapter.learningGoals.enumerated().map { idx, goal in
            PreparedLearningGoal(
                id: "ch\(chapter.id)-goal-\(idx)",
                indexLabel: String(format: "%02d", idx + 1),
                text: ctx.inline(goal, codeSize: ctx.smallCodeSize)
            )
        }

        let shortStageLabel: String = {
            let trimmed = chapter.stageLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            if let range = trimmed.range(of: "·") {
                let suffix = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !suffix.isEmpty { return suffix }
            }
            return trimmed
        }()

        ctx.blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-opener",
                topSpacing: 0,
                kind: .opener(
                    PreparedOpener(
                        chapterId: chapter.id,
                        formattedNumber: chapter.formattedNumber,
                        chapterNumberLabel: "第 \(chapter.formattedNumber) 章",
                        rawTitle: chapter.title,
                        stageLabel: shortStageLabel,
                        difficulty: chapter.difficulty.trimmingCharacters(in: .whitespacesAndNewlines),
                        readingMinutesLabel: "\(chapter.readingMinutes) 分钟",
                        title: openerTitle,
                        subtitle: openerSubtitle,
                        epigraphQuote: epigraphQuote,
                        epigraphQuoteWideSurface: epigraphQuoteWideSurface,
                        epigraphQuoteNarrowSurface: epigraphQuoteNarrowSurface,
                        epigraphSource: epigraphSource,
                        epigraphHighlightKey: "ch\(chapter.id)::epigraph",
                        learningGoals: goals
                    )
                )
            )
        )

        // 1.25 Quiet Museum-Grade Interactive Playground Deep-Link Bridge (Ch. 06 / 07 / 11 / 12 / 13 / 14)
        if let playgroundBridge = makePlaygroundBridge(for: chapter.id, highlight: ctx.highlight) {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-playground-bridge-\(playgroundBridge.kind.rawValue)",
                    topSpacing: 22,
                    scrollAnchorId: "chapter-\(chapter.id)-playground-bridge",
                    kind: .playgroundBridge(playgroundBridge)
                )
            )
        }

        // 1.5 Inline Concept Explainer Video Plate (Paused-by-default Manim HD Video on Ch.06 / Ch.11 / Ch.14)
        if !ctx.snapshot.conceptMediaItems.isEmpty {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-concept-media",
                    isBreakout: ctx.snapshot.conceptMediaItems.count > 1,
                    topSpacing: 26,
                    scrollAnchorId: "chapter-\(chapter.id)-media",
                    kind: .conceptMedia(
                        PreparedConceptMedia(
                            chapterId: chapter.id,
                            items: ctx.snapshot.conceptMediaItems
                        )
                    )
                )
            )
        }

        return openerTitle
    }

    private static func makePlaygroundBridge(
        for chapterId: Int,
        highlight: (String) -> AttributedString
    ) -> PreparedPlaygroundBridge? {
        switch chapterId {
        case 6:
            let kind: InteractivePlaygroundKind = .cubeComposer
            return PreparedPlaygroundBridge(
                kind: kind,
                badgeText: "交互工坊",
                subtitleTag: "",
                title: "Cube Composer · 高阶函数流水线",
                description: "亲手拼接 map / filter / reverse 流水线，直观观察每步中间状态",
                highlightedSample: highlight("reverse . filter even . map (+1) $ [1..5]"),
                ctaLabel: "进入工坊",
                iconName: kind.iconName
            )
        case 11, 12:
            let kind: InteractivePlaygroundKind = .ensoDataflow
            return PreparedPlaygroundBridge(
                kind: kind,
                badgeText: "交互工坊",
                subtitleTag: "",
                title: "Enso · 类型自适应数据流",
                description: "调节 Maybe / Either 输入，观察短路效应沿连线实时传播",
                highlightedSample: highlight("Just 12 >>= pure . (* 2) >>= safeDiv 2"),
                ctaLabel: "进入工坊",
                iconName: kind.iconName
            )
        case 7, 13:
            let kind: InteractivePlaygroundKind = .strudelRhythm
            return PreparedPlaygroundBridge(
                kind: kind,
                badgeText: "交互工坊",
                subtitleTag: "",
                title: "Strudel · 纯函数节奏工坊",
                description: "用 fast / rev / every 2 纯函数变换实时编排循环节拍",
                highlightedSample: highlight("every 2 rev . fast 2 $ sound \"bd ~ sn ~\""),
                ctaLabel: "进入工坊",
                iconName: kind.iconName
            )
        case 14:
            let kind: InteractivePlaygroundKind = .opticsLens
            return PreparedPlaygroundBridge(
                kind: kind,
                badgeText: "交互工坊",
                subtitleTag: "",
                title: "Optics / Lens · 不可变嵌套焦点镜",
                description: "组合 Lens / Prism / Traversal 聚焦深层不可变记录并验证三条光学定律",
                highlightedSample: highlight("user & address . city .~ \"Kyoto\""),
                ctaLabel: "进入工坊",
                iconName: kind.iconName
            )
        default:
            return nil
        }
    }

    // MARK: - 2. Main Sections (Flattened 1-to-1 Blocks)

    private static func appendSectionBlocks(_ ctx: inout BuildContext) -> [SectionBlockPosition] {
        let chapter = ctx.chapter
        let totalSections = chapter.sections.count
        var sectionBlockPositions: [SectionBlockPosition] = []
        sectionBlockPositions.reserveCapacity(totalSections)

        for (sectionIdx, section) in chapter.sections.enumerated() {
            let secPrefix = "ch\(chapter.id)-sec-\(section.id)"
            sectionBlockPositions.append(
                SectionBlockPosition(section: section, index: sectionIdx, blockIndex: ctx.blocks.count)
            )

            appendSectionNarrativeBlocks(&ctx, section: section, sectionIdx: sectionIdx, totalSections: totalSections, secPrefix: secPrefix)
            appendSectionTechnicalBlocks(&ctx, section: section, secPrefix: secPrefix)

            // Brilliant.org Mid-Chapter Active Checkpoint Pulse right after Section 2 (index 1)
            if sectionIdx == 1, let firstQuiz = ctx.inlineFirstQuiz {
                let nextSectionAnchor = chapter.sections.count > 2 ? chapter.sections[2].id : nil
                let nextSectionLabel = chapter.sections.count > 2 ? "继续下一节" : nil
                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-quiz-\(firstQuiz.id)",
                        isBreakout: true,
                        topSpacing: 38,
                        scrollAnchorId: "chapter-\(chapter.id)-checkpoint",
                        kind: .quiz(
                            ctx.buildPreparedQuiz(
                                firstQuiz,
                                quizIndex: 0,
                                isInlinePulse: true,
                                nextScrollAnchorId: nextSectionAnchor,
                                nextScrollLabel: nextSectionLabel
                            )
                        )
                    )
                )
            }
        }

        return sectionBlockPositions
    }

    private static func appendSectionNarrativeBlocks(
        _ ctx: inout BuildContext,
        section: ChapterSection,
        sectionIdx: Int,
        totalSections: Int,
        secPrefix: String
    ) {
        let chapter = ctx.chapter

        ctx.blocks.append(
            PreparedReaderBlock(
                id: "\(secPrefix)-heading",
                topSpacing: sectionIdx == 0 ? 40 : 54,
                scrollAnchorId: section.id,
                kind: .sectionHeading(
                    PreparedSectionHeading(
                        sectionId: section.id,
                        indexLabel: String(format: "%02d", sectionIdx + 1),
                        index: sectionIdx,
                        totalSections: totalSections,
                        heading: ctx.inline(section.heading, codeSize: ctx.headingCodeSize, showBackground: false),
                        headingSurface: ctx.registerProse(
                            section.heading,
                            style: .sectionHeading,
                            inkTone: .ink,
                            background: .canvas,
                            codeSize: ctx.headingCodeSize,
                            isHeaderTrait: true,
                            widthInset: 0
                        )
                    )
                )
            )
        )

        let hasLead = section.lead.map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
        if let lead = section.lead, hasLead {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-lead",
                    topSpacing: 18,
                    kind: .leadParagraph(
                        ctx.registerProse(
                            lead,
                            style: .lead,
                            inkTone: .ink,
                            background: .canvas,
                            codeSize: ctx.fontScale.codePointSize,
                            widthInset: 0
                        )
                    )
                )
            )
        }

        for (pIdx, paragraph) in section.content.enumerated() {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-p-\(pIdx)",
                    topSpacing: pIdx == 0 ? (hasLead ? 22 : 20) : 26,
                    kind: .bodyParagraph(
                        ctx.registerProse(
                            paragraph,
                            style: .body,
                            inkTone: .ink,
                            background: .canvas,
                            codeSize: ctx.bodyCodeSize,
                            widthInset: 0
                        )
                    )
                )
            )
        }

        if let keyPoints = section.keyPoints, !keyPoints.isEmpty {
            let items = keyPoints.enumerated().map { idx, text in
                PreparedKeyPointItem(
                    id: "ch\(chapter.id)::\(section.id)::kp::\(idx)",
                    indexLabel: String(format: "%02d", idx + 1),
                    text: ctx.inline(text, codeSize: ctx.smallCodeSize),
                    surface: ctx.registerProse(
                        text,
                        style: .keyPoint,
                        inkTone: .secondaryInk,
                        background: .folio,
                        codeSize: ctx.smallCodeSize,
                        widthInset: 141.5
                    ),
                    rawText: text
                )
            }
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-keypoints",
                    topSpacing: 28,
                    kind: .keyPoints(
                        PreparedKeyPoints(
                            chapterId: chapter.id,
                            sectionId: section.id,
                            items: items
                        )
                    )
                )
            )
        }
    }

    private static func appendSectionTechnicalBlocks(
        _ ctx: inout BuildContext,
        section: ChapterSection,
        secPrefix: String
    ) {
        if let contrast = section.imperativeContrast {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-contrast",
                    isBreakout: true,
                    topSpacing: 32,
                    kind: .imperativeContrast(
                        PreparedContrast(
                            title: ctx.inline(contrast.title, codeSize: ctx.cardTitleCodeSize, showBackground: false),
                            imperativeLabel: contrast.imperativeLabel ?? "命令式写法",
                            imperativeSurface: ctx.registerSurface(
                                PreparedCodeSurface.make(
                                    rawCode: contrast.imperative,
                                    isSyntaxHighlighted: false,
                                    fontSize: ctx.bodyCodeSize,
                                    lineSpacing: 5.5,
                                    leadingPadding: 14,
                                    trailingPadding: 14,
                                    topPadding: 14,
                                    bottomPadding: 14,
                                    showsScrollIndicators: true
                                )
                            ),
                            haskellSurface: ctx.registerSurface(
                                PreparedCodeSurface.make(
                                    rawCode: contrast.haskell,
                                    isSyntaxHighlighted: true,
                                    fontSize: ctx.bodyCodeSize,
                                    lineSpacing: 5.5,
                                    leadingPadding: 14,
                                    trailingPadding: 14,
                                    topPadding: 14,
                                    bottomPadding: 14,
                                    showsScrollIndicators: true
                                )
                            ),
                            insight: ctx.inline(contrast.insight, codeSize: ctx.smallCodeSize),
                            insightSurface: ctx.registerProse(
                                contrast.insight,
                                style: .captionAiry,
                                inkTone: .secondaryInk,
                                background: .canvas,
                                codeSize: ctx.smallCodeSize,
                                usesBreakoutWidth: true,
                                widthInset: 14
                            )
                        )
                    )
                )
            )
        }

        if let derivation = section.derivation, !derivation.steps.isEmpty {
            // Flattened into atomic header + individual step blocks so long 6-10 step proofs virtualize 1 step per frame
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-derivation-header",
                    topSpacing: 32,
                    kind: .derivationHeader(
                        PreparedDerivationHeader(
                            title: ctx.inline(derivation.title, codeSize: ctx.cardTitleCodeSize, showBackground: false)
                        )
                    )
                )
            )

            let lastStepIdx = derivation.steps.count - 1
            for (idx, step) in derivation.steps.enumerated() {
                let noteCodeSize = max(12, ctx.smallCodeSize - 0.5)
                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-deriv-step-\(idx)",
                        topSpacing: idx == 0 ? 18 : 0,
                        kind: .derivationStep(
                            PreparedDerivationStepRow(
                                indexLabel: String(format: "%02d", idx + 1),
                                expressionSurface: ctx.registerSurface(
                                    PreparedCodeSurface.make(
                                        rawCode: step.expression,
                                        isSyntaxHighlighted: true,
                                        fontSize: ctx.bodyCodeSize,
                                        lineSpacing: 4.5,
                                        leadingPadding: 10,
                                        trailingPadding: 14,
                                        topPadding: 10,
                                        bottomPadding: 10,
                                        showsScrollIndicators: false
                                    )
                                ),
                                rawExpression: step.expression,
                                note: ctx.inline(step.note, codeSize: noteCodeSize),
                                noteSurface: ctx.registerProse(
                                    step.note,
                                    style: .footnoteStep,
                                    inkTone: .secondaryInk,
                                    background: .canvas,
                                    codeSize: noteCodeSize,
                                    widthInset: 42
                                ),
                                rawNote: step.note,
                                isLast: idx == lastStepIdx
                            )
                        )
                    )
                )
            }
        }

        if let pitfall = section.pitfall {
            let wrong = pitfall.wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines)
            let right = pitfall.rightCode?.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasWrong = wrong?.isEmpty == false
            let hasRight = right?.isEmpty == false
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-pitfall",
                    topSpacing: 28,
                    kind: .pitfall(
                        PreparedPitfall(
                            title: ctx.inline(pitfall.title, codeSize: ctx.cardTitleCodeSize, showBackground: false),
                            body: ctx.inline(pitfall.body, codeSize: ctx.bodyCodeSize),
                            bodySurface: ctx.registerProse(
                                pitfall.body,
                                style: .bodyTight,
                                inkTone: .secondaryInk,
                                background: .pitfallBackground,
                                codeSize: ctx.bodyCodeSize,
                                widthInset: 43
                            ),
                            wrongSurface: hasWrong
                                ? ctx.registerSurface(
                                    PreparedCodeSurface.make(
                                        rawCode: pitfall.wrongCode!,
                                        isSyntaxHighlighted: true,
                                        fontSize: ctx.bodyCodeSize,
                                        lineSpacing: 5.0,
                                        showsScrollIndicators: false
                                    )
                                )
                                : nil,
                            rightSurface: hasRight
                                ? ctx.registerSurface(
                                    PreparedCodeSurface.make(
                                        rawCode: pitfall.rightCode!,
                                        isSyntaxHighlighted: true,
                                        fontSize: ctx.bodyCodeSize,
                                        lineSpacing: 5.0,
                                        showsScrollIndicators: false
                                    )
                                )
                                : nil
                        )
                    )
                )
            )
        }

        if let code = section.code {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-code-\(code.id)",
                    topSpacing: 28,
                    kind: .codePlate(
                        ctx.buildCodePlate(
                            title: code.title,
                            code: code.code,
                            displayCode: code.displayCode,
                            expectedOutput: code.expectedOutput,
                            description: code.description,
                            typeQuery: code.typeQuery
                        )
                    )
                )
            )
        }

        if let extraCodes = section.extraCodes, !extraCodes.isEmpty {
            for (eIdx, extra) in extraCodes.enumerated() {
                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-extra-\(extra.id)-\(eIdx)",
                        topSpacing: 22,
                        kind: .codePlate(
                            ctx.buildCodePlate(
                                title: extra.title,
                                code: extra.code,
                                displayCode: extra.displayCode,
                                expectedOutput: extra.expectedOutput,
                                description: extra.description,
                                typeQuery: extra.typeQuery
                            )
                        )
                    )
                )
            }
        }

        if let reductionId = section.embedReduction,
           let scenario = ctx.snapshot.reductionsById[reductionId] {
            let primary = scenario.variants.first
            let expr = primary?.expression.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasExpr = expr?.isEmpty == false
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-reduction-\(scenario.id)",
                    topSpacing: 30,
                    kind: .reductionHandoff(
                        PreparedReductionHandoff(
                            scenarioId: scenario.id,
                            num: scenario.num,
                            totalSteps: primary?.steps.count ?? 0,
                            title: ctx.inline(scenario.title, codeSize: ctx.bridgeTitleCodeSize, showBackground: false),
                            rawTitle: scenario.title,
                            tagline: scenario.tagline.isEmpty ? nil : ctx.inline(scenario.tagline, codeSize: ctx.smallCodeSize),
                            expressionSurface: hasExpr
                                ? ctx.registerSurface(
                                    PreparedCodeSurface.make(
                                        rawCode: primary!.expression,
                                        isSyntaxHighlighted: true,
                                        fontSize: ctx.bodyCodeSize,
                                        lineSpacing: 4.5,
                                        showsScrollIndicators: false
                                    )
                                )
                                : nil
                        )
                    )
                )
            )
        }
    }

    // MARK: - 3. Knowledge Appendix, Pitfalls Summary & Takeaways

    private static func appendAppendixBlocks(_ ctx: inout BuildContext) -> Bool {
        let chapter = ctx.chapter
        let knowledge = ctx.snapshot.knowledge
        let playgroundLinks = Self.resolveRelatedLabPlaygrounds(for: chapter)
        let isIntroductoryChapter = chapter.id <= 8
        let hasExtensions = !(knowledge?.ghcExtensions.isEmpty ?? true)
        let hasInsights = !(knowledge?.deepInsights.isEmpty ?? true)
        let hasAdvancedReductions = !(knowledge?.advancedReductionIds.isEmpty ?? true)
        let hasTypedHoles = !ctx.snapshot.typedHoles.isEmpty
        let hasLinks = !(knowledge?.relatedReductionIds.isEmpty ?? true)
            || hasAdvancedReductions
            || !(knowledge?.relatedTypeclassIds.isEmpty ?? true)
            || hasTypedHoles
            || !playgroundLinks.isEmpty
            || !ctx.snapshot.hackageItems.isEmpty
            || (isIntroductoryChapter && hasExtensions)
        let hasAppendix = hasExtensions || hasInsights || hasLinks

        if hasAppendix {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-appendix-header",
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-appendix",
                    kind: .monographDivision(
                        anchorId: "chapter-\(chapter.id)-appendix",
                        indexLabel: "附",
                        title: "延伸典籍与生态联动",
                        subtitle: nil
                    )
                )
            )

            let preparedExtensions: [PreparedGhcExtension] = (knowledge?.ghcExtensions ?? []).map { ext in
                PreparedGhcExtension(
                    name: ext.name,
                    status: ext.status,
                    since: ext.since,
                    isDefault: ext.status.contains("默认"),
                    pragma: ext.pragma,
                    summary: ctx.inline(ext.summary, codeSize: ctx.smallCodeSize),
                    summarySurface: ctx.registerProse(
                        ext.summary,
                        style: .caption,
                        inkTone: .secondaryInk,
                        background: .canvas,
                        codeSize: ctx.smallCodeSize,
                        widthInset: 0
                    ),
                    example: ctx.buildCodePlate(title: nil, code: ext.example)
                )
            }

            if hasLinks {
                let reductionLinks = (knowledge?.relatedReductionIds ?? []).map { rid in
                    PreparedCrossLinkItem(
                        id: "red-\(rid)",
                        label: ctx.snapshot.reductionsById[rid]?.shortTitle ?? rid,
                        target: rid
                    )
                }
                let advancedReductionLinks = (knowledge?.advancedReductionIds ?? []).map { rid in
                    let scenario = ctx.snapshot.reductionsById[rid]
                    let title = scenario?.shortTitle ?? rid
                    let label: String
                    if let targetCh = scenario?.relatedChapterId {
                        label = "\(title) · 第 \(String(format: "%02d", targetCh)) 章"
                    } else {
                        label = title
                    }
                    return PreparedCrossLinkItem(
                        id: "adv-red-\(rid)",
                        label: label,
                        target: rid
                    )
                }
                let typeclassLinks = (knowledge?.relatedTypeclassIds ?? []).map { tid in
                    PreparedCrossLinkItem(id: "tc-\(tid)", label: tid, target: tid)
                }
                let typedHoleLinks = ctx.snapshot.typedHoles.map { hole in
                    let label = hole.difficulty.map { "\(hole.title) · \($0)" } ?? hole.title
                    return PreparedCrossLinkItem(
                        id: "hole-\(hole.id)",
                        label: label,
                        target: hole.id
                    )
                }
                let hackageLinks = ctx.snapshot.hackageItems.map { sig in
                    PreparedCrossLinkItem(
                        id: "hack-\(sig.id)",
                        label: sig.name,
                        target: sig.id
                    )
                }
                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-crosslinks",
                        topSpacing: 18,
                        kind: .crossLinks(
                            PreparedCrossLinks(
                                chapterId: chapter.id,
                                reductions: reductionLinks,
                                advancedReductions: advancedReductionLinks,
                                typeclasses: typeclassLinks,
                                typedHoles: typedHoleLinks,
                                playgrounds: playgroundLinks,
                                hackageRefs: hackageLinks,
                                collapsedGhcExtensions: isIntroductoryChapter ? preparedExtensions : []
                            )
                        )
                    )
                )
            }

            if !isIntroductoryChapter && !preparedExtensions.isEmpty {
                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-ext-subhead",
                        topSpacing: 28,
                        kind: .minorSubheading("GHC 语言扩展")
                    )
                )

                for (idx, ext) in preparedExtensions.enumerated() {
                    ctx.blocks.append(
                        PreparedReaderBlock(
                            id: "ch\(chapter.id)-ext-\(idx)-\(ext.name)",
                            topSpacing: idx == 0 ? 14 : 20,
                            kind: .ghcExtension(ext)
                        )
                    )
                }
            }

            if hasInsights, let insights = knowledge?.deepInsights {
                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-insight-subhead",
                        topSpacing: 32,
                        kind: .minorSubheading("深度洞察")
                    )
                )

                for (idx, insight) in insights.enumerated() {
                    let trimmedCode = insight.code?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let codePlate: PreparedCodePlate? = (trimmedCode?.isEmpty == false)
                        ? ctx.buildCodePlate(title: nil, code: insight.code!)
                        : nil
                    ctx.blocks.append(
                        PreparedReaderBlock(
                            id: "ch\(chapter.id)-insight-\(idx)-\(insight.title)",
                            topSpacing: idx == 0 ? 14 : 24,
                            kind: .deepInsight(
                                PreparedDeepInsight(
                                    tag: insight.tag,
                                    source: insight.source,
                                    title: ctx.inline(insight.title, codeSize: ctx.bridgeTitleCodeSize, showBackground: false),
                                    body: ctx.inline(insight.body, codeSize: ctx.bodyCodeSize),
                                    bodySurface: ctx.registerProse(
                                        insight.body,
                                        style: .body,
                                        inkTone: .secondaryInk,
                                        background: .canvas,
                                        codeSize: ctx.bodyCodeSize,
                                        widthInset: 0
                                    ),
                                    code: codePlate
                                )
                            )
                        )
                    )
                }
            }
        }

        // 4. Pitfalls Summary
        if let pitfalls = chapter.pitfallsSummary, !pitfalls.isEmpty {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-pitfalls-header",
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-pitfalls",
                    kind: .monographDivision(
                        anchorId: "chapter-\(chapter.id)-pitfalls",
                        indexLabel: "辨",
                        title: "高频易错点速览",
                        subtitle: nil
                    )
                )
            )

            for (idx, item) in pitfalls.enumerated() {
                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-pitfall-summary-\(idx)",
                        topSpacing: idx == 0 ? 16 : 12,
                        kind: .pitfallSummaryItem(
                            PreparedPitfallSummaryItem(
                                indexLabel: String(format: "%02d", idx + 1),
                                title: ctx.inline(item.title, codeSize: ctx.cardTitleCodeSize, showBackground: false),
                                detail: ctx.inline(item.detail, codeSize: ctx.smallCodeSize),
                                detailSurface: ctx.registerProse(
                                    item.detail,
                                    style: .caption,
                                    inkTone: .secondaryInk,
                                    background: .canvas,
                                    codeSize: ctx.smallCodeSize,
                                    widthInset: 38
                                )
                            )
                        )
                    )
                )
            }
        }

        // 5. Takeaways Self-Check Checklist
        if let takeaways = chapter.takeaways, !takeaways.isEmpty {
            let items = takeaways.enumerated().map { idx, text in
                PreparedTakeawayItem(
                    id: "\(chapter.id)::\(idx)",
                    index: idx,
                    text: ctx.inline(text, codeSize: ctx.bodyCodeSize),
                    surface: ctx.registerProse(
                        text,
                        style: .bodyTight,
                        inkTone: .ink,
                        background: .canvas,
                        codeSize: ctx.bodyCodeSize,
                        widthInset: 50
                    ),
                    rawText: text
                )
            }
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-takeaways",
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-takeaways",
                    kind: .takeaways(PreparedTakeaways(chapterId: chapter.id, items: items))
                )
            )
        }

        return hasAppendix
    }

    // MARK: - 4. Finale Checkpoints & Interactive Exercises

    private static func appendQuizAndExerciseBlocks(_ ctx: inout BuildContext) {
        let chapter = ctx.chapter

        // 6. Chapter Mastery Finale Checkpoints (remaining quizzes after mid-chapter inline pulse — ZERO duplication)
        let finaleQuizzes: [(Int, QuizQuestion)] = ctx.inlineFirstQuiz != nil
            ? Array(chapter.quizzes.enumerated().dropFirst())
            : Array(chapter.quizzes.enumerated())

        if !finaleQuizzes.isEmpty {
            let answerMap = Dictionary(uniqueKeysWithValues: chapter.quizzes.map { ($0.id, $0.correctIndex) })
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-quizzes-header",
                    isBreakout: true,
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-quizzes",
                    kind: .quizzesHeader(
                        PreparedQuizHeader(
                            chapterId: chapter.id,
                            chapterQuizIds: ctx.allChapterQuizIds,
                            quizAnswerMap: answerMap,
                            hasInlinePreCheckpoint: ctx.inlineFirstQuiz != nil
                        )
                    )
                )
            )

            for (localPos, pair) in finaleQuizzes.enumerated() {
                let (quizIdx, quiz) = pair
                let nextAnchor: String?
                let nextLabel: String?
                if localPos + 1 < finaleQuizzes.count {
                    nextAnchor = "ch\(chapter.id)-quiz-\(finaleQuizzes[localPos + 1].1.id)"
                    nextLabel = "继续下一检查点"
                } else if !chapter.exercises.isEmpty {
                    nextAnchor = "chapter-\(chapter.id)-exercises"
                    nextLabel = "前往实战练习"
                } else {
                    nextAnchor = "chapter-\(chapter.id)-notes"
                    nextLabel = "前往批注与草稿纸"
                }

                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-quiz-\(quiz.id)",
                        isBreakout: true,
                        topSpacing: localPos == 0 ? 22 : 24,
                        scrollAnchorId: (ctx.inlineFirstQuiz == nil && localPos == 0) ? "chapter-\(chapter.id)-checkpoint" : nil,
                        kind: .quiz(
                            ctx.buildPreparedQuiz(
                                quiz,
                                quizIndex: quizIdx,
                                isInlinePulse: false,
                                nextScrollAnchorId: nextAnchor,
                                nextScrollLabel: nextLabel
                            )
                        )
                    )
                )
            }
        }

        // 7. Interactive Exercises (flattened 1 block per exercise!)
        if !chapter.exercises.isEmpty {
            ctx.blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-exercises-header",
                    isBreakout: true,
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-exercises",
                    kind: .monographDivision(
                        anchorId: "chapter-\(chapter.id)-exercises",
                        indexLabel: "练",
                        title: "章节实战练习",
                        subtitle: nil
                    )
                )
            )

            let chapterVocabulary = ExercisePracticeExtractor.extractChapterVocabulary(from: chapter)
            for (idx, exercise) in chapter.exercises.enumerated() {
                let practice = ExercisePracticeExtractor.build(
                    solution: exercise.solution,
                    chapterVocabulary: chapterVocabulary,
                    seedKey: "ch\(chapter.id)-ex\(idx)-\(exercise.id)"
                )
                ctx.blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-exercise-\(idx)",
                        isBreakout: true,
                        topSpacing: idx == 0 ? 22 : 20,
                        kind: .exercise(
                            PreparedExercise(
                                exerciseId: exercise.id,
                                numberLabel: String(format: "%02d", idx + 1),
                                prompt: ctx.inline(exercise.prompt, codeSize: ctx.bodyCodeSize),
                                promptSurface: ctx.registerProse(
                                    exercise.prompt,
                                    style: .bodyTight,
                                    inkTone: .ink,
                                    background: .folio,
                                    codeSize: ctx.bodyCodeSize,
                                    usesBreakoutWidth: true,
                                    widthInset: 78
                                ),
                                hint: ctx.inline(exercise.hint, codeSize: ctx.smallCodeSize),
                                solutionPlate: ctx.buildCodePlate(title: nil, code: exercise.solution, prewarm: false),
                                practice: practice
                            )
                        )
                    )
                )
            }
        }
    }

    // MARK: - 5. Marginalia Notes & Architectural Spread Footer

    private static func appendFooterBlocks(_ ctx: inout BuildContext) {
        let chapter = ctx.chapter

        // 8. Marginalia Notes & Apple Pencil Scratchpad
        ctx.blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-notes",
                topSpacing: 56,
                scrollAnchorId: "chapter-\(chapter.id)-notes",
                kind: .notes(chapterId: chapter.id)
            )
        )

        // 9. Expressive Architectural Spread Footer (+ optional Next Preview)
        let prevTarget = ctx.snapshot.previousChapter.map { prev in
            PreparedChapterNavTarget(
                id: prev.id,
                formattedNumber: prev.formattedNumber,
                title: ctx.inline(prev.title, codeSize: ctx.navTitleCodeSize, showBackground: false),
                rawTitle: prev.title
            )
        }
        let nextTarget = ctx.snapshot.nextChapter.map { next in
            PreparedChapterNavTarget(
                id: next.id,
                formattedNumber: next.formattedNumber,
                title: ctx.inline(next.title, codeSize: ctx.navTitleCodeSize, showBackground: false),
                rawTitle: next.title
            )
        }
        let nextPreview: PreparedNextPreview? = {
            guard let text = chapter.nextChapterPreview,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return PreparedNextPreview(
                nextNumber: nextTarget?.formattedNumber,
                nextTitle: nextTarget?.title,
                previewText: ctx.inline(text, codeSize: ctx.smallCodeSize),
                previewSurface: ctx.registerProse(
                    text,
                    style: .captionAiry,
                    inkTone: .secondaryInk,
                    background: .canvas,
                    codeSize: ctx.smallCodeSize,
                    widthInset: 16
                )
            )
        }()

        ctx.blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-footer",
                topSpacing: 52,
                kind: .footer(
                    PreparedChapterFooter(
                        chapterId: chapter.id,
                        chapterTitle: chapter.title,
                        previous: prevTarget,
                        next: nextTarget,
                        preview: nextPreview
                    )
                )
            )
        )
    }

    // MARK: - 6. Height Estimation, Offsets & Content Assembly

    private static func finalizePreparedContent(
        _ ctx: inout BuildContext,
        openerTitle: AttributedString,
        sectionBlockPositions: [SectionBlockPosition],
        hasAppendix: Bool
    ) -> PreparedChapterContent {
        let chapter = ctx.chapter
        let cacheKey = PreparedChapterCacheKey(
            chapterId: chapter.id,
            isHighContrast: ctx.isHighContrast,
            fontScale: ctx.fontScale,
            dynamicTypeBucket: ctx.dynamicTypeBucket
        )

        let scaleFactor = ctx.fontScale.scaleFactor * ctx.dynamicTypeMultiplier
        var blockIndexById: [String: Int] = [:]
        blockIndexById.reserveCapacity(ctx.blocks.count)
        var cumulativeOffsets: [CGFloat] = []
        cumulativeOffsets.reserveCapacity(ctx.blocks.count + 1)
        var runningY: CGFloat = 0

        for idx in ctx.blocks.indices {
            ctx.blocks[idx].blockIndex = idx
            ctx.blocks[idx].cacheKey = cacheKey
            let estH = PreparedReaderBlock.estimateHeight(for: ctx.blocks[idx].kind, scaleFactor: scaleFactor)
            ctx.blocks[idx].estimatedHeight = estH
            blockIndexById[ctx.blocks[idx].id] = idx
            cumulativeOffsets.append(runningY)
            runningY += ctx.blocks[idx].topSpacing + estH
        }
        cumulativeOffsets.append(runningY)

        let totalEstimatedDivisor = Double(max(runningY, 1))
        let sectionsMeta: [PreparedSectionMeta] = sectionBlockPositions.map { entry in
            let offsetAtSection = entry.blockIndex < cumulativeOffsets.count ? cumulativeOffsets[entry.blockIndex] : 0
            let fraction = min(max(Double(offsetAtSection) / totalEstimatedDivisor, 0.0), 0.95)
            return PreparedSectionMeta(
                id: entry.section.id,
                index: entry.index,
                indexLabel: String(format: "%02d", entry.index + 1),
                rawHeading: entry.section.heading,
                heading: ctx.inline(entry.section.heading, codeSize: ctx.smallCodeSize, showBackground: false),
                blockFraction: fraction
            )
        }
        let sectionFractions = sectionsMeta.map(\.blockFraction)

        return PreparedChapterContent(
            key: cacheKey,
            chapterId: chapter.id,
            formattedNumber: chapter.formattedNumber,
            rawTitle: chapter.title,
            title: openerTitle,
            readingMinutes: max(chapter.readingMinutes, 1),
            sectionsMeta: sectionsMeta,
            sectionFractions: sectionFractions,
            checkpointAnchorId: ctx.checkpointAnchorId,
            totalCheckpoints: chapter.quizzes.count,
            hasAppendix: hasAppendix,
            blocks: ctx.blocks,
            blockIndexById: blockIndexById,
            cumulativeEstimatedOffsets: cumulativeOffsets,
            codeSurfaces: ctx.collectedCodeSurfaces,
            proseSurfaces: ctx.collectedProseSurfaces
        )
    }

    /// Maps `Chapter.relatedLab` cleanly across all 5 `InteractivePlaygroundKind` workspaces via `fromRelatedLab`.
    private static func resolveRelatedLabPlaygrounds(for chapter: Chapter) -> [PreparedPlaygroundCrossLink] {
        var links: [PreparedPlaygroundCrossLink] = []
        var seen = Set<InteractivePlaygroundKind>()

        func appendLink(_ kind: InteractivePlaygroundKind, idSuffix: String) {
            guard seen.insert(kind).inserted else { return }
            let detail: String
            switch kind {
            case .cubeComposer:
                detail = "高阶流水线"
            case .ensoDataflow:
                detail = chapter.id == 14 ? "Maybe 安全导航流" : "Maybe / Either 数据流"
            case .opticsLens:
                detail = "不可变嵌套焦点镜"
            case .strudelRhythm:
                detail = "纯函数节奏工坊"
            case .songStudio:
                detail = "多乐器纯函数编曲台"
            }
            links.append(
                PreparedPlaygroundCrossLink(
                    id: "lab-\(idSuffix)-\(kind.rawValue)",
                    kind: kind,
                    label: "\(kind.title) · \(detail)",
                    iconName: kind.iconName
                )
            )
        }

        if let primary = relatedPlayground(for: chapter) {
            appendLink(primary, idSuffix: chapter.relatedLab ?? primary.rawValue)
        }

        // Ch.14 Zippers bridges directly into Optics / Lens as well
        if chapter.id == InteractivePlaygroundKind.opticsLens.relatedChapterId {
            appendLink(.opticsLens, idSuffix: "ch14")
        }

        return links
    }

    /// Maps a chapter's `relatedLab` cleanly across all 5 `InteractivePlaygroundKind` cases.
    static func relatedPlayground(for chapter: Chapter) -> InteractivePlaygroundKind? {
        InteractivePlaygroundKind.fromRelatedLab(chapter.relatedLab)
    }
}
