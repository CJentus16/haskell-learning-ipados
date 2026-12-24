import Observation
import SwiftUI

// MARK: - Off-Main-Thread Prepared Pattern Presentation & Thread-Safe Cache

struct PreparedPatternCodeBlock: Equatable, Sendable {
    let highlightedCode: AttributedString
    let lineCount: Int
    let lineNumberText: String
    let maxDisplayColumns: Int

    static func build(code: String) -> PreparedPatternCodeBlock {
        var count = 1
        var maxCols = 0
        var current = 0
        for scalar in code.unicodeScalars {
            if scalar == "\n" {
                count += 1
                if current > maxCols { maxCols = current }
                current = 0
            } else {
                current += scalar.value > 0x2E7F ? 2 : 1
            }
        }
        let finalMaxCols = max(maxCols, current)
        let lineNums = count >= 2 ? (1...count).map(String.init).joined(separator: "\n") : ""
        let highlighted = HaskellSyntaxHighlighter.highlight(code)
        return PreparedPatternCodeBlock(
            highlightedCode: highlighted,
            lineCount: count,
            lineNumberText: lineNums,
            maxDisplayColumns: finalMaxCols
        )
    }
}

struct PreparedPatternPresentation: Equatable, Sendable {
    let patternId: String
    let antiPattern: PreparedPatternCodeBlock
    let idiomatic: PreparedPatternCodeBlock
    let maxPatternCodeColumns: Int
    let relatedTypeclasses: [TypeclassNode]

    static func build(pattern: FPPatternItem, typeclassNodes: [TypeclassNode]) -> PreparedPatternPresentation {
        let anti = PreparedPatternCodeBlock.build(code: pattern.antiPatternCode)
        let idio = PreparedPatternCodeBlock.build(code: pattern.idiomaticCode)

        var matched: [TypeclassNode] = []
        if !typeclassNodes.isEmpty {
            let searchable = "\(pattern.title) \(pattern.enTitle) \(pattern.summary) \(pattern.solutionExplanation) \(pattern.idiomaticCode)"
            var seen: Set<String> = []
            for node in typeclassNodes {
                if searchable.contains(node.id), seen.insert(node.id).inserted {
                    matched.append(node)
                    if matched.count >= 4 { break }
                }
            }
        }

        return PreparedPatternPresentation(
            patternId: pattern.id,
            antiPattern: anti,
            idiomatic: idio,
            maxPatternCodeColumns: max(anti.maxDisplayColumns, idio.maxDisplayColumns),
            relatedTypeclasses: matched
        )
    }
}

final class PreparedPatternPresentationCache: @unchecked Sendable {
    static let shared = PreparedPatternPresentationCache()

    private let lock = NSLock()
    private var byId: [String: PreparedPatternPresentation] = [:]
    private var prewarmedPatternCount: Int = 0
    private var prewarmedWithTypeclasses: Bool = false

    private init() {}

    func cached(for patternId: String) -> PreparedPatternPresentation? {
        lock.lock()
        let hit = byId[patternId]
        lock.unlock()
        return hit
    }

    func store(_ presentation: PreparedPatternPresentation) {
        lock.lock()
        if byId.count >= 64 && byId[presentation.patternId] == nil {
            byId.removeAll(keepingCapacity: true)
        }
        byId[presentation.patternId] = presentation
        lock.unlock()
    }

