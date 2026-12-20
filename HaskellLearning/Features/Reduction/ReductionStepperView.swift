import SwiftUI
import UIKit

// MARK: - Equational Reduction Stepper View

/// Interactive, high-craft step-by-step equational reduction studio for Haskell
/// Call-by-Need evaluation, fold comparison, Monad desugaring, and lazy stream sharing.
///
/// Architecture & 120fps Performance:
/// - Precomputes O(n) Light/Dark syntax highlights, redex-to-contractum diffs, semantic heap
///   badges, and copyable Markdown proofs ONCE per scenario load (never inside `body`).
/// - Isolates Hero Equational Stage, GPU-scaled Scrubber, single-row Transport Bar,
///   Structured Step Insight, and Lazy Proof Ledger into `.equatable()` subviews.
/// - Zero `GeometryReader` inside scroll containers, zero `.shadow`/`.blur` in scrolling rows,
///   and strict playback `Task` cancellation on `.onDisappear` / `!isWorkspaceActive`.
public struct ReductionStepperView: View {
    public let scenario: ReductionScenario
    public var compact: Bool

    // Optional studio-mode bindings & metadata (unused when embedded in ChapterReaderView)
    private let categoryTitle: String?
    private let resetNonce: Int
    private let relatedChapterTitle: String?
    private let relatedTypeclassId: String?
    private let relatedTypeclassKind: String?
    private let onActiveVariantChange: ((Int) -> Void)?
    private let onCanResetChange: ((Bool) -> Void)?
    private let onJumpToChapter: ((Int) -> Void)?
    private let onJumpToTypeclass: ((String) -> Void)?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.isWorkspaceActive) private var isWorkspaceActive

    @State private var prepared: PreparedReductionScenario
    @State private var selectedVariantIndex: Int = 0
    @State private var currentStepIndex: Int = 0
    @State private var stepDirection: Int = 1
    @State private var isAutoPlaying: Bool = false
    @State private var playbackSpeed: PlaybackSpeed = .normal
    @State private var autoPlayTask: Task<Void, Never>? = nil
    @State private var isWideCanvas: Bool = true
    @State private var isWideTransport: Bool = true

    /// Primary public initializer (fully source-compatible with embedded `ChapterReaderView`).
    public init(scenario: ReductionScenario, compact: Bool = false) {
        self.scenario = scenario
        self.compact = compact
        self.categoryTitle = nil
        self.resetNonce = 0
        self.relatedChapterTitle = nil
        self.relatedTypeclassId = nil
        self.relatedTypeclassKind = nil
        self.onActiveVariantChange = nil
        self.onCanResetChange = nil
        self.onJumpToChapter = nil
        self.onJumpToTypeclass = nil
        self._prepared = State(initialValue: PreparedReductionScenario(scenario: scenario))
    }

    /// Studio workspace initializer used by `ReductionDetailView` for full-width 3-tier hierarchy.
    internal init(
        scenario: ReductionScenario,
        categoryTitle: String?,
        resetNonce: Int,
        relatedChapterTitle: String?,
        relatedTypeclassId: String?,
        relatedTypeclassKind: String?,
        onActiveVariantChange: ((Int) -> Void)?,
        onCanResetChange: ((Bool) -> Void)?,
        onJumpToChapter: ((Int) -> Void)?,
        onJumpToTypeclass: ((String) -> Void)?
    ) {
        self.scenario = scenario
        self.compact = false
        self.categoryTitle = categoryTitle
        self.resetNonce = resetNonce
        self.relatedChapterTitle = relatedChapterTitle
        self.relatedTypeclassId = relatedTypeclassId
        self.relatedTypeclassKind = relatedTypeclassKind
        self.onActiveVariantChange = onActiveVariantChange
        self.onCanResetChange = onCanResetChange
        self.onJumpToChapter = onJumpToChapter
        self.onJumpToTypeclass = onJumpToTypeclass
        self._prepared = State(initialValue: PreparedReductionScenario(scenario: scenario))
    }

    // MARK: - Static Markdown Proof Formatter (For Toolbar Copy)

    internal static func formatFullProofMarkdown(scenario: ReductionScenario, variantIndex: Int) -> String {
        guard !scenario.variants.isEmpty else { return "" }
        let safeIdx = min(max(variantIndex, 0), scenario.variants.count - 1)
        return PreparedReductionVariant.formatTraceMarkdown(
            scenarioTitle: scenario.title,
            variant: scenario.variants[safeIdx]
        )
    }

    // MARK: - Derived Safe State

    private var safeVariantIndex: Int {
        guard !prepared.variants.isEmpty else { return 0 }
        return min(max(selectedVariantIndex, 0), prepared.variants.count - 1)
    }

    private var activeVariant: PreparedReductionVariant? {
        guard !prepared.variants.isEmpty else { return nil }
        return prepared.variants[safeVariantIndex]
    }

    private var steps: [PreparedReductionStep] {
        activeVariant?.steps ?? []
    }

    private var safeStepIndex: Int {
        guard !steps.isEmpty else { return 0 }
        return min(max(currentStepIndex, 0), steps.count - 1)
    }

    private var activeStep: PreparedReductionStep? {
        guard !steps.isEmpty else { return nil }
        return steps[safeStepIndex]
    }

    private var previousStep: PreparedReductionStep? {
        guard safeStepIndex > 0, safeStepIndex - 1 < steps.count else { return nil }
        return steps[safeStepIndex - 1]
    }

    private var stepAnimation: Animation? {
        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)
    }

    private var variantSelectionBinding: Binding<Int> {
        Binding(
            get: { safeVariantIndex },
            set: { selectVariant($0) }
        )
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 14 : 22) {
            if let variant = activeVariant, let step = activeStep {
                // Studio Header (clean title + subtitle + native segmented variant picker)
                if !compact {
                    studioHeader(variant: variant)
                } else if prepared.variants.count > 1 {
                    Picker("求值变体", selection: variantSelectionBinding) {
                        ForEach(Array(prepared.variants.enumerated()), id: \.element.id) { idx, item in
                            Text(item.shortLabel).tag(idx)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("切换归约对比变体")
                }

                // Tier 1 — Hero Equational Stage (Unmistakable Focal Point)
                ReductionHeroStage(
                    variantId: variant.id,
                    originalExpression: variant.expression,
                    fullTraceMarkdown: variant.fullTraceMarkdown,
                    step: step,
                    previousStep: previousStep,
                    stepDirection: stepDirection,
                    compact: compact,
                    palette: palette,
                    reduceMotion: reduceMotion
                )
                .equatable()

                // Tier 2 — Clean Single-Row Scrubber & Native Transport Bar (NEVER wraps!)
                VStack(alignment: .leading, spacing: compact ? 10 : 12) {
                    ReductionProgressScrubber(
                        variantId: variant.id,
                        steps: steps,
                        currentIndex: safeStepIndex,
                        palette: palette,
                        reduceMotion: reduceMotion,
                        onJump: { idx in
                            jumpToStep(idx, fromScrub: false)
                        },
                        onScrub: { idx in
                            jumpToStep(idx, fromScrub: true)
                        }
                    )
                    .equatable()

                    ReductionTransportBar(
                        isAtFirstStep: safeStepIndex == 0,
                        isAtLastStep: steps.isEmpty || safeStepIndex >= steps.count - 1,
                        isAutoPlaying: isAutoPlaying,
                        playbackSpeed: playbackSpeed,
                        compact: compact,
                        showButtonTitles: !compact && isWideTransport,
                        palette: palette,
                        reduceMotion: reduceMotion,
                        onReset: resetSteps,
                        onPrevious: stepBackward,
                        onTogglePlay: toggleAutoPlay,
                        onNext: stepForward,
                        onSelectSpeed: selectPlaybackSpeed
                    )
                    .equatable()
                }

                // Tier 3 — Calm Structured Insight & Proof Ledger
                if compact {
                    ReductionStepInsightPanel(
                        step: step,
                        variantSummary: variant.summary,
                        compact: true,
                        palette: palette,
                        legibilityWeight: legibilityWeight
                    )
                    .equatable()
                } else {
                    studioTierThree(variant: variant, step: step)
                }
            } else {
                emptyScenarioPlaceholder
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            let nextWide = width >= 680
            if isWideCanvas != nextWide {
                isWideCanvas = nextWide
            }
            let nextWideTransport = width >= 460
            if isWideTransport != nextWideTransport {
                isWideTransport = nextWideTransport
            }
        }
        .onChange(of: scenario) { _, newScenario in
            stopAutoPlay()
            prepared = PreparedReductionScenario(scenario: newScenario)
            selectedVariantIndex = 0
            currentStepIndex = 0
            stepDirection = 1
            onActiveVariantChange?(0)
            onCanResetChange?(false)
        }
        .onChange(of: resetNonce) { _, _ in
            resetSteps()
        }
        .onChange(of: currentStepIndex) { _, newValue in
            onCanResetChange?(newValue > 0 || isAutoPlaying)
        }
        .onChange(of: isAutoPlaying) { _, playing in
            onCanResetChange?(safeStepIndex > 0 || playing)
        }
        .onChange(of: isWorkspaceActive) { _, active in
            if !active {
                stopAutoPlay()
            }
        }
        .onDisappear {
            stopAutoPlay()
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Studio Header

    private func studioHeader(variant: PreparedReductionVariant) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(prepared.num)
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accent)

                    if let categoryTitle, !categoryTitle.isEmpty {
                        Text("·")
                            .foregroundStyle(palette.mutedInk)
                        Text(categoryTitle)
                            .font(EditorialFonts.footnote)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accent)
                    }

                    if !prepared.enTitle.isEmpty {
                        Text("·")
                            .foregroundStyle(palette.mutedInk)
                        Text(prepared.enTitle)
                            .font(EditorialFonts.codeCaption)
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }
                }

                EditorialInlineText(
                    prepared.title,
                    font: EditorialFonts.chapterTitle,
                    color: palette.ink,
                    codePointSize: 22,
                    lineSpacing: 2,
                    showCodeBackground: false
                )

                if !prepared.tagline.isEmpty {
                    EditorialInlineText(
                        prepared.tagline,
                        font: EditorialFonts.bodyProse,
                        color: palette.secondaryInk,
                        codePointSize: 14.5,
                        lineSpacing: 5
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Native segmented Picker for multi-variant comparison (clean, zero tag soup)
            if prepared.variants.count > 1 {
                Picker("求值变体", selection: variantSelectionBinding) {
                    ForEach(Array(prepared.variants.enumerated()), id: \.element.id) { idx, item in
                        Text(item.shortLabel).tag(idx)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 640, alignment: .leading)
                .accessibilityLabel("切换归约对比变体")
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "function")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                    Text(variant.label)
                        .font(EditorialFonts.codeInline)
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }
            }
        }
    }

    // MARK: - Studio Tier 3 (Balanced 2-Column Insight & Proof Ledger)

    @ViewBuilder
    private func studioTierThree(variant: PreparedReductionVariant, step: PreparedReductionStep) -> some View {
        let insightColumn = ReductionStepInsightPanel(
            step: step,
            variantSummary: variant.summary,
            compact: false,
            palette: palette,
            legibilityWeight: legibilityWeight
        )
        .equatable()

        let ledgerColumn = VStack(alignment: .leading, spacing: 14) {
            ReductionProofLedger(
                steps: steps,
                currentIndex: safeStepIndex,
                palette: palette,
                legibilityWeight: legibilityWeight,
                onSelectStep: { idx in
                    jumpToStep(idx, fromScrub: false)
                }
            )
            .equatable()

            if onJumpToChapter != nil || onJumpToTypeclass != nil {
                quietCrossLinksFooter
            }
        }

        if isWideCanvas {
            HStack(alignment: .top, spacing: 20) {
                insightColumn
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                ledgerColumn
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            VStack(alignment: .leading, spacing: 18) {
                insightColumn
                ledgerColumn
            }
        }
    }

    private var quietCrossLinksFooter: some View {
        HStack(spacing: 10) {
            if let onJumpToChapter {
                Button {
                    onJumpToChapter(scenario.relatedChapterId)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "book.closed")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                        Text(relatedChapterTitle ?? scenario.relatedChapterLabel)
                            .font(EditorialFonts.footnote)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.folio, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("延伸精读：\(relatedChapterTitle ?? scenario.relatedChapterLabel)")
            }

            if let typeclassId = relatedTypeclassId, let onJumpToTypeclass {
                Button {
                    onJumpToTypeclass(typeclassId)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                        Text(typeclassId)
                            .font(EditorialFonts.codeCaption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                        if let kind = relatedTypeclassKind, !kind.isEmpty {
                            Text(kind)
                                .font(EditorialFonts.monoBadge)
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(1)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.folio, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("在类型类图谱中查看 \(typeclassId)")
            }

            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    private var emptyScenarioPlaceholder: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.branch")
                .foregroundStyle(palette.mutedInk)
            Text("当前归约场景暂无可用步骤。")
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.vertical, 12)
    }

    // MARK: - Actions & Auto-Play

    private func selectVariant(_ index: Int) {
        let clamped = min(max(index, 0), max(prepared.variants.count - 1, 0))
        guard clamped != safeVariantIndex else { return }
        stopAutoPlay()
        stepDirection = 1
        if reduceMotion {
            selectedVariantIndex = clamped
            currentStepIndex = 0
        } else {
            withAnimation(stepAnimation) {
                selectedVariantIndex = clamped
                currentStepIndex = 0
            }
        }
        onActiveVariantChange?(clamped)
    }

    private func jumpToStep(_ index: Int, fromScrub: Bool) {
        let clamped = min(max(index, 0), max(steps.count - 1, 0))
        guard clamped != safeStepIndex else { return }
        if isAutoPlaying || !fromScrub {
            stopAutoPlay()
        }
        stepDirection = clamped >= safeStepIndex ? 1 : -1
        if reduceMotion || fromScrub {
            currentStepIndex = clamped
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = clamped
            }
        }
    }

    private func resetSteps() {
        stopAutoPlay()
        guard safeStepIndex != 0 else { return }
        stepDirection = -1
        if reduceMotion {
            currentStepIndex = 0
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = 0
            }
        }
    }

    private func stepBackward() {
        stopAutoPlay()
        guard safeStepIndex > 0 else { return }
        stepDirection = -1
        if reduceMotion {
            currentStepIndex = safeStepIndex - 1
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = safeStepIndex - 1
            }
        }
    }

    private func stepForward() {
        stopAutoPlay()
        guard safeStepIndex < steps.count - 1 else { return }
        stepDirection = 1
        if reduceMotion {
            currentStepIndex = safeStepIndex + 1
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = safeStepIndex + 1
            }
        }
    }

    private func selectPlaybackSpeed(_ speed: PlaybackSpeed) {
        guard playbackSpeed != speed else { return }
        playbackSpeed = speed
        if isAutoPlaying {
            startAutoPlayLoop()
        }
    }

    private func toggleAutoPlay() {
        if isAutoPlaying {
            stopAutoPlay()
            return
        }

        if safeStepIndex >= steps.count - 1 {
            stepDirection = -1
            currentStepIndex = 0
        }

        isAutoPlaying = true
        startAutoPlayLoop()
    }

    private func startAutoPlayLoop() {
        autoPlayTask?.cancel()
        let intervalNanos = playbackSpeed.intervalNanoseconds(reduceMotion: reduceMotion)
        let totalStepCount = steps.count
        let shouldAnimate = !reduceMotion

        autoPlayTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: intervalNanos)
                guard !Task.isCancelled else { break }

                let shouldContinue = await MainActor.run { () -> Bool in
                    guard isAutoPlaying else { return false }
                    if currentStepIndex < totalStepCount - 1 {
                        stepDirection = 1
                        if shouldAnimate {
                            withAnimation(EditorialMotion.snappy) {
                                currentStepIndex += 1
                            }
                        } else {
                            currentStepIndex += 1
                        }
                        return currentStepIndex < totalStepCount - 1
                    } else {
                        isAutoPlaying = false
                        return false
                    }
                }

                if !shouldContinue {
                    await MainActor.run {
                        isAutoPlaying = false
                    }
                    break
                }
            }
        }
    }

    private func stopAutoPlay() {
        autoPlayTask?.cancel()
        autoPlayTask = nil
        if isAutoPlaying {
            isAutoPlaying = false
        }
    }
}

