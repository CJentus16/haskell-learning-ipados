import SwiftUI

// MARK: - Isolated Scroll State (Zero Parent Body Invalidation During 120fps Scroll)

@MainActor
@Observable
private final class ReaderScrollState {
    var progress: Double = 0
}

// MARK: - Off-Main-Thread Pre-Rendered Chapter Model & LRU Cache

private struct PreparedChapterCacheKey: Hashable, Sendable {
    let chapterId: Int
    let paletteKey: String
    let fontScale: ReaderFontScale
}

private struct PreparedChapterNavTarget: Equatable, Sendable {
    let id: Int
    let formattedNumber: String
    let title: AttributedString
    let rawTitle: String
}

private struct PreparedLearningGoal: Identifiable, Equatable, Sendable {
    let id: String
    let indexLabel: String
    let text: AttributedString
}

private struct PreparedOpener: Equatable, Sendable {
    let chapterId: Int
    let formattedNumber: String
    let chapterNumberLabel: String
    let stageLabel: String
    let difficulty: String
    let readingMinutesLabel: String
    let title: AttributedString
    let subtitle: AttributedString?
    let epigraphQuote: AttributedString?
    let epigraphSource: String?
    let learningGoals: [PreparedLearningGoal]
}

private struct PreparedSectionHeading: Equatable, Sendable {
    let sectionId: String
    let indexLabel: String
    let index: Int
    let totalSections: Int
    let heading: AttributedString
}

private struct PreparedKeyPoints: Equatable, Sendable {
    let points: [AttributedString]
}

private struct PreparedContrast: Equatable, Sendable {
    let title: AttributedString
    let imperativeLabel: String
    let imperativeCode: AttributedString
    let haskellCode: AttributedString
    let insight: AttributedString
}

private struct PreparedDerivationStep: Identifiable, Equatable, Sendable {
    let id: String
    let indexLabel: String
    let expression: AttributedString
    let rawExpression: String
    let note: AttributedString
    let rawNote: String
}

private struct PreparedDerivation: Equatable, Sendable {
    let title: AttributedString
    let steps: [PreparedDerivationStep]
}

private struct PreparedPitfall: Equatable, Sendable {
    let title: AttributedString
    let body: AttributedString
    let wrongCode: AttributedString?
    let rightCode: AttributedString?
}

private struct PreparedCodePlate: Equatable, Sendable {
    let title: AttributedString?
    let highlightedCode: AttributedString
    let lineCount: Int
    let lineNumberText: String?
    let expectedOutput: String?
    let description: AttributedString?
}

private struct PreparedReductionHandoff: Equatable, Sendable {
    let scenarioId: String
    let num: String
    let totalSteps: Int
    let title: AttributedString
    let rawTitle: String
    let tagline: AttributedString?
    let highlightedExpression: AttributedString?
}

private struct PreparedCrossLinkItem: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let target: String
}

private struct PreparedCrossLinks: Equatable, Sendable {
    let reductions: [PreparedCrossLinkItem]
    let typeclasses: [PreparedCrossLinkItem]
    let hackageNames: [String]
}

private struct PreparedGhcExtension: Equatable, Sendable {
    let name: String
    let status: String
    let since: String
    let isDefault: Bool
    let pragma: String
    let summary: AttributedString
    let example: PreparedCodePlate
}

private struct PreparedDeepInsight: Equatable, Sendable {
    let tag: String
    let source: String
    let title: AttributedString
    let body: AttributedString
    let code: PreparedCodePlate?
}

private struct PreparedPitfallSummaryItem: Equatable, Sendable {
    let indexLabel: String
    let title: AttributedString
    let detail: AttributedString
}

private struct PreparedTakeawayItem: Identifiable, Equatable, Sendable {
    let id: String
    let index: Int
    let text: AttributedString
    let rawText: String
}

private struct PreparedTakeaways: Equatable, Sendable {
    let chapterId: Int
    let items: [PreparedTakeawayItem]
}

private struct PreparedQuizOption: Identifiable, Equatable, Sendable {
    let id: Int
    let letter: String
    let text: AttributedString
    let rawText: String
}

private struct PreparedQuiz: Equatable, Sendable {
    let quizId: String
    let numberLabel: String
    let question: AttributedString
    let options: [PreparedQuizOption]
    let correctIndex: Int
    let hint: AttributedString
    let explanation: AttributedString
    let highlightedCodeCheck: AttributedString?
}

private struct PreparedQuizHeader: Equatable, Sendable {
    let chapterId: Int
    let quizAnswerMap: [String: Int]
}

private struct PreparedExercise: Equatable, Sendable {
    let numberLabel: String
    let prompt: AttributedString
    let hint: AttributedString
    let solutionPlate: PreparedCodePlate
}

private struct PreparedNextPreview: Equatable, Sendable {
    let nextNumber: String?
    let nextTitle: AttributedString?
    let previewText: AttributedString
}

private struct PreparedChapterFooter: Equatable, Sendable {
    let chapterId: Int
    let chapterTitle: String
    let previous: PreparedChapterNavTarget?
    let next: PreparedChapterNavTarget?
    let preview: PreparedNextPreview?
}

private struct PreparedConceptMediaItem: Identifiable, Equatable, Sendable {
    let id: String
    let item: AnimationManifestItem
    let mediaURL: URL?
}

private struct PreparedConceptMedia: Equatable, Sendable {
    let chapterId: Int
    let items: [PreparedConceptMediaItem]
}

private enum PreparedReaderBlockKind: Equatable, Sendable {
    case topAnchor(chapterId: Int)
    case opener(PreparedOpener)
    case conceptMedia(PreparedConceptMedia)
    case sectionHeading(PreparedSectionHeading)
    case leadParagraph(AttributedString)
    case bodyParagraph(AttributedString)
    case keyPoints(PreparedKeyPoints)
    case imperativeContrast(PreparedContrast)
    case derivation(PreparedDerivation)
    case pitfall(PreparedPitfall)
    case codePlate(PreparedCodePlate)
    case reductionHandoff(PreparedReductionHandoff)
    case monographDivision(anchorId: String, indexLabel: String, title: String, subtitle: String?)
    case crossLinks(PreparedCrossLinks)
    case minorSubheading(String)
    case ghcExtension(PreparedGhcExtension)
    case deepInsight(PreparedDeepInsight)
    case pitfallSummaryItem(PreparedPitfallSummaryItem)
    case takeaways(PreparedTakeaways)
    case quizzesHeader(PreparedQuizHeader)
    case quiz(PreparedQuiz)
    case exercise(PreparedExercise)
    case notes(chapterId: Int)
    case footer(PreparedChapterFooter)
}

private struct PreparedReaderBlock: Identifiable, Equatable, Sendable {
    let id: String
    let isBreakout: Bool
    let topSpacing: CGFloat
    let scrollAnchorId: String?
    let kind: PreparedReaderBlockKind

    init(
        id: String,
        isBreakout: Bool = false,
        topSpacing: CGFloat = 18,
        scrollAnchorId: String? = nil,
        kind: PreparedReaderBlockKind
    ) {
        self.id = id
        self.isBreakout = isBreakout
        self.topSpacing = topSpacing
        self.scrollAnchorId = scrollAnchorId
        self.kind = kind
    }
}

private struct PreparedChapterContent: Equatable, Sendable {
    let key: PreparedChapterCacheKey
    let chapterId: Int
    let formattedNumber: String
    let title: AttributedString
    let hasAppendix: Bool
    let blocks: [PreparedReaderBlock]
}

/// Bounded in-memory LRU cache keeping the 3 most recently prepared chapters for instant chapter switching.
@MainActor
private final class ReaderChapterPreparationCache {
    static let shared = ReaderChapterPreparationCache()

    private let maxEntries = 3
    private var entries: [PreparedChapterCacheKey: PreparedChapterContent] = [:]
    private var order: [PreparedChapterCacheKey] = []

    func get(_ key: PreparedChapterCacheKey) -> PreparedChapterContent? {
        guard let hit = entries[key] else { return nil }
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
            order.append(key)
        }
        return hit
    }

    func set(_ content: PreparedChapterContent, for key: PreparedChapterCacheKey) {
        entries[key] = content
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
        }
        order.append(key)
        while order.count > maxEntries {
            let evicted = order.removeFirst()
            entries.removeValue(forKey: evicted)
        }
    }
}

/// Pure off-main-thread builder producing flat pre-rendered `AttributedString` blocks.
/// Zero UIKit/MainActor access; safe inside `Task.detached(priority: .userInitiated)`.
private enum PreparedChapterBuilder {
    private static let quizLetters = ["A", "B", "C", "D", "E", "F"]

    struct Snapshot: Sendable {
        let chapter: Chapter
        let knowledge: ChapterKnowledge?
        let conceptMediaItems: [PreparedConceptMediaItem]
        let previousChapter: (id: Int, formattedNumber: String, title: String)?
        let nextChapter: (id: Int, formattedNumber: String, title: String)?
        let reductionsById: [String: ReductionScenario]
        let hackageItems: [HackageSignature]
        let palette: EditorialPalette
        let fontScale: ReaderFontScale
    }