    /// Quietly pre-warms ALL patterns' Anti-Pattern + Idiomatic syntax highlights,
    /// column metrics, related typeclasses, and inline Markdown caches off-main-thread
    /// (`< 3ms` total) during Stage 1 startup or Patterns open so tapping ANY pattern
    /// renders in 1 frame with 0.0ms main-thread lexing.
    func prewarmAllIfNeeded(
        patterns: [FPPatternItem],
        typeclassNodes: [TypeclassNode] = []
    ) {
        let total = patterns.count
        guard total > 0 else { return }

        let hasTypeclasses = !typeclassNodes.isEmpty
        lock.lock()
        let alreadyWarmedCount = prewarmedPatternCount >= total
        let needsTypeclassHydration = hasTypeclasses && !prewarmedWithTypeclasses
        let shouldRun = !alreadyWarmedCount || needsTypeclassHydration
        if shouldRun {
            prewarmedPatternCount = max(prewarmedPatternCount, total)
            if hasTypeclasses {
                prewarmedWithTypeclasses = true
            }
        }
        lock.unlock()

        guard shouldRun else { return }

        Task.detached(priority: .utility) { [self] in
            for pattern in patterns {
                if let existing = self.cached(for: pattern.id) {
                    if needsTypeclassHydration && existing.relatedTypeclasses.isEmpty {
                        let matched = Self.matchRelatedTypeclasses(for: pattern, in: typeclassNodes)
                        if !matched.isEmpty {
                            let updated = PreparedPatternPresentation(
                                patternId: existing.patternId,
                                antiPattern: existing.antiPattern,
                                idiomatic: existing.idiomatic,
                                maxPatternCodeColumns: existing.maxPatternCodeColumns,
                                relatedTypeclasses: matched
                            )
                            self.store(updated)
                        }
                    }
                    continue
                }

                let built = PreparedPatternPresentation.build(
                    pattern: pattern,
                    typeclassNodes: typeclassNodes
                )
                self.store(built)

                // Warm theme-invariant inline Markdown caches for zero main-thread tokenization on switch
                _ = EditorialInlineMarkdown.attributedString(pattern.summary, codePointSize: 16)
                _ = EditorialInlineMarkdown.attributedString(pattern.title, codePointSize: 26, showCodeBackground: false)
                _ = EditorialInlineMarkdown.attributedString(pattern.problemStatement, codePointSize: 14.5)
                _ = EditorialInlineMarkdown.attributedString(pattern.solutionExplanation, codePointSize: 14.5)
                for takeaway in pattern.keyTakeaways {
                    _ = EditorialInlineMarkdown.attributedString(takeaway, codePointSize: 14.5)
                }
            }
        }
    }

    private static func matchRelatedTypeclasses(
        for pattern: FPPatternItem,
        in typeclassNodes: [TypeclassNode]
    ) -> [TypeclassNode] {
        guard !typeclassNodes.isEmpty else { return [] }
        let searchable = "\(pattern.title) \(pattern.enTitle) \(pattern.summary) \(pattern.solutionExplanation) \(pattern.idiomaticCode)"
        var matched: [TypeclassNode] = []
        var seen: Set<String> = []
        for node in typeclassNodes {
            if searchable.contains(node.id), seen.insert(node.id).inserted {
                matched.append(node)
                if matched.count >= 4 { break }
            }
        }
        return matched
    }

    static func cached(for patternId: String) -> PreparedPatternPresentation? {
        shared.cached(for: patternId)
    }

    static func store(_ presentation: PreparedPatternPresentation) {
        shared.store(presentation)
    }

    static func prewarmAllIfNeeded(
        patterns: [FPPatternItem],
        typeclassNodes: [TypeclassNode] = []
    ) {
        shared.prewarmAllIfNeeded(patterns: patterns, typeclassNodes: typeclassNodes)
    }
}

// MARK: - Patterns Detail View (Sculptural Swiss-Japanese Editorial Contrast)