// MARK: - Playback Speed

private enum PlaybackSpeed: String, CaseIterable, Equatable, Sendable, Identifiable {
    case slow
    case normal
    case brisk

    var id: String { rawValue }

    var label: String {
        switch self {
        case .slow: return "0.75×"
        case .normal: return "1.0×"
        case .brisk: return "1.5×"
        }
    }

    var menuTitle: String {
        switch self {
        case .slow: return "0.75× · 细读"
        case .normal: return "1.0× · 标准"
        case .brisk: return "1.5× · 疾速"
        }
    }

    func intervalNanoseconds(reduceMotion: Bool) -> UInt64 {
        if reduceMotion {
            switch self {
            case .slow: return 2_800_000_000
            case .normal: return 2_200_000_000
            case .brisk: return 1_600_000_000
            }
        }
        switch self {
        case .slow: return 1_900_000_000
        case .normal: return 1_350_000_000
        case .brisk: return 900_000_000
        }
    }
}

// MARK: - Adaptive Expression Syntax Palette (Light, Paper & Dark)

private enum ReductionSyntaxColors {
    // Xcode / Apple Developer Light & Paper calibrated
    static let lightDefault = Color(hex: 0x1D1D1F)
    static let lightKeyword = Color(hex: 0x9B2393)
    static let lightConstructor = Color(hex: 0x1C4EB5)
    static let lightNumber = Color(hex: 0x6B42C1)
    static let lightOperator = Color(hex: 0x2B5CE6)
    static let lightPunctuation = Color(hex: 0x6E7582)