    static func build(from snapshot: Snapshot) -> PreparedChapterContent {
        let chapter = snapshot.chapter
        let palette = snapshot.palette
        let fontScale = snapshot.fontScale
        let isDark = palette.isDark

        let bodyCodeSize = max(12.5, fontScale.codePointSize - 0.5)
        let smallCodeSize = max(12.0, bodyCodeSize - 0.5)
        let headingCodeSize = round(18 * fontScale.scaleFactor)
        let titleCodeSize = round(24 * fontScale.scaleFactor)
        let cardTitleCodeSize = fontScale.scaledCodePoints(14)
        let bridgeTitleCodeSize = fontScale.scaledCodePoints(14.5)
        let plateTitleCodeSize = fontScale.scaledCodePoints(12)
        let hintCodeSize = fontScale.scaledCodePoints(12.5)
        let navTitleCodeSize = fontScale.scaledCodePoints(13)

        func inline(_ text: String, codeSize: CGFloat, showBackground: Bool = true) -> AttributedString {
            EditorialInlineMarkdown.render(
                text,
                palette: palette,
                codePointSize: codeSize,
                showCodeBackground: showBackground
            )
        }

        func highlight(_ code: String) -> AttributedString {
            HaskellSyntaxHighlighter.highlight(code, onDarkWell: isDark)
        }

        func buildCodePlate(
            title: String?,
            code: String,
            displayCode: String? = nil,
            expectedOutput: String? = nil,
            description: String? = nil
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
            let trimmedOutput = expectedOutput?.trimmingCharacters(in: .whitespacesAndNewlines)
            var count = 1
            for scalar in visible.unicodeScalars where scalar == "\n" {
                count += 1
            }
            let lineNumbers: String? = count >= 2
                ? (1...count).map(String.init).joined(separator: "\n")
                : nil
            return PreparedCodePlate(
                title: renderedTitle,
                highlightedCode: highlight(visible),
                lineCount: count,
                lineNumberText: lineNumbers,
                expectedOutput: (trimmedOutput?.isEmpty == false) ? expectedOutput : nil,
                description: renderedDesc
            )
        }

        var blocks: [PreparedReaderBlock] = []
        blocks.reserveCapacity(64)

        // 0. Top scroll anchor
        blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-top",
                topSpacing: 0,
                scrollAnchorId: "chapter-top-\(chapter.id)",
                kind: .topAnchor(chapterId: chapter.id)
            )
        )

        // 1. Sculptural Swiss-Japanese Monograph Opener
        let openerTitle = inline(chapter.title, codeSize: titleCodeSize, showBackground: false)
        let openerSubtitle: AttributedString? = chapter.subtitle.isEmpty
            ? nil
            : inline(chapter.subtitle, codeSize: max(14, fontScale.codePointSize), showBackground: false)
        let epigraphQuote: AttributedString? = chapter.epigraph.map {
            inline($0.quote, codeSize: bodyCodeSize, showBackground: false)
        }
        let epigraphSource: String? = {
            guard let source = chapter.epigraph?.source, !source.isEmpty else { return nil }
            return source
        }()

        let goals: [PreparedLearningGoal] = chapter.learningGoals.enumerated().map { idx, goal in
            PreparedLearningGoal(
                id: "ch\(chapter.id)-goal-\(idx)",
                indexLabel: String(format: "%02d", idx + 1),
                text: inline(goal, codeSize: smallCodeSize)
            )
        }

        blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-opener",
                topSpacing: 0,
                kind: .opener(
                    PreparedOpener(
                        chapterId: chapter.id,
                        formattedNumber: chapter.formattedNumber,
                        chapterNumberLabel: "第 \(chapter.formattedNumber) 章",
                        stageLabel: chapter.stageLabel.trimmingCharacters(in: .whitespacesAndNewlines),
                        difficulty: chapter.difficulty.trimmingCharacters(in: .whitespacesAndNewlines),
                        readingMinutesLabel: "\(chapter.readingMinutes) 分钟",
                        title: openerTitle,
                        subtitle: openerSubtitle,
                        epigraphQuote: epigraphQuote,
                        epigraphSource: epigraphSource,
                        learningGoals: goals
                    )
                )
            )
        )

        // 1.5 Restored Inline Concept Media Plate (Paused-by-default Manim HD Video & Interactive Lottie Figures)
        if !snapshot.conceptMediaItems.isEmpty {
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-concept-media",
                    isBreakout: snapshot.conceptMediaItems.count > 1,
                    topSpacing: 26,
                    scrollAnchorId: "chapter-\(chapter.id)-media",
                    kind: .conceptMedia(
                        PreparedConceptMedia(
                            chapterId: chapter.id,
                            items: snapshot.conceptMediaItems
                        )
                    )
                )
            )
        }

        // 2. Main Sections — 100% flattened 1-to-1 blocks for locked 120fps LazyVStack virtualization
        let totalSections = chapter.sections.count
        for (sectionIdx, section) in chapter.sections.enumerated() {
            let secPrefix = "ch\(chapter.id)-sec-\(section.id)"

            blocks.append(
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
                            heading: inline(section.heading, codeSize: headingCodeSize, showBackground: false)
                        )
                    )
                )
            )

            let hasLead = section.lead.map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
            if let lead = section.lead, hasLead {
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-lead",
                        topSpacing: 18,
                        kind: .leadParagraph(inline(lead, codeSize: fontScale.codePointSize))
                    )
                )
            }

            for (pIdx, paragraph) in section.content.enumerated() {
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-p-\(pIdx)",
                        topSpacing: pIdx == 0 ? (hasLead ? 22 : 20) : 26,
                        kind: .bodyParagraph(inline(paragraph, codeSize: bodyCodeSize))
                    )
                )
            }

            if let keyPoints = section.keyPoints, !keyPoints.isEmpty {
                let renderedPoints = keyPoints.map { inline($0, codeSize: smallCodeSize) }
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-keypoints",
                        topSpacing: 28,
                        kind: .keyPoints(PreparedKeyPoints(points: renderedPoints))
                    )
                )
            }

            if let contrast = section.imperativeContrast {
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-contrast",
                        isBreakout: true,
                        topSpacing: 32,
                        kind: .imperativeContrast(
                            PreparedContrast(
                                title: inline(contrast.title, codeSize: cardTitleCodeSize, showBackground: false),
                                imperativeLabel: contrast.imperativeLabel ?? "命令式写法",
                                imperativeCode: AttributedString(contrast.imperative),
                                haskellCode: highlight(contrast.haskell),
                                insight: inline(contrast.insight, codeSize: smallCodeSize)
                            )
                        )
                    )
                )
            }

            if let derivation = section.derivation {
                let steps = derivation.steps.enumerated().map { idx, step in
                    PreparedDerivationStep(
                        id: "\(secPrefix)-deriv-step-\(idx)",
                        indexLabel: String(format: "%02d", idx + 1),
                        expression: highlight(step.expression),
                        rawExpression: step.expression,
                        note: inline(step.note, codeSize: max(12, smallCodeSize - 0.5)),
                        rawNote: step.note
                    )
                }
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-derivation",
                        topSpacing: 32,
                        kind: .derivation(
                            PreparedDerivation(
                                title: inline(derivation.title, codeSize: cardTitleCodeSize, showBackground: false),
                                steps: steps
                            )
                        )
                    )
                )
            }

            if let pitfall = section.pitfall {
                let wrong = pitfall.wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines)
                let right = pitfall.rightCode?.trimmingCharacters(in: .whitespacesAndNewlines)
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-pitfall",
                        topSpacing: 28,
                        kind: .pitfall(
                            PreparedPitfall(
                                title: inline(pitfall.title, codeSize: cardTitleCodeSize, showBackground: false),
                                body: inline(pitfall.body, codeSize: bodyCodeSize),
                                wrongCode: (wrong?.isEmpty == false) ? highlight(pitfall.wrongCode!) : nil,
                                rightCode: (right?.isEmpty == false) ? highlight(pitfall.rightCode!) : nil
                            )
                        )
                    )
                )
            }

            if let code = section.code {
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-code-\(code.id)",
                        topSpacing: 28,
                        kind: .codePlate(
                            buildCodePlate(
                                title: code.title,
                                code: code.code,
                                displayCode: code.displayCode,
                                expectedOutput: code.expectedOutput,
                                description: code.description
                            )
                        )
                    )
                )
            }

            if let extraCodes = section.extraCodes, !extraCodes.isEmpty {
                for (eIdx, extra) in extraCodes.enumerated() {
                    blocks.append(
                        PreparedReaderBlock(
                            id: "\(secPrefix)-extra-\(extra.id)-\(eIdx)",
                            topSpacing: 22,
                            kind: .codePlate(
                                buildCodePlate(
                                    title: extra.title,
                                    code: extra.code,
                                    displayCode: extra.displayCode,
                                    expectedOutput: extra.expectedOutput,
                                    description: extra.description
                                )
                            )
                        )
                    )
                }
            }

            if let reductionId = section.embedReduction,
               let scenario = snapshot.reductionsById[reductionId] {
                let primary = scenario.variants.first
                let expr = primary?.expression.trimmingCharacters(in: .whitespacesAndNewlines)
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-reduction-\(scenario.id)",
                        topSpacing: 30,
                        kind: .reductionHandoff(
                            PreparedReductionHandoff(
                                scenarioId: scenario.id,
                                num: scenario.num,
                                totalSteps: primary?.steps.count ?? 0,
                                title: inline(scenario.title, codeSize: bridgeTitleCodeSize, showBackground: false),
                                rawTitle: scenario.title,
                                tagline: scenario.tagline.isEmpty ? nil : inline(scenario.tagline, codeSize: smallCodeSize),
                                highlightedExpression: (expr?.isEmpty == false) ? highlight(primary!.expression) : nil
                            )
                        )
                    )
                )
            }
        }

        // 3. Chapter Knowledge Appendix
        let knowledge = snapshot.knowledge
        let hasExtensions = !(knowledge?.ghcExtensions.isEmpty ?? true)
        let hasInsights = !(knowledge?.deepInsights.isEmpty ?? true)
        let hasLinks = !(knowledge?.relatedReductionIds.isEmpty ?? true)
            || !(knowledge?.relatedTypeclassIds.isEmpty ?? true)
            || !snapshot.hackageItems.isEmpty
        let hasAppendix = hasExtensions || hasInsights || hasLinks

        if hasAppendix {
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-appendix-header",
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-appendix",
                    kind: .monographDivision(
                        anchorId: "chapter-\(chapter.id)-appendix",
                        indexLabel: "附",
                        title: "延伸典籍与生态联动",
                        subtitle: "结合 GHC 语言扩展、HaskellWiki 讨论与站内工具深化本章抽象。"
                    )
                )
            )

            if hasLinks, let knowledge {
                let reductionLinks = knowledge.relatedReductionIds.map { rid in
                    PreparedCrossLinkItem(
                        id: "red-\(rid)",
                        label: snapshot.reductionsById[rid]?.shortTitle ?? rid,
                        target: rid
                    )
                }
                let typeclassLinks = knowledge.relatedTypeclassIds.map { tid in
                    PreparedCrossLinkItem(id: "tc-\(tid)", label: tid, target: tid)
                }
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-crosslinks",
                        topSpacing: 18,
                        kind: .crossLinks(
                            PreparedCrossLinks(
                                reductions: reductionLinks,
                                typeclasses: typeclassLinks,
                                hackageNames: snapshot.hackageItems.map(\.name)
                            )
                        )
                    )
                )
            }

            if hasExtensions, let extensions = knowledge?.ghcExtensions {
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-ext-subhead",
                        topSpacing: 28,
                        kind: .minorSubheading("GHC 语言扩展")
                    )
                )

                for (idx, ext) in extensions.enumerated() {
                    blocks.append(
                        PreparedReaderBlock(
                            id: "ch\(chapter.id)-ext-\(idx)-\(ext.name)",
                            topSpacing: idx == 0 ? 14 : 20,
                            kind: .ghcExtension(
                                PreparedGhcExtension(
                                    name: ext.name,
                                    status: ext.status,
                                    since: ext.since,
                                    isDefault: ext.status.contains("默认"),
                                    pragma: ext.pragma,
                                    summary: inline(ext.summary, codeSize: smallCodeSize),
                                    example: buildCodePlate(title: "\(ext.name) 示例", code: ext.example)
                                )
                            )
                        )
                    )
                }
            }

            if hasInsights, let insights = knowledge?.deepInsights {
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-insight-subhead",
                        topSpacing: 32,
                        kind: .minorSubheading("深度洞察")
                    )
                )

                for (idx, insight) in insights.enumerated() {
                    let trimmedCode = insight.code?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let codePlate: PreparedCodePlate? = (trimmedCode?.isEmpty == false)
                        ? buildCodePlate(title: nil, code: insight.code!)
                        : nil
                    blocks.append(
                        PreparedReaderBlock(
                            id: "ch\(chapter.id)-insight-\(idx)-\(insight.title)",
                            topSpacing: idx == 0 ? 14 : 24,
                            kind: .deepInsight(
                                PreparedDeepInsight(
                                    tag: insight.tag,
                                    source: insight.source,
                                    title: inline(insight.title, codeSize: bridgeTitleCodeSize, showBackground: false),
                                    body: inline(insight.body, codeSize: bodyCodeSize),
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
            blocks.append(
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
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-pitfall-summary-\(idx)",
                        topSpacing: idx == 0 ? 16 : 12,
                        kind: .pitfallSummaryItem(
                            PreparedPitfallSummaryItem(
                                indexLabel: String(format: "%02d", idx + 1),
                                title: inline(item.title, codeSize: cardTitleCodeSize, showBackground: false),
                                detail: inline(item.detail, codeSize: smallCodeSize)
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
                    text: inline(text, codeSize: bodyCodeSize),
                    rawText: text
                )
            }
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-takeaways",
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-takeaways",
                    kind: .takeaways(PreparedTakeaways(chapterId: chapter.id, items: items))
                )
            )
        }

        // 6. Interactive Quizzes (flattened 1 block per quiz!)
        if !chapter.quizzes.isEmpty {
            let answerMap = Dictionary(uniqueKeysWithValues: chapter.quizzes.map { ($0.id, $0.correctIndex) })
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-quizzes-header",
                    isBreakout: true,
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-quizzes",
                    kind: .quizzesHeader(PreparedQuizHeader(chapterId: chapter.id, quizAnswerMap: answerMap))
                )
            )

            for (idx, quiz) in chapter.quizzes.enumerated() {
                let options = quiz.options.enumerated().map { optIdx, optText in
                    let letter = optIdx < quizLetters.count ? quizLetters[optIdx] : "\(optIdx + 1)"
                    return PreparedQuizOption(
                        id: optIdx,
                        letter: letter,
                        text: inline(optText, codeSize: max(13, bodyCodeSize)),
                        rawText: optText
                    )
                }
                let trimmedCheck = quiz.codeCheck?.trimmingCharacters(in: .whitespacesAndNewlines)
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-quiz-\(quiz.id)",
                        isBreakout: true,
                        topSpacing: idx == 0 ? 22 : 24,
                        kind: .quiz(
                            PreparedQuiz(
                                quizId: quiz.id,
                                numberLabel: String(format: "%02d", idx + 1),
                                question: inline(quiz.question, codeSize: max(13.5, bodyCodeSize)),
                                options: options,
                                correctIndex: quiz.correctIndex,
                                hint: inline("提示：\(quiz.hint)", codeSize: hintCodeSize),
                                explanation: inline(quiz.explanation, codeSize: smallCodeSize),
                                highlightedCodeCheck: (trimmedCheck?.isEmpty == false) ? highlight(quiz.codeCheck!) : nil
                            )
                        )
                    )
                )
            }
        }

        // 7. Interactive Exercises (flattened 1 block per exercise!)
        if !chapter.exercises.isEmpty {
            blocks.append(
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

            for (idx, exercise) in chapter.exercises.enumerated() {
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-exercise-\(idx)",
                        isBreakout: true,
                        topSpacing: idx == 0 ? 22 : 20,
                        kind: .exercise(
                            PreparedExercise(
                                numberLabel: String(format: "%02d", idx + 1),
                                prompt: inline(exercise.prompt, codeSize: bodyCodeSize),
                                hint: inline(exercise.hint, codeSize: smallCodeSize),
                                solutionPlate: buildCodePlate(title: "参考解答", code: exercise.solution)
                            )
                        )
                    )
                )
            }
        }

        // 8. Marginalia Notes & Apple Pencil Scratchpad
        blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-notes",
                topSpacing: 56,
                scrollAnchorId: "chapter-\(chapter.id)-notes",
                kind: .notes(chapterId: chapter.id)
            )
        )

        // 9. Expressive Architectural Spread Footer (+ optional Next Preview)
        let prevTarget = snapshot.previousChapter.map { prev in
            PreparedChapterNavTarget(
                id: prev.id,
                formattedNumber: prev.formattedNumber,
                title: inline(prev.title, codeSize: navTitleCodeSize, showBackground: false),
                rawTitle: prev.title
            )
        }
        let nextTarget = snapshot.nextChapter.map { next in
            PreparedChapterNavTarget(
                id: next.id,
                formattedNumber: next.formattedNumber,
                title: inline(next.title, codeSize: navTitleCodeSize, showBackground: false),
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
                previewText: inline(text, codeSize: smallCodeSize)
            )
        }()

        blocks.append(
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

        let cacheKey = PreparedChapterCacheKey(
            chapterId: chapter.id,
            paletteKey: palette.cacheKey,
            fontScale: fontScale
        )

        return PreparedChapterContent(
            key: cacheKey,
            chapterId: chapter.id,
            formattedNumber: chapter.formattedNumber,
            title: openerTitle,
            hasAppendix: hasAppendix,
            blocks: blocks
        )
    }
}