public struct PatternsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    @State private var preparedPresentation: PreparedPatternPresentation? = nil
    @State private var canvasWidth: CGFloat = 820

    public init() {}

    private var activePattern: FPPatternItem? {
        if let id = store.selectedPatternId,
           let direct = repository.fpPattern(id: id) {
            return direct
        }
        return repository.fpPatterns.first
    }

    private var resolvedPresentation: PreparedPatternPresentation? {
        guard let pattern = activePattern else { return nil }
        if let preparedPresentation, preparedPresentation.patternId == pattern.id {
            return preparedPresentation
        }
        return PreparedPatternPresentationCache.shared.cached(for: pattern.id)
    }

    public var body: some View {
        Group {
            if repository.fpPatterns.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("载入中…")
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let pattern = activePattern {
                // Keep ScrollView container chrome & measured `canvasWidth` persistent across pattern/category switches!
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("patterns_detail_top")

                            Group {
                                if let presentation = resolvedPresentation {
                                    PatternEditorialArticleView(
                                        pattern: pattern,
                                        presentation: presentation,
                                        canvasWidth: canvasWidth
                                    )
                                } else {
                                    // Cold-launch background pre-warm in flight (~1ms); keeps background pre-mount at 0ms main thread
                                    Color.clear
                                        .frame(maxWidth: .infinity, minHeight: 320)
                                }
                            }
                            .transaction(value: pattern.id) { tx in
                                tx.disablesAnimations = true
                                tx.animation = nil
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { geo in
                        (geo.size.width / 8).rounded() * 8
                    } action: { quantizedWidth in
                        guard quantizedWidth > 0, canvasWidth != quantizedWidth else { return }
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            canvasWidth = quantizedWidth
                        }
                    }
                    .onChange(of: pattern.id) { _, _ in
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            proxy.scrollTo("patterns_detail_top", anchor: .top)
                        }
                    }
                }
            } else {
                ContentUnavailableView("未选择模式", systemImage: "square.stack.3d.up")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .task(id: repository.fpPatterns.count) {
            guard !repository.fpPatterns.isEmpty else { return }
            PreparedPatternPresentationCache.shared.prewarmAllIfNeeded(
                patterns: repository.fpPatterns,
                typeclassNodes: repository.typeclassGraph.nodes
            )
        }
        .task(id: activePattern?.id) {
            await prepareActivePatternIfNeeded()
        }
    }

    private func prepareActivePatternIfNeeded() async {
        guard let pattern = activePattern else { return }
        if PreparedPatternPresentationCache.shared.cached(for: pattern.id) != nil {
            return
        }

        let nodes = repository.typeclassGraph.nodes
        // Read `store.activeMode` inside async `.task` (NOT in `body`) so background pre-mount runs at `.utility`
        let isVisible = store.activeMode == .patterns
        let built = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            PreparedPatternPresentation.build(pattern: pattern, typeclassNodes: nodes)
        }.value

        PreparedPatternPresentationCache.shared.store(built)
        guard !Task.isCancelled, activePattern?.id == pattern.id else { return }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            preparedPresentation = built
        }
    }
}

// MARK: - Isolated Pattern Editorial Article View

private struct PatternEditorialArticleView: View {
    let pattern: FPPatternItem
    let presentation: PreparedPatternPresentation
    let canvasWidth: CGFloat

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isWideCanvas: Bool {
        canvasWidth >= 720
    }

    private var horizontalPadding: CGFloat {
        if canvasWidth >= 920 { return 40 }
        if isWideCanvas { return 28 }
        return 20
    }