    // Xcode / Apple Studio Dark calibrated
    static let darkDefault = Color(hex: 0xECEEF4)
    static let darkKeyword = Color(hex: 0xFC7AA8)
    static let darkConstructor = Color(hex: 0x7AC4FF)
    static let darkNumber = Color(hex: 0xD0B6FF)
    static let darkOperator = Color(hex: 0x7AA4FF)
    static let darkPunctuation = Color(hex: 0x8B92A3)
}

// MARK: - Precomputed Cache Models (Built Once Per Scenario)

private struct PreparedReductionScenario: Equatable {
    let scenarioId: String
    let num: String
    let title: String
    let shortTitle: String
    let enTitle: String
    let tagline: String
    let variants: [PreparedReductionVariant]

    init(scenario: ReductionScenario) {
        self.scenarioId = scenario.id
        self.num = scenario.num
        self.title = scenario.title
        self.shortTitle = scenario.shortTitle
        self.enTitle = scenario.enTitle
        self.tagline = scenario.tagline
        self.variants = scenario.variants.map { variant in
            PreparedReductionVariant(scenarioTitle: scenario.title, variant: variant)
        }
    }
}

private struct PreparedReductionVariant: Equatable, Identifiable {
    let id: String
    let label: String
    let shortLabel: String
    let expression: String
    let summary: String
    let steps: [PreparedReductionStep]
    let fullTraceMarkdown: String