// MARK: - Chapter Reader View (120fps Swiss-Japanese Mathematical Monograph)

public struct ChapterReaderView: View {
    private let chapterIdOverride: Int?
    @Binding private var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var studioFontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var standaloneChapterId: Int?
    @State private var hasSavedScratchpad: Bool = false
    @State private var showLocalScratchpad: Bool = false

    // Isolated scroll model: NEVER read inside `ChapterReaderView.body`!
    @State private var scrollState = ReaderScrollState()

    // Quantized viewport metrics (rounded to 20pt buckets so zero layout churn)
    @State private var quantizedViewportWidth: CGFloat = 960

    // Pre-rendered off-main-thread chapter blocks
    @State private var preparedContent: PreparedChapterContent? = nil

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

    private var preparationKey: PreparedChapterCacheKey {
        PreparedChapterCacheKey(
            chapterId: effectiveChapterId,
            paletteKey: palette.cacheKey,
            fontScale: studioFontScale
        )
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var isWideDetail: Bool {
        quantizedViewportWidth >= 740
    }

    private var canShowMediaDiptych: Bool {
        quantizedViewportWidth >= 780
    }

    private var proseMaxWidth: CGFloat {
        EditorialMetrics.adaptiveReadingWidth(for: quantizedViewportWidth)
    }

    private var breakoutMaxWidth: CGFloat {
        min(proseMaxWidth + 116, EditorialMetrics.breakoutMaxWidth)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            // Static Metal paper-grain backdrop applied ONCE behind the ScrollView (zero shader cost per cell)
            StudioCanvasBackdrop()

            if let prepared = resolvedPreparedContent {
                ReaderScrollCanvasView(
                    prepared: prepared,
                    fontScale: studioFontScale,
                    proseMaxWidth: proseMaxWidth,
                    breakoutMaxWidth: breakoutMaxWidth,
                    isRegularWidth: isRegularWidth,
                    isWideDetail: isWideDetail,
                    canShowMediaDiptych: canShowMediaDiptych,
                    hasSavedScratchpad: hasSavedScratchpad,
                    scrollState: scrollState,
                    scrollTargetSectionId: $scrollTargetSectionId,
                    onOpenScratchpad: { openScratchpad(for: effectiveChapterId) },
                    onNavigateChapter: navigateToChapter
                )
            } else if !repository.isCoreLoaded || activeChapter != nil {
                VStack(spacing: 14) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在排版精读专著…")
                        .font(EditorialFonts.scaledCaption(studioFontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "book.closed")
                        .font(.largeTitle)
                        .foregroundStyle(palette.mutedInk)
                    Text("未找到第 \(effectiveChapterId) 章内容")
                        .font(EditorialFonts.scaledHeading(studioFontScale))
                        .foregroundStyle(palette.ink)
                    Button("返回第 01 章") {
                        navigateToChapter(1)
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Dedicated leaf progress hairline — the ONLY view invalidated while scrolling
            ReaderProgressHairlineView(scrollState: scrollState)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            (proxy.size.width / 20.0).rounded() * 20.0
        } action: { width in
            if width > 0 && abs(quantizedViewportWidth - width) >= 20 {
                quantizedViewportWidth = width
            }
        }
        .toolbar {
            readerToolbarContent
        }
        .sheet(isPresented: $showLocalScratchpad) {
            PencilScratchpadView(chapterId: effectiveChapterId)
                .presentationDetents([.large])
        }
        .task(id: preparationKey) {
            await prepareChapterContent(for: preparationKey)
        }
        .onAppear {
            refreshScratchpadStatus()
        }
        .onChange(of: effectiveChapterId) { _, _ in
            scrollState.progress = 0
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

    private var resolvedPreparedContent: PreparedChapterContent? {
        if let cached = ReaderChapterPreparationCache.shared.get(preparationKey) {
            return cached
        }
        if let preparedContent, preparedContent.chapterId == effectiveChapterId {
            return preparedContent
        }
        return nil
    }

    // MARK: - Off-Main-Thread Chapter Preparation (LRU-3 Cache)

    private func prepareChapterContent(for key: PreparedChapterCacheKey) async {
        if let hit = ReaderChapterPreparationCache.shared.get(key) {
            if preparedContent?.key != hit.key {
                preparedContent = hit
            }
            return
        }

        guard let chapter = repository.chapter(id: key.chapterId) else {
            preparedContent = nil
            return
        }

        let knowledge = repository.knowledge(forChapter: chapter.id)
        let prevChapter = repository.chapter(id: chapter.id - 1).map { ($0.id, $0.formattedNumber, $0.title) }
        let nextChapter = repository.chapter(id: chapter.id + 1).map { ($0.id, $0.formattedNumber, $0.title) }

        var neededReductionIds = Set<String>()
        for section in chapter.sections {
            if let rid = section.embedReduction {
                neededReductionIds.insert(rid)
            }
        }
        if let knowledge {
            for rid in knowledge.relatedReductionIds {
                neededReductionIds.insert(rid)
            }
        }

        var reductionsById: [String: ReductionScenario] = [:]
        reductionsById.reserveCapacity(neededReductionIds.count)
        for rid in neededReductionIds {
            if let scenario = repository.reductionScenario(id: rid) {
                reductionsById[rid] = scenario
            }
        }

        let hackageItems = repository.hackageSignatures(for: chapter.hackageRefs)
        let conceptMediaItems: [PreparedConceptMediaItem] = repository
            .chapterConceptAnimations(forChapter: chapter.id)
            .filter { !$0.isMastheadOrChromeAsset && $0.resourceName != "lambda_masthead_pulse" }
            .map { item in
                PreparedConceptMediaItem(
                    id: item.id,
                    item: item,
                    mediaURL: item.isVideo ? repository.mediaURL(forResource: item.resourceName) : nil
                )
            }
        let snapshot = PreparedChapterBuilder.Snapshot(
            chapter: chapter,
            knowledge: knowledge,
            conceptMediaItems: conceptMediaItems,
            previousChapter: prevChapter,
            nextChapter: nextChapter,
            reductionsById: reductionsById,
            hackageItems: hackageItems,
            palette: palette,
            fontScale: key.fontScale
        )

        let built = await Task.detached(priority: .userInitiated) {
            PreparedChapterBuilder.build(from: snapshot)
        }.value

        guard !Task.isCancelled else { return }
        ReaderChapterPreparationCache.shared.set(built, for: key)
        if preparationKey == key {
            preparedContent = built
        }
    }

    // MARK: - Calm 3-Button Reader Toolbar (Unified 2-Theme Appearance · Apple Pencil · More)

    @ToolbarContentBuilder
    private var readerToolbarContent: some ToolbarContent {
        if let chapter = activeChapter {
            ToolbarItemGroup(placement: .topBarTrailing) {
                // 1. Unified 2-theme appearance control (柔白 / 墨夜 + A- / 标准 / A+)
                StudioAppearanceButton()

                // 2. Apple Pencil Scratchpad
                Button {
                    openScratchpad(for: chapter.id)
                } label: {
                    Image(systemName: hasSavedScratchpad ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
                        .foregroundStyle(hasSavedScratchpad ? palette.accent : palette.ink)
                }
                .hoverEffect(.highlight)
                .accessibilityLabel(hasSavedScratchpad ? "打开本章 Apple Pencil 草稿纸（已有笔记）" : "打开本章 Apple Pencil 草稿纸")
                .help("Apple Pencil 草稿纸")

                // 3. More Chapter Actions Menu
                ReaderMoreActionsMenu(chapter: chapter) {
                    openWindow(id: "chapter-window", value: chapter.id)
                }
            }
        }
    }

    // MARK: - Helpers

    private func openScratchpad(for chapterId: Int) {
        if chapterIdOverride != nil {
            showLocalScratchpad = true
        } else {
            store.activeChapterId = chapterId
            store.showScratchpad = true
        }
    }

    private func navigateToChapter(_ targetId: Int) {
        let maxChapterId = max(repository.chapters.last?.id ?? 18, 1)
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

// MARK: - Isolated Toolbar More Menu (Keeps Bookmark/Completion Reads Out of Reader Body)

private struct ReaderMoreActionsMenu: View {
    let chapter: Chapter
    let onOpenNewWindow: () -> Void

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        let isBookmarked = store.bookmarkedChapterIds.contains(chapter.id)
        let isCompleted = store.completedChapterIds.contains(chapter.id)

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

            Button(action: onOpenNewWindow) {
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

// MARK: - Dedicated Scroll Canvas (Flat 1-to-1 LazyVStack, Zero Re-evaluation During Scroll)

private struct ReaderScrollCanvasView: View {
    let prepared: PreparedChapterContent
    let fontScale: ReaderFontScale
    let proseMaxWidth: CGFloat
    let breakoutMaxWidth: CGFloat
    let isRegularWidth: Bool
    let isWideDetail: Bool
    let canShowMediaDiptych: Bool
    let hasSavedScratchpad: Bool
    let scrollState: ReaderScrollState
    @Binding var scrollTargetSectionId: String?
    let onOpenScratchpad: () -> Void
    let onNavigateChapter: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var proseHorizontalPadding: CGFloat {
        isRegularWidth ? 44 : 20
    }

    private var breakoutHorizontalPadding: CGFloat {
        isRegularWidth ? 32 : 16
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .center, spacing: 0) {
                    ForEach(prepared.blocks) { block in
                        ReaderFlatBlockRow(
                            block: block,
                            fontScale: fontScale,
                            isWideDetail: isWideDetail,
                            canShowMediaDiptych: canShowMediaDiptych,
                            hasSavedScratchpad: hasSavedScratchpad,
                            scrollState: scrollState,
                            onOpenScratchpad: onOpenScratchpad,
                            onNavigateChapter: onNavigateChapter
                        )
                        .frame(
                            maxWidth: block.isBreakout ? breakoutMaxWidth : proseMaxWidth,
                            alignment: .leading
                        )
                        .padding(.horizontal, block.isBreakout ? breakoutHorizontalPadding : proseHorizontalPadding)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, block.topSpacing)
                        .id(block.scrollAnchorId ?? block.id)
                    }
                }
                .padding(.top, isRegularWidth ? 32 : 18)
                .padding(.bottom, 84)
                .frame(maxWidth: .infinity)
            }
            .modifier(ReaderScrollProgressModifier(scrollState: scrollState))
            .modifier(ReaderSoftScrollEdgeModifier())
            .onChange(of: scrollTargetSectionId) { _, targetId in
                guard let targetId, !targetId.isEmpty else { return }
                scrollToTarget(targetId, using: proxy)
            }
            .onChange(of: prepared.chapterId) { _, newChapterId in
                scrollToTarget("chapter-top-\(newChapterId)", using: proxy)
            }
        }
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
}

// MARK: - Flat 1-to-1 Block Dispatcher (Constant Single Row Per ForEach Item)

private struct ReaderFlatBlockRow: View {
    let block: PreparedReaderBlock
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let canShowMediaDiptych: Bool
    let hasSavedScratchpad: Bool
    let scrollState: ReaderScrollState
    let onOpenScratchpad: () -> Void
    let onNavigateChapter: (Int) -> Void

    @Environment(\.editorialPalette) private var palette

    var body: some View {
        switch block.kind {
        case .topAnchor:
            Color.clear
                .frame(height: 1)

        case .opener(let opener):
            MonographOpenerView(opener: opener, fontScale: fontScale, isWideDetail: isWideDetail)

        case .conceptMedia(let media):
            MonographConceptMediaBlockView(
                media: media,
                fontScale: fontScale,
                canShowDiptych: canShowMediaDiptych
            )

        case .sectionHeading(let heading):
            MonographSectionHeadingLeaf(
                heading: heading,
                fontScale: fontScale,
                palette: palette
            )
            .equatable()
            .onAppear {
                if #unavailable(iOS 18.0) {
                    let estimated = Double(heading.index + 1) / Double(max(heading.totalSections, 1))
                    if estimated > scrollState.progress {
                        scrollState.progress = min(1.0, estimated)
                    }
                }
            }

        case .leadParagraph(let text):
            MonographLeadParagraphLeaf(text: text, fontScale: fontScale, palette: palette)
                .equatable()

        case .bodyParagraph(let text):
            MonographBodyParagraphLeaf(text: text, fontScale: fontScale, palette: palette)
                .equatable()

        case .keyPoints(let points):
            MonographKeyPointsLeaf(points: points, fontScale: fontScale, palette: palette)
                .equatable()

        case .imperativeContrast(let contrast):
            MonographContrastLeaf(
                contrast: contrast,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .derivation(let derivation):
            MonographDerivationLeaf(derivation: derivation, fontScale: fontScale, palette: palette)
                .equatable()

        case .pitfall(let pitfall):
            MonographPitfallLeaf(
                pitfall: pitfall,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .codePlate(let plate):
            MonographCodePlateLeaf(plate: plate, fontScale: fontScale, palette: palette)
                .equatable()

        case .reductionHandoff(let handoff):
            MonographReductionBridgeView(handoff: handoff, fontScale: fontScale)

        case .monographDivision(_, let indexLabel, let title, let subtitle):
            MonographDivisionHeaderLeaf(
                indexLabel: indexLabel,
                title: title,
                subtitle: subtitle,
                fontScale: fontScale,
                palette: palette
            )
            .equatable()

        case .crossLinks(let links):
            MonographCrossLinksView(links: links)

        case .minorSubheading(let title):
            MonographMinorSubheadingLeaf(title: title, fontScale: fontScale, palette: palette)
                .equatable()

        case .ghcExtension(let ext):
            MonographGhcExtensionLeaf(ext: ext, fontScale: fontScale, palette: palette)
                .equatable()

        case .deepInsight(let insight):
            MonographDeepInsightLeaf(insight: insight, fontScale: fontScale, palette: palette)
                .equatable()

        case .pitfallSummaryItem(let item):
            MonographPitfallSummaryLeaf(item: item, fontScale: fontScale, palette: palette)
                .equatable()

        case .takeaways(let takeaways):
            MonographTakeawaysView(takeaways: takeaways, fontScale: fontScale)

        case .quizzesHeader(let header):
            MonographQuizzesHeaderView(header: header)

        case .quiz(let quiz):
            MonographQuizBlockView(quiz: quiz, fontScale: fontScale)

        case .exercise(let exercise):
            MonographExerciseBlockView(exercise: exercise, fontScale: fontScale)

        case .notes(let chapterId):
            MonographNotesSectionView(
                chapterId: chapterId,
                hasSavedScratchpad: hasSavedScratchpad,
                fontScale: fontScale,
                onOpenScratchpad: onOpenScratchpad
            )

        case .footer(let footer):
            MonographChapterFooterView(
                footer: footer,
                isWideDetail: isWideDetail,
                onNavigateChapter: onNavigateChapter
            )
        }
    }
}

// MARK: - Top 2pt Reading Progress Hairline (Sole Observer of `scrollState.progress`)

private struct ReaderProgressHairlineView: View {
    let scrollState: ReaderScrollState

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let clamped = min(max(scrollState.progress, 0.0), 1.0)
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(palette.hairline.opacity(0.55))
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

// MARK: - Isolated Scroll Progress Modifier (NEVER Mutates Parent @State)

private struct ReaderScrollProgressModifier: ViewModifier {
    let scrollState: ReaderScrollState

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: Int.self) { geo in
                let maxOffset = max(1, geo.contentSize.height - geo.containerSize.height)
                let raw = (geo.contentOffset.y + geo.contentInsets.top) / maxOffset
                let clamped = min(max(raw, 0.0), 1.0)
                return Int((clamped * 200).rounded())
            } action: { _, bucket in
                let next = Double(bucket) / 200.0
                if abs(next - scrollState.progress) >= 0.005 {
                    scrollState.progress = next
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

// MARK: - 1. Museum-Grade Swiss-Japanese Monograph Opener (Zero Numeral Overlap)

private struct MonographOpenerView: View {
    let opener: PreparedOpener
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            // 1. Architectural Colophon Folio Bar
            VStack(alignment: .leading, spacing: 12) {
                HairlineDivider(structural: true)

                colophonBar
            }

            // 2. Sculptural Swiss-Japanese 2-Column / Stacked Title Composition (ZERO Overlap Guaranteed)
            if isWideDetail {
                HStack(alignment: .top, spacing: 24) {
                    // Dedicated Left Editorial Margin Lane
                    VStack(alignment: .leading, spacing: 10) {
                        Text(opener.formattedNumber)
                            .font(.system(size: round(58 * fontScale.scaleFactor), weight: .light, design: .serif).monospacedDigit())
                            .foregroundStyle(palette.ink.opacity(palette.isDark ? 0.88 : 0.84))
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
                            .foregroundStyle(palette.ink.opacity(palette.isDark ? 0.88 : 0.84))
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

            // 3. Tactile Architectural Epigraph Block (Aligned to the Swiss Margin Grid)
            if let quote = opener.epigraphQuote {
                if isWideDetail {
                    HStack(alignment: .top, spacing: 24) {
                        // Sculptural quotation glyph tucked quietly inside the 82pt editorial margin lane
                        Text("“")
                            .font(.system(size: round(32 * fontScale.scaleFactor), weight: .light, design: .serif))
                            .foregroundStyle(palette.accent.opacity(0.62))
                            .offset(y: -6)
                            .frame(width: 82, alignment: .trailing)
                            .accessibilityHidden(true)

                        // 1.5pt vertical accent rail continuing the exact x=106pt architectural spine
                        Rectangle()
                            .fill(palette.accent.opacity(palette.isHighContrast ? 0.90 : 0.55))
                            .frame(width: 1.5)
                            .accessibilityHidden(true)

                        // Quote + attribution flush-aligned with Title & Subtitle at x=131.5pt
                        VStack(alignment: .leading, spacing: 8) {
                            Text(quote)
                                .font(.system(size: round(16.5 * fontScale.scaleFactor), weight: .regular, design: .serif).italic())
                                .foregroundStyle(palette.ink.opacity(0.90))
                                .lineSpacing(8)
                                .fixedSize(horizontal: false, vertical: true)

                            if let source = opener.epigraphSource {
                                Text("— \(source)")
                                    .font(EditorialFonts.scaledFootnote(fontScale).italic())
                                    .foregroundStyle(palette.mutedInk)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 2)
                } else {
                    HStack(alignment: .top, spacing: 14) {
                        Rectangle()
                            .fill(palette.accent.opacity(palette.isHighContrast ? 0.90 : 0.55))
                            .frame(width: 1.5)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 8) {
                            Text(quote)
                                .font(.system(size: round(16 * fontScale.scaleFactor), weight: .regular, design: .serif).italic())
                                .foregroundStyle(palette.ink.opacity(0.90))
                                .lineSpacing(7.5)
                                .fixedSize(horizontal: false, vertical: true)

                            if let source = opener.epigraphSource {
                                Text("— \(source)")
                                    .font(EditorialFonts.scaledFootnote(fontScale).italic())
                                    .foregroundStyle(palette.mutedInk)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 2)
                }
            }

            // 4. Clean Hairline-Bounded Preface Objectives (Silky EditorialFluidDisclosure, collapsed by default)
            if !opener.learningGoals.isEmpty {
                MonographObjectivesIndexView(
                    goals: opener.learningGoals,
                    fontScale: fontScale
                )
            } else {
                HairlineDivider(structural: true)
            }
        }
    }

    private var titleDeckColumn: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(opener.title)
                .font(EditorialFonts.readerTitle(scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if let subtitle = opener.subtitle {
                Text(subtitle)
                    .font(EditorialFonts.readerLead(scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var colophonBar: some View {
        let metaSummary = [opener.difficulty, opener.readingMinutesLabel]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 10) {
                colophonLeading
                Spacer(minLength: 12)
                colophonTrailing(metaSummary: metaSummary)
            }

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

/// Isolated silky collapsible index for chapter learning goals (`研读目标`).
private struct MonographObjectivesIndexView: View {
    let goals: [PreparedLearningGoal]
    let fontScale: ReaderFontScale

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var isExpanded: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()

            EditorialFluidDisclosure(
                isExpanded: $isExpanded,
                showChevron: true,
                chevronTint: palette.accent,
                headerPadding: EdgeInsets(top: 12, leading: 4, bottom: 12, trailing: 4),
                contentSpacing: 0,
                showDividerWhenExpanded: false,
                accessibilityExpandLabel: "展开本章 \(goals.count) 项研读目标",
                accessibilityCollapseLabel: "收起本章研读目标"
            ) { expanded in
                HStack(spacing: 10) {
                    Text("研读目标")
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)

                    Text("·")
                        .font(EditorialFonts.scaledCode(12, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)

                    Text("\(goals.count) 项核心脉络")
                        .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 8)

                    Text(expanded ? "收起" : "展开")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .contentTransition(.opacity)
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion),
                            value: expanded
                        )
                }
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
                                .fixedSize(horizontal: false, vertical: true)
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

/// Museum-grade inline monograph plate for restored paused-by-default Manim HD Videos & Lottie Concept Figures.
private struct MonographConceptMediaBlockView: View {
    let media: PreparedConceptMedia
    let fontScale: ReaderFontScale
    let canShowDiptych: Bool

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    private var hasVideoAndLottie: Bool {
        media.items.contains(where: \.item.isVideo) && media.items.contains(where: \.item.isLottie)
    }

    private var plateHeading: String {
        if hasVideoAndLottie {
            return "概念动态演示 · Manim 短片与交互图解"
        }
        if media.items.contains(where: \.item.isVideo) {
            return "概念动态演示 · Manim 高清短片"
        }
        return "概念动态图解 · 交互式步进演示"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("图解")
                    .font(EditorialFonts.scaled(12, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .accessibilityHidden(true)

                Text(plateHeading)
                    .font(
                        EditorialFonts.scaled(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)

                Spacer(minLength: 8)

                if canShowDiptych {
                    Text("默认静止 · 轻点播放")
                        .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }
            }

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
}

private struct MonographChapterCompletionBadge: View {
    let chapterId: Int
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        if store.completedChapterIds.contains(chapterId) {
            HStack(spacing: 4) {
                Text("·")
                    .font(EditorialFonts.scaledCode(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)

                Text("已精读")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.jade)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("本章已精读完成")
        }
    }
}

// MARK: - 2. Equatable Pre-Rendered Monograph Leaves (Zero Parsing Per Frame)

private struct MonographSectionHeadingLeaf: View, Equatable {
    let heading: PreparedSectionHeading
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text(heading.indexLabel)
                    .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                    .tracking(0.6)
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)

                HStack(spacing: 0) {
                    Rectangle()
                        .fill(palette.accent.opacity(palette.isHighContrast ? 0.95 : 0.72))
                        .frame(width: 22, height: 1.5)

                    Rectangle()
                        .fill(palette.structuralRule)
                        .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                }
                .accessibilityHidden(true)
            }

            Text(heading.heading)
                .font(EditorialFonts.readerHeading(scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

private struct MonographLeadParagraphLeaf: View, Equatable {
    let text: AttributedString
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        Text(text)
            .font(EditorialFonts.readerLead(scale: fontScale))
            .foregroundStyle(palette.ink.opacity(0.94))
            .lineSpacing(fontScale.lineSpacing + 0.5)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct MonographBodyParagraphLeaf: View, Equatable {
    let text: AttributedString
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        Text(text)
            .font(EditorialFonts.readerBody(scale: fontScale))
            .foregroundStyle(palette.ink.opacity(0.92))
            .lineSpacing(fontScale.lineSpacing)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct MonographKeyPointsLeaf: View, Equatable {
    let points: PreparedKeyPoints
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "bookmark.fill")
                        .font(.caption2)
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)

                    Text("核心要点")
                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                }

                VStack(alignment: .leading, spacing: 11) {
                    ForEach(Array(points.points.enumerated()), id: \.offset) { idx, point in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(String(format: "%02d", idx + 1))
                                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.accent.opacity(0.85))
                                .frame(minWidth: 18, alignment: .leading)
                                .accessibilityHidden(true)

                            Text(point)
                                .font(EditorialFonts.scaled(16, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(7 * fontScale.scaleMultiplier)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

private struct MonographCodePlateLeaf: View, Equatable {
    let plate: PreparedCodePlate
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        let codeFont = EditorialFonts.readerCode(scale: fontScale)
        let shouldShowGutter = plate.lineNumberText != nil

        HStack(alignment: .top, spacing: 0) {
            // Sculptural architectural left accent rail matching CodePlateView
            Rectangle()
                .fill(palette.accent.opacity(palette.isDark ? 0.72 : 0.58))
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                if let title = plate.title {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)

                        Spacer(minLength: 8)

                        Text("Haskell")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.codeMuted)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(palette.codeHeader.opacity(0.68))

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 0.5)
                        .accessibilityHidden(true)
                }

                // Code surface with fixed tabular line-number gutter (selection stays purely on code)
                HStack(alignment: .top, spacing: 0) {
                    if let lineNumbers = plate.lineNumberText {
                        Text(lineNumbers)
                            .font(codeFont.monospacedDigit())
                            .foregroundStyle(palette.codeMuted.opacity(palette.isHighContrast ? 1.0 : 0.78))
                            .lineSpacing(5.5)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.leading, 14)
                            .padding(.trailing, 10)
                            .padding(.vertical, 16)
                            .accessibilityHidden(true)

                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                            .padding(.vertical, 12)
                            .accessibilityHidden(true)
                    }

                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(plate.highlightedCode)
                            .font(codeFont)
                            .foregroundStyle(palette.codeInk)
                            .lineSpacing(5.5)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.leading, shouldShowGutter ? 14 : 18)
                            .padding(.trailing, 18)
                            .padding(.vertical, 16)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if plate.expectedOutput != nil || plate.description != nil {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 0.5)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 7) {
                        if let output = plate.expectedOutput {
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

                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(output)
                                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                                        .foregroundStyle(palette.codeInk.opacity(0.92))
                                        .textSelection(.enabled)
                                }
                            }
                        }

                        if let desc = plate.description {
                            Text(desc)
                                .font(EditorialFonts.scaledFootnote(fontScale))
                                .foregroundStyle(palette.codeMuted)
                                .lineSpacing(4.5 * fontScale.scaleMultiplier)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(palette.codeHeader.opacity(0.45))
                }
            }
        }
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

private struct MonographContrastLeaf: View, Equatable {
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
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.accentTint, in: Capsule())

                Text(contrast.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if isWideDetail {
                HStack(alignment: .top, spacing: 14) {
                    contrastPane(
                        label: contrast.imperativeLabel,
                        icon: "arrow.triangle.2.circlepath",
                        code: contrast.imperativeCode,
                        accent: palette.vermilion
                    )
                    contrastPane(
                        label: "Haskell 纯函数式",
                        icon: "checkmark.seal.fill",
                        code: contrast.haskellCode,
                        accent: palette.jade
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    contrastPane(
                        label: contrast.imperativeLabel,
                        icon: "arrow.triangle.2.circlepath",
                        code: contrast.imperativeCode,
                        accent: palette.vermilion
                    )
                    contrastPane(
                        label: "Haskell 纯函数式",
                        icon: "checkmark.seal.fill",
                        code: contrast.haskellCode,
                        accent: palette.jade
                    )
                }
            }

            HStack(alignment: .top, spacing: 12) {
                Rectangle()
                    .fill(palette.accent)
                    .frame(width: 2)
                    .accessibilityHidden(true)

                Text(contrast.insight)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(6.5 * fontScale.scaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)

            Rectangle()
                .fill(palette.hairline)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }

    private func contrastPane(label: String, icon: String, code: AttributedString, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(accent)
                .frame(height: 2.5)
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
            .padding(.vertical, 10)
            .background(palette.codeHeader.opacity(0.55))

            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(EditorialFonts.readerCode(scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(5.5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

private struct MonographDerivationLeaf: View, Equatable {
    let derivation: PreparedDerivation
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        let totalSteps = derivation.steps.count

        VStack(alignment: .leading, spacing: 18) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("等式推导")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.accentTint, in: Capsule())

                Text(derivation.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(derivation.steps.enumerated()), id: \.element.id) { idx, step in
                    let isLast = idx == totalSteps - 1
                    HStack(alignment: .top, spacing: 14) {
                        // Sculptural proof timeline rail
                        VStack(spacing: 4) {
                            Text(step.indexLabel)
                                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(isLast ? palette.jade : palette.accent)
                                .frame(minWidth: 24, alignment: .center)
                                .padding(.top, 10)

                            if !isLast {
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
                                Rectangle()
                                    .fill(isLast ? palette.jade : palette.accent.opacity(0.65))
                                    .frame(width: 2)
                                    .accessibilityHidden(true)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(step.expression)
                                        .font(EditorialFonts.readerCode(scale: fontScale))
                                        .foregroundStyle(palette.codeInk)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .background(palette.codeWell)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                            )

                            Text(step.note)
                                .font(EditorialFonts.scaledFootnote(fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(5.5 * fontScale.scaleMultiplier)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.leading, 2)
                        }
                        .padding(.bottom, isLast ? 0 : 16)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("第 \(step.indexLabel) 步：\(step.rawExpression)，说明：\(step.rawNote)")
                }
            }

            Rectangle()
                .fill(palette.hairline)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

private struct MonographPitfallLeaf: View, Equatable {
    let pitfall: PreparedPitfall
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.vermilion)
                .frame(width: 3)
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
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(pitfall.body)
                    .font(EditorialFonts.readerBody(scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(fontScale.lineSpacing - 1.5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                if pitfall.wrongCode != nil || pitfall.rightCode != nil {
                    if isWideDetail, let wrong = pitfall.wrongCode, let right = pitfall.rightCode {
                        HStack(alignment: .top, spacing: 12) {
                            pitfallCodeStrip(label: "常见误写", code: wrong, isWrong: true)
                            pitfallCodeStrip(label: "地道写法", code: right, isWrong: false)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            if let wrong = pitfall.wrongCode {
                                pitfallCodeStrip(label: "常见误写", code: wrong, isWrong: true)
                            }
                            if let right = pitfall.rightCode {
                                pitfallCodeStrip(label: "地道写法", code: right, isWrong: false)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.vermilionTint.opacity(palette.isDark ? 0.60 : 0.56))
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.vermilion.opacity(palette.isHighContrast ? 0.50 : 0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }

    private func pitfallCodeStrip(label: String, code: AttributedString, isWrong: Bool) -> some View {
        let tone = isWrong ? palette.vermilion : palette.jade
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                    .font(.caption)
                    .accessibilityHidden(true)
                Text(label)
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
            }
            .foregroundStyle(tone)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(EditorialFonts.readerCode(scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

private struct MonographReductionBridgeView: View {
    let handoff: PreparedReductionHandoff
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.caption2.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("归约推演 · \(handoff.num)")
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

                if let expr = handoff.highlightedExpression {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(expr)
                            .font(EditorialFonts.readerCode(scale: fontScale))
                            .foregroundStyle(palette.codeInk)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(palette.codeWell)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                }

                HStack {
                    Spacer()
                    Button {
                        store.jumpToReduction(handoff.scenarioId)
                    } label: {
                        HStack(spacing: 6) {
                            Text("在归约步进中推演")
                            Image(systemName: "arrow.right")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: false))
                    .accessibilityLabel("在归约步进实验台推演 \(handoff.rawTitle)")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

// MARK: - 3. Sculptural Chinese Division Headers & Appendix Leaves

private struct MonographDivisionHeaderLeaf: View, Equatable {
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
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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

private struct MonographMinorSubheadingLeaf: View, Equatable {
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

private struct MonographCrossLinksView: View {
    let links: PreparedCrossLinks

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !links.reductions.isEmpty {
                linkRow(label: "归约步进") {
                    ForEach(links.reductions) { item in
                        Button {
                            store.jumpToReduction(item.target)
                        } label: {
                            Label(item.label, systemImage: "arrow.triangle.branch")
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    }
                }
            }

            if !links.typeclasses.isEmpty {
                linkRow(label: "类型类图谱") {
                    ForEach(links.typeclasses) { item in
                        Button {
                            store.jumpToTypeclass(item.target)
                        } label: {
                            Label(item.label, systemImage: "point.3.connected.trianglepath.dotted")
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    }
                }
            }

            if !links.hackageNames.isEmpty {
                linkRow(label: "Hackage 签名") {
                    ForEach(links.hackageNames, id: \.self) { name in
                        Button {
                            store.jumpToHackage(query: name)
                        } label: {
                            Text(name)
                                .font(EditorialFonts.scaledCodeCaption(fontScale))
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func linkRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                content()
            }
        }
    }
}

private struct MonographGhcExtensionLeaf: View, Equatable {
    let ext: PreparedGhcExtension
    let fontScale: ReaderFontScale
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
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .textSelection(.enabled)

            Text(ext.summary)
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(5 * fontScale.scaleMultiplier)
                .fixedSize(horizontal: false, vertical: true)

            MonographCodePlateLeaf(plate: ext.example, fontScale: fontScale, palette: palette)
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

private struct MonographDeepInsightLeaf: View, Equatable {
    let insight: PreparedDeepInsight
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                EditorialBadge(insight.tag, tone: .accent)
                Text(insight.source)
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                Spacer(minLength: 4)
            }

            Text(insight.title)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)

            Text(insight.body)
                .font(EditorialFonts.readerBody(scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(fontScale.lineSpacing)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if let code = insight.code {
                MonographCodePlateLeaf(plate: code, fontScale: fontScale, palette: palette)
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

private struct MonographPitfallSummaryLeaf: View, Equatable {
    let item: PreparedPitfallSummaryItem
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(item.indexLabel)
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.vermilion)
                .frame(minWidth: 22, alignment: .leading)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(item.detail)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(5 * fontScale.scaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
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

// MARK: - 4. Isolated Interactive Takeaways Checklist

private struct MonographTakeawaysView: View {
    let takeaways: PreparedTakeaways
    let fontScale: ReaderFontScale

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var checkedIds: Set<String> = []

    var body: some View {
        let checkedCount = takeaways.items.filter { checkedIds.contains($0.id) }.count

        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HairlineDivider(structural: true)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("悟")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .accessibilityHidden(true)

                    Text("核心收获自检")
                        .font(EditorialFonts.scaledHeading(fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Text("\(checkedCount) / \(takeaways.items.count)")
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(checkedCount == takeaways.items.count ? palette.jade : palette.mutedInk)
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(takeaways.items) { item in
                    let isChecked = checkedIds.contains(item.id)

                    Button {
                        if reduceMotion {
                            toggle(item.id, currentlyChecked: isChecked)
                        } else {
                            withAnimation(EditorialMotion.snappy) {
                                toggle(item.id, currentlyChecked: isChecked)
                            }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.body)
                                .foregroundStyle(isChecked ? palette.jade : palette.mutedInk)
                                .padding(.top, 3)
                                .accessibilityHidden(true)

                            Text(item.text)
                                .font(EditorialFonts.readerBody(scale: fontScale))
                                .foregroundStyle(isChecked ? palette.mutedInk : palette.ink)
                                .strikethrough(isChecked, color: palette.mutedInk)
                                .lineSpacing(fontScale.lineSpacing - 1.5)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(EditorialTactileRowButtonStyle(cornerRadius: 8))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("收获项 \(item.index + 1)：\(item.rawText)，\(isChecked ? "已勾选掌握" : "未勾选")")
                    .accessibilityAddTraits(isChecked ? .isSelected : [])

                    HairlineDivider()
                }
            }
        }
    }

    private func toggle(_ id: String, currentlyChecked: Bool) {
        if currentlyChecked {
            checkedIds.remove(id)
        } else {
            checkedIds.insert(id)
        }
    }
}

// MARK: - 5. Isolated Quizzes Header & Flat Interactive Quiz Block (Zero Copy Buttons)

private struct MonographQuizzesHeaderView: View {
    let header: PreparedQuizHeader

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    var body: some View {
        let total = header.quizAnswerMap.count
        let correctCount = header.quizAnswerMap.reduce(0) { partial, pair in
            partial + (store.quizAnswers[pair.key] == pair.value ? 1 : 0)
        }

        VStack(alignment: .leading, spacing: 10) {
            HairlineDivider(structural: true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("测")
                    .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .accessibilityHidden(true)

                Text("随堂概念检验")
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Text("已答对 \(correctCount) / \(total)")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(correctCount == total ? palette.jade : palette.accent)
            }
        }
    }
}

private struct MonographQuizBlockView: View {
    let quiz: PreparedQuiz
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showHint: Bool = false
    @State private var showCodeCheck: Bool = false

    var body: some View {
        let selectedIndex = store.quizAnswers[quiz.quizId]
        let isAnswered = selectedIndex != nil
        let isCorrect = selectedIndex == quiz.correctIndex

        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(quiz.numberLabel)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isAnswered ? (isCorrect ? palette.jade : palette.vermilion) : palette.accent)
                        .frame(minWidth: 24, alignment: .leading)

                    Text(quiz.question)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)
                        .lineSpacing(6 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 8)

                    if isAnswered {
                        HStack(spacing: 4) {
                            Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.caption2)
                                .accessibilityHidden(true)
                            Text(isCorrect ? "已答对" : "待订正")
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        }
                        .foregroundStyle(isCorrect ? palette.jade : palette.vermilion)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(isCorrect ? palette.jadeTint : palette.vermilionTint)
                        )
                        .transition(.opacity)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(quiz.options) { option in
                        let isChosen = selectedIndex == option.id
                        let isOptionCorrect = option.id == quiz.correctIndex

                        let strokeColor: Color = {
                            if isAnswered {
                                if isOptionCorrect { return palette.jade }
                                if isChosen && !isOptionCorrect { return palette.vermilion }
                            }
                            return palette.hairline
                        }()

                        let fillColor: Color = {
                            if isAnswered {
                                if isOptionCorrect { return palette.jadeTint }
                                if isChosen && !isOptionCorrect { return palette.vermilionTint }
                            }
                            return palette.canvas
                        }()

                        let badgeBg: Color = {
                            if isAnswered && isOptionCorrect { return palette.jade }
                            if isAnswered && isChosen && !isOptionCorrect { return palette.vermilion }
                            return palette.linen
                        }()

                        let badgeFg: Color = {
                            if isAnswered && (isOptionCorrect || isChosen) {
                                return palette.accentForeground
                            }
                            return palette.accent
                        }()

                        Button {
                            let newlyCorrect = (option.id == quiz.correctIndex) && (selectedIndex != quiz.correctIndex)
                            toggleAnimated {
                                store.recordQuizAnswer(option.id, for: quiz.quizId, isCorrect: newlyCorrect ? true : nil)
                            }
                        } label: {
                            HStack(alignment: .center, spacing: 12) {
                                Text(option.letter)
                                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(badgeFg)
                                    .frame(width: 26, height: 26)
                                    .background(badgeBg, in: Circle())
                                    .accessibilityHidden(true)

                                Text(option.text)
                                    .font(EditorialFonts.scaledCaption(fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                                    .fixedSize(horizontal: false, vertical: true)

                                Spacer(minLength: 8)

                                if isAnswered && isOptionCorrect {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.body)
                                        .foregroundStyle(palette.jade)
                                        .accessibilityHidden(true)
                                } else if isAnswered && isChosen && !isOptionCorrect {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.body)
                                        .foregroundStyle(palette.vermilion)
                                        .accessibilityHidden(true)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(fillColor)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        strokeColor,
                                        lineWidth: (isChosen || (isAnswered && isOptionCorrect)) ? 1.5 : 0.75
                                    )
                            )
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion),
                                value: selectedIndex
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(EditorialTactileRowButtonStyle(cornerRadius: 10))
                        .hoverEffect(.highlight)
                        .accessibilityLabel(
                            "选项 \(option.letter)：\(option.rawText)" +
                            (isAnswered && isOptionCorrect ? "，正确答案" : (isAnswered && isChosen ? "，已选错误答案" : ""))
                        )
                        .accessibilityAddTraits(isChosen ? .isSelected : [])
                    }
                }

                EditorialWrapLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    Button {
                        toggleAnimated { showHint.toggle() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "lightbulb")
                                .font(.caption)
                                .accessibilityHidden(true)
                            Text(showHint ? "隐藏提示" : "渐进提示")
                            EditorialDisclosureChevron(isExpanded: showHint, tint: palette.secondaryInk)
                        }
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.secondaryInk))

                    if quiz.highlightedCodeCheck != nil {
                        Button {
                            toggleAnimated { showCodeCheck.toggle() }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "function")
                                    .font(.caption)
                                    .accessibilityHidden(true)
                                Text(showCodeCheck ? "收起推演式" : "心算表达式")
                                EditorialDisclosureChevron(isExpanded: showCodeCheck, tint: palette.accent)
                            }
                        }
                        .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                    }

                    if isAnswered {
                        Button {
                            toggleAnimated {
                                store.quizAnswers.removeValue(forKey: quiz.quizId)
                            }
                        } label: {
                            Label("重做", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(EditorialGhostButtonStyle())
                    }
                }
            }

            // Silky masked fluid disclosures (zero phantom gap when collapsed!)
            EditorialFluidReveal(isExpanded: showHint) {
                HStack(alignment: .top, spacing: 10) {
                    Rectangle()
                        .fill(palette.vermilion)
                        .frame(width: 2)
                        .accessibilityHidden(true)

                    Text(quiz.hint)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(5.5 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .padding(.bottom, 2)
            }

            EditorialFluidReveal(isExpanded: showCodeCheck && quiz.highlightedCodeCheck != nil) {
                if let highlightedCheck = quiz.highlightedCodeCheck {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(highlightedCheck)
                            .font(EditorialFonts.readerCode(scale: fontScale))
                            .foregroundStyle(palette.codeInk)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .padding(.top, 12)
                }
            }

            EditorialFluidReveal(isExpanded: isAnswered) {
                HStack(alignment: .top, spacing: 12) {
                    Rectangle()
                        .fill(isCorrect ? palette.jade : palette.vermilion)
                        .frame(width: 2.5)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Image(systemName: isCorrect ? "checkmark.seal.fill" : "info.circle.fill")
                                .font(.caption)
                                .accessibilityHidden(true)
                            Text(isCorrect ? "回答正确" : "对照解析")
                                .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                        }
                        .foregroundStyle(isCorrect ? palette.jade : palette.vermilion)

                        Text(quiz.explanation)
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.ink.opacity(0.92))
                            .lineSpacing(6 * fontScale.scaleMultiplier)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isCorrect ? palette.jadeTint : palette.vermilionTint)
                )
                .padding(.top, 14)
            }
        }
        .padding(20)
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }

    private func toggleAnimated(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.disclosure) {
                action()
            }
        }
    }
}

// MARK: - 6. Isolated Exercise Block (Silky Fluid Disclosures, Zero Copy Buttons)

private struct MonographExerciseBlockView: View {
    let exercise: PreparedExercise
    let fontScale: ReaderFontScale

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showHint: Bool = false
    @State private var showSolution: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(exercise.numberLabel)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                        .frame(minWidth: 24, alignment: .leading)

                    Text(exercise.prompt)
                        .font(EditorialFonts.readerBody(scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineSpacing(fontScale.lineSpacing - 1.5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button {
                        toggleAnimated { showHint.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "lightbulb")
                                .font(.caption)
                                .accessibilityHidden(true)
                            Text(showHint ? "隐藏思路" : "思路提示")
                            EditorialDisclosureChevron(isExpanded: showHint, tint: palette.secondaryInk)
                        }
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                    Button {
                        toggleAnimated { showSolution.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(.caption)
                                .accessibilityHidden(true)
                            Text(showSolution ? "收起解答" : "参考解答")
                            EditorialDisclosureChevron(isExpanded: showSolution, tint: palette.accent)
                        }
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))

                    Spacer(minLength: 0)
                }
                .padding(.leading, 36)
            }

            EditorialFluidReveal(isExpanded: showHint) {
                HStack(alignment: .top, spacing: 10) {
                    Rectangle()
                        .fill(palette.vermilion)
                        .frame(width: 2)
                        .accessibilityHidden(true)

                    Text(exercise.hint)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(6 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 36)
                .padding(.top, 14)
            }

            EditorialFluidReveal(isExpanded: showSolution) {
                MonographCodePlateLeaf(plate: exercise.solutionPlate, fontScale: fontScale, palette: palette)
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }
        }
        .padding(20)
        .background(palette.folio)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }

    private func toggleAnimated(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.disclosure) {
                action()
            }
        }
    }
}

// MARK: - 7. Isolated Marginalia Notes & Pencil Scratchpad

private struct MonographNotesSectionView: View {
    let chapterId: Int
    let hasSavedScratchpad: Bool
    let fontScale: ReaderFontScale
    let onOpenScratchpad: () -> Void

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    @State private var draftNote: String = ""
    @State private var syncTask: Task<Void, Never>? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HairlineDivider(structural: true)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("注")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .accessibilityHidden(true)

                    Text("批注与草稿纸")
                        .font(EditorialFonts.scaledHeading(fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Button(action: onOpenScratchpad) {
                        Label(
                            hasSavedScratchpad ? "继续手写草稿" : "打开草稿纸",
                            systemImage: "scribble.variable"
                        )
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    .accessibilityLabel("打开第 \(chapterId) 章 Apple Pencil 草稿纸")
                }
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $draftNote)
                    .font(EditorialFonts.readerBody(scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 144)
                    .padding(14)
                    .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")

                if draftNote.isEmpty {
                    Text("在此记录你的类型推导笔记或批注（支持 Apple Pencil Scribble 手写输入）…")
                        .font(EditorialFonts.scaledCaption(fontScale))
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
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )

            HStack(spacing: 8) {
                Image(systemName: hasSavedScratchpad ? "checkmark.circle.fill" : "applepencil")
                    .font(.caption)
                    .foregroundStyle(hasSavedScratchpad ? palette.jade : palette.mutedInk)
                    .accessibilityHidden(true)

                Text(
                    hasSavedScratchpad
                        ? "本章已保存 Apple Pencil 手写草稿"
                        : "草稿纸按章节独立持久保存，支持导出 PNG"
                )
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.mutedInk)

                Spacer(minLength: 4)

                if !draftNote.isEmpty {
                    Text("\(draftNote.count) 字")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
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

// MARK: - 8. Expressive Architectural Spread Footer

private struct MonographChapterFooterView: View {
    let footer: PreparedChapterFooter
    let isWideDetail: Bool
    let onNavigateChapter: (Int) -> Void

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(footer.chapterId)

        VStack(alignment: .leading, spacing: 26) {
            HairlineDivider(structural: true)

            if let preview = footer.preview {
                HStack(alignment: .top, spacing: 14) {
                    Rectangle()
                        .fill(palette.accent.opacity(0.65))
                        .frame(width: 2)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("下一章预告")
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.accent)
                            if let nextNum = preview.nextNumber {
                                Text("第 \(nextNum) 章")
                                    .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.mutedInk)
                            }
                        }

                        if let nextTitle = preview.nextTitle {
                            Text(nextTitle)
                                .font(EditorialFonts.scaledSubhead(fontScale))
                                .foregroundStyle(palette.ink)
                        }

                        Text(preview.previewText)
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineSpacing(6.5 * fontScale.scaleMultiplier)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button {
                    store.toggleChapterCompleted(footer.chapterId, chapterTitle: footer.chapterTitle)
                } label: {
                    Label(
                        isCompleted ? "已完成本章精读" : "标记本章已精读",
                        systemImage: isCompleted ? "checkmark.circle.fill" : "checkmark.circle"
                    )
                }
                .buttonStyle(
                    EditorialOutlineButtonStyle(
                        compact: false,
                        tint: isCompleted ? palette.jade : palette.accent
                    )
                )
                .accessibilityLabel(isCompleted ? "取消本章完成标记" : "标记第 \(footer.chapterId) 章精读完成")
                Spacer()
            }

            // Asymmetric Architectural Prev / Next Spread
            VStack(spacing: 0) {
                HairlineDivider()

                if isWideDetail {
                    HStack(spacing: 0) {
                        spreadCell(target: footer.previous, isNext: false)

                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                            .padding(.vertical, 12)
                            .accessibilityHidden(true)

                        spreadCell(target: footer.next, isNext: true)
                    }
                } else {
                    VStack(spacing: 0) {
                        if footer.previous != nil {
                            spreadCell(target: footer.previous, isNext: false)
                            HairlineDivider()
                        }
                        if footer.next != nil {
                            spreadCell(target: footer.next, isNext: true)
                        }
                    }
                }

                HairlineDivider(structural: true)
            }
        }
    }

    @ViewBuilder
    private func spreadCell(target: PreparedChapterNavTarget?, isNext: Bool) -> some View {
        if let target {
            Button {
                onNavigateChapter(target.id)
            } label: {
                HStack(alignment: .center, spacing: 16) {
                    if !isNext {
                        Text(target.formattedNumber)
                            .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.ink.opacity(palette.isDark ? 0.34 : 0.24))
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: isNext ? .trailing : .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            if !isNext {
                                Image(systemName: "arrow.left")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                            Text(isNext ? "下一章" : "上一章")
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                            if isNext {
                                Image(systemName: "arrow.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                        }

                        Text(target.title)
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(isNext ? .trailing : .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: isNext ? .trailing : .leading)

                    if isNext {
                        Text(target.formattedNumber)
                            .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.accent.opacity(palette.isDark ? 0.62 : 0.48))
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: 84)
                .contentShape(Rectangle())
            }
            .buttonStyle(EditorialTactileRowButtonStyle(cornerRadius: 10))
            .hoverEffect(.highlight)
            .accessibilityLabel("\(isNext ? "下一章" : "上一章")：第 \(target.id) 章 \(target.rawTitle)")
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 1)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Layout-Stable Tactile Editorial Press Feedback

private struct EditorialTactileRowButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var cornerRadius: CGFloat = 10

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? palette.linen.opacity(0.65) : Color.clear)
            )
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion), value: configuration.isPressed)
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