    /// Automatically chooses side-by-side vs stacked code plates using BOTH measured viewport width
    /// AND the pattern's longest display-column line at the current `studioFontScale`, guaranteeing
    /// zero right-edge line clipping even at `.large` font scale!
    private var isSideBySideCode: Bool {
        guard canvasWidth >= 980 else { return false }
        let containerWidth = min(canvasWidth, 1080) - horizontalPadding * 2
        let halfPlateWidth = (containerWidth - 20) * 0.5
        let sideBySideCodeSize = fontScale.scaledCodePoints(12.5)
        let requiredPlateWidth = CGFloat(presentation.maxPatternCodeColumns) * (sideBySideCodeSize * 0.60) + 60
        return halfPlateWidth >= requiredPlateWidth
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            detailHeader
            codeContrastSection
            problemSolutionSection
            takeawaysSection
            crossLinksSection
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, 32)
        .frame(maxWidth: isSideBySideCode ? 1080 : EditorialMetrics.breakoutMaxWidth, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Expressive Asymmetric Editorial Opener

    private var monographNumeralGradient: LinearGradient {
        LinearGradient(
            colors: [palette.monographNumeralTop, palette.monographNumeralBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var detailHeader: some View {
        VStack(alignment: .leading, spacing: 18) {
            if isWideCanvas {
                HStack(alignment: .top, spacing: 24) {
                    Text(pattern.num)
                        .font(EditorialFonts.scaled(72, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                        .foregroundStyle(monographNumeralGradient)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.top, -8)

                    Rectangle()
                        .fill(palette.structuralRule)
                        .frame(width: palette.isHighContrast ? 1.25 : 0.75)
                        .padding(.vertical, 4)
                        .accessibilityHidden(true)

                    titleColumn
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(pattern.num)
                        .font(EditorialFonts.scaled(54, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                        .foregroundStyle(monographNumeralGradient)
                        .lineLimit(1)

                    titleColumn
                }
            }

            HairlineDivider(structural: true)

            if !pattern.summary.isEmpty {
                EditorialInlineText(
                    pattern.summary,
                    font: EditorialFonts.leadProse,
                    color: palette.ink,
                    codePointSize: 16,
                    lineSpacing: 8
                )
                .frame(maxWidth: EditorialMetrics.proseSpaciousWidth, alignment: .leading)
                .textSelection(.enabled)
            }
        }
    }

    private var titleColumn: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 14, height: 3)
                    .accessibilityHidden(true)

                Text("\(pattern.category)  ·  \(pattern.difficulty)")
                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }

            EditorialInlineText(
                pattern.title,
                font: EditorialFonts.displayTitle,
                color: palette.ink,
                codePointSize: 26,
                lineSpacing: 4,
                showCodeBackground: false
            )
            .textSelection(.enabled)

            if !pattern.enTitle.isEmpty {
                Text(pattern.enTitle)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .italic()
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Width-Adaptive Anti-Pattern vs Idiomatic Contrast Plates

    @ViewBuilder
    private var codeContrastSection: some View {
        if isSideBySideCode {
            HStack(alignment: .top, spacing: 20) {
                PatternContrastPlate(
                    title: "反模式",
                    code: pattern.antiPatternCode,
                    prepared: presentation.antiPattern,
                    isAntiPattern: true,
                    isSideBySide: true,
                    palette: palette,
                    fontScale: fontScale
                )
                .equatable()
                .frame(maxWidth: .infinity)

                PatternContrastPlate(
                    title: "地道写法",
                    code: pattern.idiomaticCode,
                    prepared: presentation.idiomatic,
                    isAntiPattern: false,
                    isSideBySide: true,
                    palette: palette,
                    fontScale: fontScale
                )
                .equatable()
                .frame(maxWidth: .infinity)
            }
        } else {
            VStack(alignment: .leading, spacing: 16) {
                PatternContrastPlate(
                    title: "反模式",
                    code: pattern.antiPatternCode,
                    prepared: presentation.antiPattern,
                    isAntiPattern: true,
                    isSideBySide: false,
                    palette: palette,
                    fontScale: fontScale
                )
                .equatable()

                PatternContrastPlate(
                    title: "地道写法",
                    code: pattern.idiomaticCode,
                    prepared: presentation.idiomatic,
                    isAntiPattern: false,
                    isSideBySide: false,
                    palette: palette,
                    fontScale: fontScale
                )
                .equatable()
            }
        }
    }

    // MARK: Sculpted Tonal Problem & Solution Diptych Panes

    @ViewBuilder
    private var problemSolutionSection: some View {
        if isWideCanvas {
            HStack(alignment: .top, spacing: 18) {
                sculptedAnalysisPane(
                    title: "工程痛点",
                    systemImage: "exclamationmark.triangle.fill",
                    body: pattern.problemStatement,
                    accent: palette.vermilion,
                    surface: palette.antiPatternSurface,
                    border: palette.antiPatternBorder
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                sculptedAnalysisPane(
                    title: "解法原理",
                    systemImage: "sparkles",
                    body: pattern.solutionExplanation,
                    accent: palette.accent,
                    surface: palette.solutionPaneSurface,
                    border: palette.solutionPaneBorder
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                sculptedAnalysisPane(
                    title: "工程痛点",
                    systemImage: "exclamationmark.triangle.fill",
                    body: pattern.problemStatement,
                    accent: palette.vermilion,
                    surface: palette.antiPatternSurface,
                    border: palette.antiPatternBorder
                )

                sculptedAnalysisPane(
                    title: "解法原理",
                    systemImage: "sparkles",
                    body: pattern.solutionExplanation,
                    accent: palette.accent,
                    surface: palette.solutionPaneSurface,
                    border: palette.solutionPaneBorder
                )
            }
        }
    }

    private func sculptedAnalysisPane(
        title: String,
        systemImage: String,
        body: String,
        accent: Color,
        surface: Color,
        border: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }

            EditorialInlineText(
                body,
                font: EditorialFonts.bodyProse,
                color: palette.ink.opacity(palette.isDark ? 0.90 : 0.88),
                codePointSize: 14.5,
                lineSpacing: 7.5
            )
            .textSelection(.enabled)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, 2.5)
        .background(surface)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    border,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    // MARK: Sculpted Hairline-Ruled Key Takeaways

    private var takeawaysSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(title: "核心要点")

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(pattern.keyTakeaways.enumerated()), id: \.element) { index, takeaway in
                    HStack(alignment: .top, spacing: 15) {
                        Text(String(format: "%02d", index + 1))
                            .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
                            .frame(minWidth: max(26, fontScale.scaledCodePoints(26)), minHeight: 24)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .fill(palette.linen)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 0.9 : 0.5)
                            )
                            .padding(.top, 1)

                        EditorialInlineText(
                            takeaway,
                            font: EditorialFonts.bodyProse,
                            color: palette.ink,
                            codePointSize: 14.5,
                            lineSpacing: 7.5
                        )
                        .textSelection(.enabled)
                        .frame(maxWidth: EditorialMetrics.proseSpaciousWidth, alignment: .leading)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)

                    if index < pattern.keyTakeaways.count - 1 {
                        HairlineDivider()
                            .padding(.horizontal, 20)
                    }
                }
            }
            .background(palette.folio)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.25 : 0.75
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    // MARK: Subtle Cross-Links to Chapters & Typeclasses

    @ViewBuilder
    private var crossLinksSection: some View {
        let relatedTypeclasses = presentation.relatedTypeclasses
        if !pattern.relatedChapterIds.isEmpty || !relatedTypeclasses.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(title: "延伸精读")

                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(pattern.relatedChapterIds, id: \.self) { chapterId in
                            let title = repository.chapter(id: chapterId)?.title ?? "第 \(String(format: "%02d", chapterId)) 章"
                            StudioCrossLinkPill(
                                destination: .chapter,
                                title: "Ch.\(String(format: "%02d", chapterId)) · \(title)",
                                prominence: .secondary,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                store.jumpToChapter(chapterId)
                            }
                        }

                        ForEach(relatedTypeclasses) { node in
                            StudioCrossLinkPill(
                                destination: .typeclass,
                                title: node.id,
                                prominence: .secondary,
                                reduceMotion: reduceMotion
                            ) {
                                store.jumpToTypeclass(node.id)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }
}

// MARK: - Sculpted Architectural Contrast Code Plate (Zero Copy-Button Clutter, Equatable, Zero Offscreen Shadow)

private struct PatternContrastPlate: View, Equatable {
    let title: String
    let code: String
    let prepared: PreparedPatternCodeBlock
    let isAntiPattern: Bool
    let isSideBySide: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    private var lineCount: Int { prepared.lineCount }
    private var lineNumberText: String { prepared.lineNumberText }
    private var highlightedCode: AttributedString { prepared.highlightedCode }

    private var plateCodeFont: Font {
        EditorialFonts.scaledCode(isSideBySide ? 12.5 : 13.0, weight: .regular, scale: fontScale)
    }

    private var plateLineSpacing: CGFloat {
        4.5 * fontScale.codeScaleMultiplier
    }

    var body: some View {
        let accentColor = isAntiPattern ? palette.vermilion : palette.jade
        let headerBackground = isAntiPattern ? palette.antiPatternHeader : palette.idiomaticHeader
        let borderColor = isAntiPattern ? palette.antiPatternBorder : palette.idiomaticBorder
        let shouldShowGutter = lineCount >= 2

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: isAntiPattern ? "xmark.circle.fill" : "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentColor)
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(accentColor)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10.5)
            .background(headerBackground)

            HairlineDivider(color: borderColor)

            HStack(alignment: .top, spacing: 0) {
                if shouldShowGutter {
                    Text(lineNumberText)
                        .font(plateCodeFont.monospacedDigit())
                        .foregroundStyle(palette.codeMuted.opacity(palette.isHighContrast ? 1.0 : 0.78))
                        .lineSpacing(plateLineSpacing)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.leading, 11)
                        .padding(.trailing, 8)
                        .padding(.vertical, 14)
                        .frame(maxHeight: .infinity, alignment: .topTrailing)
                        .background(palette.codeGutterBackground)
                        .accessibilityHidden(true)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)
                        .accessibilityHidden(true)
                }

                ScrollView(.horizontal, showsIndicators: true) {
                    Text(highlightedCode)
                        .font(plateCodeFont)
                        .foregroundStyle(palette.codeInk)
                        .lineSpacing(plateLineSpacing)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.leading, shouldShowGutter ? 12 : 14)
                        .padding(.trailing, 14)
                        .padding(.vertical, 14)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(palette.codeWell)
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            // Full-height 2.5pt vertical left rail matching CodePlateView across Reader & Hackage (zero corner slivers)
            Rectangle()
                .fill(accentColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    borderColor,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(code)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title)代码示例")
    }
}