    init(scenarioTitle: String, variant: ReductionVariant) {
        self.id = variant.id
        self.label = variant.label
        self.shortLabel = variant.shortLabel
        self.expression = variant.expression
        self.summary = variant.summary

        let rawSteps = variant.steps
        let count = rawSteps.count
        var builtSteps: [PreparedReductionStep] = []
        builtSteps.reserveCapacity(count)

        var forwardDiffs: [RedexContractumDiff?] = Array(repeating: nil, count: count)
        for idx in 0..<count {
            if idx + 1 < count {
                forwardDiffs[idx] = Self.computeDiff(from: rawSteps[idx], to: rawSteps[idx + 1])
            }
        }

        for idx in 0..<count {
            let raw = rawSteps[idx]
            let isFinal = (idx == count - 1)
            let incomingDiff: RedexContractumDiff? = idx > 0 ? forwardDiffs[idx - 1] : nil
            let outgoingDiff: RedexContractumDiff? = forwardDiffs[idx]

            builtSteps.append(
                PreparedReductionStep(
                    index: idx,
                    raw: raw,
                    isFinalStep: isFinal,
                    incomingDiff: incomingDiff,
                    outgoingDiff: outgoingDiff
                )
            )
        }
        self.steps = builtSteps
        self.fullTraceMarkdown = Self.formatTraceMarkdown(scenarioTitle: scenarioTitle, variant: variant)
    }

    static func formatTraceMarkdown(scenarioTitle: String, variant: ReductionVariant) -> String {
        var lines: [String] = [
            "-- \(scenarioTitle) · \(variant.label)"
        ]
        lines.reserveCapacity(variant.steps.count + 2)
        for (idx, step) in variant.steps.enumerated() {
            let prefix = idx == 0 ? "  " : "= "
            lines.append("\(prefix)\(step.fullExpression)   -- [\(idx + 1)] \(step.rule)")
        }
        return lines.joined(separator: "\n")
    }

    private static func computeDiff(from current: ReductionStep, to next: ReductionStep) -> RedexContractumDiff? {
        let fromRedex = current.redex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fromRedex.isEmpty else { return nil }

        let nextFull = next.fullExpression

        if nextFull.hasPrefix(current.before) && nextFull.hasSuffix(current.after) {
            let startOffset = current.before.count
            let endOffset = nextFull.count - current.after.count
            if endOffset >= startOffset {
                let startIdx = nextFull.index(nextFull.startIndex, offsetBy: startOffset)
                let endIdx = nextFull.index(nextFull.startIndex, offsetBy: endOffset)
                let contractum = String(nextFull[startIdx..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !contractum.isEmpty && contractum != fromRedex {
                    return RedexContractumDiff(fromRedex: fromRedex, toContractum: contractum)
                }
            }
        }

        let prevChars = Array(current.fullExpression)
        let nextChars = Array(nextFull)
        var prefixLen = 0
        let minLen = min(prevChars.count, nextChars.count)
        while prefixLen < minLen && prevChars[prefixLen] == nextChars[prefixLen] {
            prefixLen += 1
        }
        var suffixLen = 0
        while suffixLen < (minLen - prefixLen) &&
                prevChars[prevChars.count - 1 - suffixLen] == nextChars[nextChars.count - 1 - suffixLen] {
            suffixLen += 1
        }

        let nextMidEnd = nextChars.count - suffixLen
        if prefixLen <= nextMidEnd {
            let changed = String(nextChars[prefixLen..<nextMidEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !changed.isEmpty && changed != fromRedex && changed.count <= 96 {
                return RedexContractumDiff(fromRedex: fromRedex, toContractum: changed)
            }
        }

        let trimmedNext = nextFull.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNext.isEmpty && trimmedNext != fromRedex && trimmedNext.count <= 64 {
            return RedexContractumDiff(fromRedex: fromRedex, toContractum: trimmedNext)
        }

        return nil
    }
}

private struct RedexContractumDiff: Equatable {
    let fromRedex: String
    let toContractum: String
}

private struct PreparedReductionStep: Equatable, Identifiable {
    let index: Int
    let stepNumberLabel: String
    let before: String
    let redex: String
    let after: String
    let fullExpression: String
    let rule: String
    let explanation: String
    let trimmedHeapNote: String?
    let isFinalStep: Bool
    let presentation: RuleKindPresentation
    let incomingDiff: RedexContractumDiff?
    let outgoingDiff: RedexContractumDiff?

    // Pre-highlighted AttributedStrings for Light/Paper and Dark wells (zero work in `body`)
    let beforeLight: AttributedString
    let afterLight: AttributedString
    let beforeDark: AttributedString
    let afterDark: AttributedString

    var id: Int { index }

    init(
        index: Int,
        raw: ReductionStep,
        isFinalStep: Bool,
        incomingDiff: RedexContractumDiff?,
        outgoingDiff: RedexContractumDiff?
    ) {
        self.index = index
        self.stepNumberLabel = String(format: "%02d", index + 1)
        self.before = raw.before
        self.redex = raw.redex
        self.after = raw.after
        self.fullExpression = raw.fullExpression
        self.rule = raw.rule
        self.explanation = raw.explanation
        self.isFinalStep = isFinalStep
        self.presentation = RuleKindPresentation(kind: raw.ruleKind, isFinalStep: isFinalStep)
        self.incomingDiff = incomingDiff
        self.outgoingDiff = outgoingDiff

        let trimmed = raw.heapNote?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.trimmedHeapNote = (trimmed?.isEmpty == false) ? trimmed : nil

        self.beforeLight = HaskellExpressionHighlighter.highlight(raw.before, isDark: false)
        self.afterLight = HaskellExpressionHighlighter.highlight(raw.after, isDark: false)
        self.beforeDark = HaskellExpressionHighlighter.highlight(raw.before, isDark: true)
        self.afterDark = HaskellExpressionHighlighter.highlight(raw.after, isDark: true)
    }

    func beforeAttributed(isDark: Bool) -> AttributedString {
        isDark ? beforeDark : beforeLight
    }

    func afterAttributed(isDark: Bool) -> AttributedString {
        isDark ? afterDark : afterLight
    }
}

// MARK: - Single-Pass O(n) Haskell Expression Highlighter (No Regex, Adaptive Light/Dark)

private enum HaskellExpressionHighlighter {
    private static let keywords: Set<String> = [
        "let", "in", "case", "of", "where", "do", "if", "then", "else",
        "data", "newtype", "type", "class", "instance", "deriving"
    ]

    private static let operatorScalars: Set<Character> = [
        "=", ">", "<", "+", "-", "*", "/", ":", "$", ".", "\\", "|", "&", "!", "?", "~", "^", "@"
    ]

    private static let delimiterScalars: Set<Character> = [
        "(", ")", "[", "]", "{", "}", ","
    ]

    static func highlight(_ source: String, isDark: Bool) -> AttributedString {
        guard !source.isEmpty else { return AttributedString() }

        let defaultColor = isDark ? ReductionSyntaxColors.darkDefault : ReductionSyntaxColors.lightDefault
        let keywordColor = isDark ? ReductionSyntaxColors.darkKeyword : ReductionSyntaxColors.lightKeyword
        let constructorColor = isDark ? ReductionSyntaxColors.darkConstructor : ReductionSyntaxColors.lightConstructor
        let numberColor = isDark ? ReductionSyntaxColors.darkNumber : ReductionSyntaxColors.lightNumber
        let operatorColor = isDark ? ReductionSyntaxColors.darkOperator : ReductionSyntaxColors.lightOperator
        let punctuationColor = isDark ? ReductionSyntaxColors.darkPunctuation : ReductionSyntaxColors.lightPunctuation

        var result = AttributedString()
        let chars = Array(source)
        let count = chars.count
        var i = 0

        while i < count {
            let ch = chars[i]

            if ch.isWhitespace {
                let start = i
                while i < count && chars[i].isWhitespace { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = defaultColor
                result.append(segment)
                continue
            }

            if ch == "\"" {
                let start = i
                i += 1
                while i < count {
                    if chars[i] == "\\" && i + 1 < count {
                        i += 2
                        continue
                    }
                    let c = chars[i]
                    i += 1
                    if c == "\"" { break }
                }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = numberColor
                result.append(segment)
                continue
            }

            if ch.isNumber {
                let start = i
                while i < count && (chars[i].isNumber || chars[i] == ".") { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = numberColor
                result.append(segment)
                continue
            }

            if ch.isLetter || ch == "_" {
                let start = i
                while i < count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let word = String(chars[start..<i])
                var segment = AttributedString(word)
                if keywords.contains(word) {
                    segment.foregroundColor = keywordColor
                } else if ch.isUppercase {
                    segment.foregroundColor = constructorColor
                } else {
                    segment.foregroundColor = defaultColor
                }
                result.append(segment)
                continue
            }

            if operatorScalars.contains(ch) {
                let start = i
                while i < count && operatorScalars.contains(chars[i]) { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = operatorColor
                result.append(segment)
                continue
            }

            if delimiterScalars.contains(ch) {
                let start = i
                while i < count && delimiterScalars.contains(chars[i]) { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = punctuationColor
                result.append(segment)
                continue
            }

            var segment = AttributedString(String(ch))
            segment.foregroundColor = defaultColor
            result.append(segment)
            i += 1
        }

        return result
    }
}

// MARK: - Tier 1: Hero Equational Stage (Equatable Isolated)

private struct ReductionHeroStage: View, Equatable {
    let variantId: String
    let originalExpression: String
    let fullTraceMarkdown: String
    let step: PreparedReductionStep
    let previousStep: PreparedReductionStep?
    let stepDirection: Int
    let compact: Bool
    let palette: EditorialPalette
    let reduceMotion: Bool

    @State private var didCopy: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.step == rhs.step
            && lhs.previousStep?.index == rhs.previousStep?.index
            && lhs.stepDirection == rhs.stepDirection
            && lhs.compact == rhs.compact
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
    }

    private var expressionTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        let offsetX: CGFloat = stepDirection >= 0 ? 10 : -10
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: offsetX)),
            removal: .opacity
        )
    }

    private var expressionFont: Font {
        compact
            ? .system(size: 16, weight: .regular, design: .monospaced)
            : .system(size: 21, weight: .regular, design: .monospaced)
    }

    private var redexFont: Font {
        compact
            ? .system(size: 16, weight: .semibold, design: .monospaced)
            : .system(size: 21, weight: .semibold, design: .monospaced)
    }

    var body: some View {
        let style = step.presentation
        let redexAccent = style.accentColor(in: palette)

        VStack(alignment: .leading, spacing: 0) {
            // Subtle previous-step equational continuity line
            if let prev = previousStep {
                HStack(spacing: 8) {
                    Text("=")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.codeMuted)
                        .accessibilityHidden(true)

                    Text(prev.fullExpression)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(palette.codeMuted)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, compact ? 16 : 24)
                .padding(.top, compact ? 12 : 16)
                .padding(.bottom, 2)
                .accessibilityLabel("上一步表达式：\(prev.fullExpression)")
            }

            // Hero active expression (large crisp monospace, horizontal scroll if ultra-long, auto-centering on active redex)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .center, spacing: 0) {
                        if !step.before.isEmpty {
                            Text(step.beforeAttributed(isDark: palette.isDark))
                                .font(expressionFont)
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        if !step.redex.isEmpty {
                            Text(step.redex)
                                .font(redexFont)
                                .foregroundStyle(palette.isDark ? Color.white : palette.ink)
                                .padding(.horizontal, compact ? 6 : 8)
                                .padding(.vertical, compact ? 3 : 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(redexAccent.opacity(palette.isDark ? 0.24 : 0.14))
                                )
                                .overlay(alignment: .bottom) {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(redexAccent)
                                        .frame(height: 2.5)
                                        .padding(.horizontal, 4)
                                }
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 2)
                                .id("activeRedexAnchor")
                        }

                        if !step.after.isEmpty {
                            Text(step.afterAttributed(isDark: palette.isDark))
                                .font(expressionFont)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .id("\(variantId)-step-\(step.index)")
                    .transition(expressionTransition)
                    .padding(.horizontal, compact ? 16 : 24)
                    .padding(.top, previousStep == nil ? (compact ? 20 : 30) : (compact ? 12 : 18))
                    .padding(.bottom, compact ? 20 : 30)
                }
                .frame(maxWidth: .infinity, minHeight: compact ? 68 : 96, alignment: .leading)
                .onChange(of: step.index) { _, _ in
                    guard !step.redex.isEmpty else { return }
                    if reduceMotion {
                        proxy.scrollTo("activeRedexAnchor", anchor: .center)
                    } else {
                        withAnimation(EditorialMotion.snappy) {
                            proxy.scrollTo("activeRedexAnchor", anchor: .center)
                        }
                    }
                }
            }

            HairlineDivider()

            // Single-line transformation preview (`redex  ⟹  contractum`) + semantic heap badge
            HStack(alignment: .center, spacing: 10) {
                if let outgoing = step.outgoingDiff {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text(outgoing.fromRedex)
                                .font(EditorialFonts.codeCaption.weight(.medium))
                                .foregroundStyle(redexAccent)
                                .fixedSize(horizontal: true, vertical: false)

                            Text("⟹")
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.codeMuted)
                                .accessibilityHidden(true)

                            Text(outgoing.toContractum)
                                .font(EditorialFonts.codeCaption.weight(.semibold))
                                .foregroundStyle(palette.verified)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("归约变换：\(outgoing.fromRedex) 归约为 \(outgoing.toContractum)")
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(palette.verified)
                            .accessibilityHidden(true)
                        Text("已达范式 · 无可继续归约子项")
                            .font(EditorialFonts.footnote)
                            .foregroundStyle(palette.verified)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                EditorialBadge(
                    style.semanticBadgeTitle,
                    tone: style.badgeTone,
                    systemImage: style.systemImage
                )
                .fixedSize(horizontal: true, vertical: false)

                if compact {
                    Button {
                        copyToPasteboard(step.fullExpression)
                    } label: {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(didCopy ? palette.verified : palette.codeMuted)
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel(didCopy ? "已复制表达式" : "复制当前表达式")
                }
            }
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 10 : 12)
            .background(palette.codeHeader.opacity(0.6))
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 2, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 2, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 2, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .draggable(step.fullExpression)
        .contextMenu {
            Button("复制当前表达式", systemImage: "doc.on.doc") {
                copyToPasteboard(step.fullExpression)
            }
            Button("复制起始表达式", systemImage: "text.alignleft") {
                copyToPasteboard(originalExpression)
            }
            Button("复制完整归约推导", systemImage: "list.number") {
                copyToPasteboard(fullTraceMarkdown)
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
        .accessibilityElement(children: .contain)
    }

    private func copyToPasteboard(_ text: String) {
        UIPasteboard.general.string = text
        didCopy = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                didCopy = false
            }
        }
    }
}

// MARK: - Tier 2A: GPU-Scaled Progress Scrubber (Zero GeometryReader)

private struct ReductionProgressScrubber: View, Equatable {
    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onJump: (Int) -> Void
    let onScrub: (Int) -> Void

    @State private var trackWidth: CGFloat = 1
    @State private var lastScrubbedIndex: Int = -1

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.currentIndex == rhs.currentIndex
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.steps.count == rhs.steps.count
    }

    private var isAtLastStep: Bool {
        steps.isEmpty || currentIndex >= steps.count - 1
    }

    var body: some View {
        let count = max(steps.count, 1)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                ForEach(steps) { step in
                    let isCurrent = step.index == currentIndex
                    let isCompleted = step.index < currentIndex
                    let barColor: Color = isCurrent
                        ? (step.isFinalStep ? palette.verified : palette.accent)
                        : (isCompleted ? palette.accent.opacity(0.42) : palette.linen)

                    Capsule()
                        .fill(barColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: 6)
                        .scaleEffect(x: 1.0, y: isCurrent ? 1.15 : 0.72, anchor: .center)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onJump(step.index)
                        }
                        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
                        .accessibilityLabel("跳转至第 \(step.index + 1) 步：\(step.rule)")
                }
            }
            .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: currentIndex)
            .onGeometryChange(for: CGFloat.self) { proxy in
                max(proxy.size.width, 1)
            } action: { width in
                trackWidth = width
            }
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        let ratio = min(max(value.location.x / max(trackWidth, 1), 0), 0.9999)
                        let target = min(max(Int(ratio * CGFloat(count)), 0), count - 1)
                        if target != lastScrubbedIndex {
                            lastScrubbedIndex = target
                            onScrub(target)
                        }
                    }
                    .onEnded { _ in
                        lastScrubbedIndex = -1
                    }
            )

            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 4) {
                    Text("步骤")
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.mutedInk)
                    Text("\(currentIndex + 1) / \(count)")
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                        .foregroundStyle(isAtLastStep ? palette.verified : palette.ink)
                        .contentTransition(.numericText())
                        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: currentIndex)
                }
                .accessibilityLabel("当前第 \(currentIndex + 1) 步，共 \(count) 步")

                Spacer(minLength: 8)

                if isAtLastStep {
                    Label("已达范式 Normal Form", systemImage: "checkmark.seal.fill")
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.verified)
                        .lineLimit(1)
                } else if let currentStep = steps[safe: currentIndex] {
                    Text(currentStep.rule)
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }
            }
        }
    }
}

// MARK: - Tier 2B: Single-Row Native Transport Bar (NEVER Wraps Text!)

private struct ReductionTransportBar: View, Equatable {
    let isAtFirstStep: Bool
    let isAtLastStep: Bool
    let isAutoPlaying: Bool
    let playbackSpeed: PlaybackSpeed
    let compact: Bool
    let showButtonTitles: Bool
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onReset: () -> Void
    let onPrevious: () -> Void
    let onTogglePlay: () -> Void
    let onNext: () -> Void
    let onSelectSpeed: (PlaybackSpeed) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isAtFirstStep == rhs.isAtFirstStep
            && lhs.isAtLastStep == rhs.isAtLastStep
            && lhs.isAutoPlaying == rhs.isAutoPlaying
            && lhs.playbackSpeed == rhs.playbackSpeed
            && lhs.compact == rhs.compact
            && lhs.showButtonTitles == rhs.showButtonTitles
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        HStack(spacing: compact ? 8 : 10) {
            // Reset
            Button(action: onReset) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.subheadline.weight(.medium))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .fixedSize()
            .disabled(isAtFirstStep && !isAutoPlaying)
            .opacity((isAtFirstStep && !isAutoPlaying) ? 0.42 : 1.0)
            .accessibilityLabel("重置到第 1 步")

            // Previous
            Button(action: onPrevious) {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.semibold))
                    if showButtonTitles {
                        Text("上一步")
                            .lineLimit(1)
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .fixedSize()
            .disabled(isAtFirstStep)
            .opacity(isAtFirstStep ? 0.42 : 1.0)
            .accessibilityLabel("上一步")

            // Prominent Play / Pause
            Button(action: onTogglePlay) {
                HStack(spacing: 6) {
                    Image(systemName: isAutoPlaying ? "pause.fill" : "play.fill")
                        .font(.caption.weight(.semibold))
                    Text(isAutoPlaying ? "暂停" : "自动演进")
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: compact))
            .fixedSize()
            .accessibilityLabel(isAutoPlaying ? "暂停自动演进" : "开始自动演进")

            // Next
            Button(action: onNext) {
                HStack(spacing: 5) {
                    if showButtonTitles {
                        Text("下一步")
                            .lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .fixedSize()
            .disabled(isAtLastStep)
            .opacity(isAtLastStep ? 0.42 : 1.0)
            .accessibilityLabel("下一步")

            Spacer(minLength: 8)

            // Compact native Speed Menu
            Menu {
                ForEach(PlaybackSpeed.allCases) { speed in
                    Button {
                        onSelectSpeed(speed)
                    } label: {
                        if playbackSpeed == speed {
                            Label(speed.menuTitle, systemImage: "checkmark")
                        } else {
                            Text(speed.menuTitle)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "gauge.with.needle")
                        .font(.caption.weight(.semibold))
                    Text(playbackSpeed.label)
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.secondaryInk)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .frame(minHeight: 34)
                .background(palette.folio, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
                )
                .fixedSize(horizontal: true, vertical: false)
                .contentShape(Capsule())
            }
            .hoverEffect(.highlight)
            .accessibilityLabel("演进倍速：\(playbackSpeed.label)")
        }
    }
}

// MARK: - Tier 3A: Structured Current Step Insight Panel (Equatable Isolated)

private struct ReductionStepInsightPanel: View, Equatable {
    let step: PreparedReductionStep
    let variantSummary: String
    let compact: Bool
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.variantSummary == rhs.variantSummary
            && lhs.compact == rhs.compact
            && lhs.palette == rhs.palette
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        let style = step.presentation

        VStack(alignment: .leading, spacing: 14) {
            // Current step insight plate (calm tonal surface — no heavy box border)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 8) {
                    EditorialBadge(style.semanticBadgeTitle, tone: style.badgeTone, systemImage: style.systemImage)
                        .fixedSize()

                    EditorialInlineText(
                        step.rule,
                        font: EditorialFonts.cardTitle.weight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold)),
                        color: palette.ink,
                        codePointSize: 14,
                        lineSpacing: 2,
                        lineLimit: 2,
                        showCodeBackground: false
                    )

                    Spacer(minLength: 0)
                }

                EditorialInlineText(
                    step.explanation,
                    font: EditorialFonts.bodyProse,
                    color: palette.secondaryInk,
                    codePointSize: 14.5,
                    lineSpacing: 6
                )
                .fixedSize(horizontal: false, vertical: true)

                if let heapNote = step.trimmedHeapNote {
                    let accent = style.accentColor(in: palette)
                    let tint = style.tintColor(in: palette)

                    HStack(alignment: .top, spacing: 0) {
                        Rectangle()
                            .fill(accent)
                            .frame(width: 3)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Image(systemName: "memorychip")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(accent)
                                    .accessibilityHidden(true)
                                Text("堆与求值状态")
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(accent)
                            }

                            EditorialInlineText(
                                heapNote,
                                font: EditorialFonts.codeCaption,
                                color: palette.ink,
                                codePointSize: 12.5,
                                lineSpacing: 3.5,
                                showCodeBackground: false
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(tint)
                    .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("堆与求值状态：\(heapNote)")
                }
            }
            .padding(compact ? 14 : 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                    .fill(palette.folio)
            )

            // Calm variant focus summary below (studio mode only)
            if !compact && !variantSummary.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("观察要点")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)

                    EditorialInlineText(
                        variantSummary,
                        font: EditorialFonts.captionProse,
                        color: palette.secondaryInk,
                        codePointSize: 13.5,
                        lineSpacing: 5
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
            }
        }
    }
}

// MARK: - Tier 3B: Interactive Equational Proof Ledger (Equatable Isolated)

private struct ReductionProofLedger: View, Equatable {
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?
    let onSelectStep: (Int) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.currentIndex == rhs.currentIndex
            && lhs.palette == rhs.palette
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.steps == rhs.steps
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("等式推导记录")
                    .font(EditorialFonts.cardTitle)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Text("共 \(steps.count) 步 · 轻点直达")
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, 4)

            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(steps) { step in
                    ReductionLedgerRow(
                        step: step,
                        isCurrent: step.index == currentIndex,
                        isVisited: step.index < currentIndex,
                        palette: palette,
                        onSelect: { onSelectStep(step.index) }
                    )
                    .equatable()
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
    }
}

private struct ReductionLedgerRow: View, Equatable {
    let step: PreparedReductionStep
    let isCurrent: Bool
    let isVisited: Bool
    let palette: EditorialPalette
    let onSelect: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.isCurrent == rhs.isCurrent
            && lhs.isVisited == rhs.isVisited
            && lhs.palette == rhs.palette
    }

    var body: some View {
        let style = step.presentation
        let indicatorColor = step.isFinalStep ? palette.verified : palette.accent

        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                // Crisp 3pt active indicator rail
                Capsule()
                    .fill(isCurrent ? indicatorColor : Color.clear)
                    .frame(width: 3, height: 22)
                    .padding(.top, 1)
                    .accessibilityHidden(true)

                Text(step.stepNumberLabel)
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .foregroundStyle(isCurrent ? indicatorColor : (isVisited ? palette.secondaryInk : palette.mutedInk))
                    .frame(width: 22, alignment: .leading)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
                    composedExpressionText
                        .font(EditorialFonts.codeCaption)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\(style.semanticBadgeTitle) · \(step.rule)")
                        .font(.caption2)
                        .foregroundStyle(isCurrent ? palette.secondaryInk : palette.mutedInk)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(isCurrent ? palette.accentTint : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("第 \(step.index + 1) 步，\(step.rule)，表达式 \(step.fullExpression)")
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
    }

    private var composedExpressionText: Text {
        let baseColor = isCurrent ? palette.ink : palette.secondaryInk
        let highlightColor = step.isFinalStep ? palette.verified : palette.accent
        return Text(step.before).foregroundStyle(baseColor)
            + Text(step.redex).foregroundStyle(highlightColor).bold()
            + Text(step.after).foregroundStyle(baseColor)
    }
}

// MARK: - Rule Kind Semantic Presentation

private struct RuleKindPresentation: Equatable {
    let semanticBadgeTitle: String
    let badgeTone: EditorialBadgeTone
    let systemImage: String
    private let normalizedKind: String
    private let isFinalStep: Bool

    init(kind: String, isFinalStep: Bool) {
        self.normalizedKind = kind.lowercased()
        self.isFinalStep = isFinalStep

        if isFinalStep && (self.normalizedKind == "normal" || self.normalizedKind == "nf" || self.normalizedKind == "share") {
            self.semanticBadgeTitle = "范式 Normal Form"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"
            return
        }

        switch self.normalizedKind {
        case "thunk":
            self.semanticBadgeTitle = "Thunk 挂起"
            self.badgeTone = .warn
            self.systemImage = "tray.full"
        case "whnf", "strict":
            self.semanticBadgeTitle = "WHNF 弱头范式"
            self.badgeTone = .warn
            self.systemImage = "bolt.fill"
        case "share":
            self.semanticBadgeTitle = "Sharing 共享覆写"
            self.badgeTone = .verified
            self.systemImage = "arrow.triangle.merge"
        case "beta":
            self.semanticBadgeTitle = "β-归约"
            self.badgeTone = .accent
            self.systemImage = "function"
        case "eta":
            self.semanticBadgeTitle = "η-归约"
            self.badgeTone = .accent
            self.systemImage = "equal"
        case "pattern":
            self.semanticBadgeTitle = "模式匹配"
            self.badgeTone = .accent
            self.systemImage = "square.grid.2x2"
        case "shortcircuit":
            self.semanticBadgeTitle = "短路求值"
            self.badgeTone = .verified
            self.systemImage = "scissors"
        case "law":
            self.semanticBadgeTitle = "代数定律"
            self.badgeTone = .neutral
            self.systemImage = "equal.circle"
        case "desugar":
            self.semanticBadgeTitle = "语法去糖"
            self.badgeTone = .neutral
            self.systemImage = "wand.and.stars"
        case "fix", "corecursion":
            self.semanticBadgeTitle = "不动点展开"
            self.badgeTone = .accent
            self.systemImage = "infinity"
        case "normal", "nf":
            self.semanticBadgeTitle = "范式 Normal Form"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"
        default:
            self.semanticBadgeTitle = isFinalStep ? "范式 Normal Form" : kind.uppercased()
            self.badgeTone = isFinalStep ? .verified : .neutral
            self.systemImage = isFinalStep ? "checkmark.seal" : "arrow.right.circle"
        }
    }

    func accentColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn: return palette.warn
        case .verified: return palette.verified
        case .fault: return palette.fault
        default: return palette.accent
        }
    }

    func tintColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn: return palette.warnTint
        case .verified: return palette.verifiedTint
        case .fault: return palette.faultTint
        default: return palette.accentTint
        }
    }
}

// MARK: - Safe Collection Subscript Helper

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
