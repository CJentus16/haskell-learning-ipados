import SwiftUI

// MARK: - Equational Reduction Stepper View

/// Interactive, high-craft step-by-step equational reduction studio for Haskell
/// Call-by-Need evaluation, fold comparison, Monad desugaring, and lazy stream sharing.
///
/// Architecture & 120fps Performance:
/// - Precomputes O(n) Light/Dark syntax highlights, redex-to-contractum diffs, semantic rule
///   presentations, and deterministic 3-option Brilliant prediction decks ONCE per scenario load
///   (never inside `body`).
/// - Supports both classic `观察推演` step-through and Brilliant.org-inspired `预测挑战`
///   ("Play First, Predict, Then Explain") with gentle `EditorialShakeEffect`, Socratic hints,
///   jade mastery feedback, `StudioHaptics`, and locked 60–120fps `.equatable()` subviews.
public struct ReductionStepperView: View {
    public let scenario: ReductionScenario
    public var compact: Bool

    // Optional studio-mode bindings & metadata (unused when embedded in ChapterReaderView)
    private let categoryTitle: String?
    private let resetNonce: Int
    private let relatedChapterTitle: String?
    private let relatedTypeclassId: String?
    private let relatedTypeclassKind: String?
    private let externalPredictMode: Binding<Bool>?
    private let predictedStepKeys: Set<String>
    private let onActiveVariantChange: ((Int) -> Void)?
    private let onCanResetChange: ((Bool) -> Void)?
    private let onStepPredicted: ((String) -> Void)?
    private let onJumpToChapter: ((Int) -> Void)?
    private let onJumpToTypeclass: ((String) -> Void)?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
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
    @State private var isWideTransportLarge: Bool = true

    // Brilliant.org "Predict Next Step" interaction state (100% touch-first)
    @State private var localPredictMode: Bool = false
    @State private var wrongOptionIdsForCurrentStep: Set<String> = []
    @State private var shakeTriggerByOptionId: [String: Int] = [:]
    @State private var activeMisconceptionHint: String? = nil
    @State private var solvedCurrentStepInSession: Bool = false
    @State private var revealedMaxStepIndex: Int = 0
    @State private var autoAdvanceTask: Task<Void, Never>? = nil

    /// Primary public initializer (fully source-compatible with embedded `ChapterReaderView`).
    public init(scenario: ReductionScenario, compact: Bool = false) {
        self.scenario = scenario
        self.compact = compact
        self.categoryTitle = nil
        self.resetNonce = 0
        self.relatedChapterTitle = nil
        self.relatedTypeclassId = nil
        self.relatedTypeclassKind = nil
        self.externalPredictMode = nil
        self.predictedStepKeys = []
        self.onActiveVariantChange = nil
        self.onCanResetChange = nil
        self.onStepPredicted = nil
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
        isPredictMode: Binding<Bool>? = nil,
        predictedStepKeys: Set<String> = [],
        onActiveVariantChange: ((Int) -> Void)?,
        onCanResetChange: ((Bool) -> Void)?,
        onStepPredicted: ((String) -> Void)? = nil,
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
        self.externalPredictMode = isPredictMode
        self.predictedStepKeys = predictedStepKeys
        self.onActiveVariantChange = onActiveVariantChange
        self.onCanResetChange = onCanResetChange
        self.onStepPredicted = onStepPredicted
        self.onJumpToChapter = onJumpToChapter
        self.onJumpToTypeclass = onJumpToTypeclass
        self._prepared = State(initialValue: PreparedReductionScenario(scenario: scenario))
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
        EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion)
    }

    private var isPredictModeActive: Bool {
        guard !compact else { return false }
        return externalPredictMode?.wrappedValue ?? localPredictMode
    }

    private var interactionModeBinding: Binding<ReductionInteractionMode> {
        Binding(
            get: { isPredictModeActive ? .predict : .observe },
            set: { newMode in
                setPredictMode(newMode == .predict, fireHaptics: false)
            }
        )
    }

    private func predictionStepKey(variantId: String, stepIndex: Int) -> String {
        "\(prepared.scenarioId)::\(variantId)::\(stepIndex)"
    }

    private func predictedIndices(for variant: PreparedReductionVariant) -> Set<Int> {
        guard !predictedStepKeys.isEmpty else { return [] }
        let predictableCount = max(0, variant.steps.count - 1)
        var result: Set<Int> = []
        for idx in 0..<predictableCount {
            if predictedStepKeys.contains(predictionStepKey(variantId: variant.id, stepIndex: idx)) {
                result.insert(idx)
            }
        }
        return result
    }

    private var variantOptions: [ReductionVariantOption] {
        prepared.variants.enumerated().map { idx, item in
            ReductionVariantOption(index: idx, id: item.id, title: item.shortLabel)
        }
    }

    private var variantOptionBinding: Binding<ReductionVariantOption> {
        Binding(
            get: {
                let options = variantOptions
                return options[safe: safeVariantIndex] ?? ReductionVariantOption(index: 0, id: "default", title: "")
            },
            set: { option in
                selectVariant(option.index, fireHaptics: false)
            }
        )
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 14 : 20) {
            if let variant = activeVariant, let step = activeStep {
                let predictedSet = predictedIndices(for: variant)
                let isPredictChallengeStep = isPredictModeActive && !step.isFinalStep && !step.predictionOptions.isEmpty
                let hideContractumSpoiler = isPredictChallengeStep && !solvedCurrentStepInSession
                let currentStepKey = predictionStepKey(variantId: variant.id, stepIndex: step.index)
                let isCurrentStepAlreadyMastered = predictedStepKeys.contains(currentStepKey)

                // Studio Header (clean title + subtitle + gliding segmented variant & mode switchers)
                if !compact {
                    studioHeader(variant: variant, predictedCount: predictedSet.count)
                } else if prepared.variants.count > 1 {
                    StudioSlidingSegmentedControl(
                        options: variantOptions,
                        selection: variantOptionBinding,
                        style: .fullWidth,
                        accessibilityTitle: "切换归约对比变体",
                        title: \.title
                    )
                }

                // Tier 1 — Hero Equational Stage (Clean Architectural Recessed Tonal Stage)
                ReductionHeroStage(
                    variantId: variant.id,
                    step: step,
                    previousStep: previousStep,
                    stepDirection: stepDirection,
                    compact: compact,
                    hideContractumSpoiler: hideContractumSpoiler,
                    palette: palette,
                    fontScale: fontScale,
                    reduceMotion: reduceMotion
                )
                .equatable()

                // Tier 1.5 — Brilliant.org Active Prediction Deck ("Play First, Predict, Then Explain")
                if isPredictChallengeStep {
                    ReductionPredictionDeck(
                        variantId: variant.id,
                        step: step,
                        totalPredictableSteps: max(steps.count - 1, 1),
                        wrongOptionIds: wrongOptionIdsForCurrentStep,
                        shakeTriggerByOptionId: shakeTriggerByOptionId,
                        activeMisconceptionHint: activeMisconceptionHint,
                        isSolved: solvedCurrentStepInSession,
                        isAlreadyMastered: isCurrentStepAlreadyMastered,
                        palette: palette,
                        fontScale: fontScale,
                        reduceMotion: reduceMotion,
                        legibilityWeight: legibilityWeight,
                        onPickOption: { option in
                            handlePredictionSelection(option, for: step, in: variant)
                        },
                        onAdvanceNext: {
                            advanceAfterSolvedPrediction()
                        }
                    )
                    .equatable()
                } else if isPredictModeActive && step.isFinalStep {
                    ReductionPredictCompletionBanner(
                        variant: variant,
                        totalVariants: prepared.variants.count,
                        currentVariantIndex: safeVariantIndex,
                        predictedIndices: predictedSet,
                        palette: palette,
                        fontScale: fontScale,
                        onReplay: {
                            StudioHaptics.tap()
                            resetSteps()
                        },
                        onNextVariant: prepared.variants.count > 1 ? {
                            selectVariant((safeVariantIndex + 1) % prepared.variants.count)
                        } : nil
                    )
                }

                // Tier 2 — Clean Single-Row Scrubber & Native Transport Bar (NEVER wraps!)
                VStack(alignment: .leading, spacing: compact ? 10 : 12) {
                    ReductionProgressScrubber(
                        variantId: variant.id,
                        steps: steps,
                        currentIndex: safeStepIndex,
                        predictedIndices: predictedSet,
                        hideRuleSpoiler: hideContractumSpoiler,
                        palette: palette,
                        fontScale: fontScale,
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
                        isPredictMode: isPredictModeActive,
                        playbackSpeed: playbackSpeed,
                        compact: compact,
                        showButtonTitles: !compact && (fontScale == .large ? isWideTransportLarge : isWideTransport),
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
                        hideSpoiler: false,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight
                    )
                    .equatable()
                } else {
                    studioTierThree(
                        variant: variant,
                        step: step,
                        hideSpoiler: hideContractumSpoiler,
                        predictedIndices: predictedSet
                    )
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
            let nextWideTransportLarge = width >= 500
            if isWideTransportLarge != nextWideTransportLarge {
                isWideTransportLarge = nextWideTransportLarge
            }
        }
        .onChange(of: scenario) { _, newScenario in
            stopAutoPlay()
            cancelAutoAdvance()
            prepared = PreparedReductionScenario(scenario: newScenario)
            selectedVariantIndex = 0
            currentStepIndex = 0
            stepDirection = 1
            revealedMaxStepIndex = 0
            resetPredictionStateForStep()
            onActiveVariantChange?(0)
            onCanResetChange?(false)
        }
        .onChange(of: resetNonce) { _, _ in
            resetSteps()
        }
        .onChange(of: currentStepIndex) { _, newValue in
            if newValue > revealedMaxStepIndex {
                revealedMaxStepIndex = newValue
            }
            onCanResetChange?(newValue > 0 || isAutoPlaying)
        }
        .onChange(of: isAutoPlaying) { _, playing in
            onCanResetChange?(safeStepIndex > 0 || playing)
        }
        .onChange(of: isPredictModeActive) { _, predict in
            if predict {
                stopAutoPlay()
            }
            cancelAutoAdvance()
            resetPredictionStateForStep()
        }
        .onChange(of: isWorkspaceActive) { _, active in
            if !active {
                stopAutoPlay()
                cancelAutoAdvance()
            }
        }
        .onDisappear {
            stopAutoPlay()
            cancelAutoAdvance()
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Studio Header (Swiss-Japanese Atelier Opener)

    private func studioHeader(variant: PreparedReductionVariant, predictedCount: Int) -> some View {
        let totalPredictable = max(variant.steps.count - 1, 1)
        let shouldSideBySidePickers = isWideCanvas && prepared.variants.count <= 2

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(prepared.num)
                    .font(EditorialFonts.scaled(32, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.ink.opacity(palette.isDark ? 0.36 : 0.28))
                    .fixedSize()

                VStack(alignment: .leading, spacing: 4) {
                    if let categoryTitle, !categoryTitle.isEmpty {
                        Text(categoryTitle)
                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.accent)
                    }

                    EditorialInlineText(
                        prepared.title,
                        font: EditorialFonts.chapterTitle,
                        color: palette.ink,
                        codePointSize: 22,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }
            }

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

            // Gliding Studio segmented controls: Variant Switcher + Brilliant Mode Toggle (`观察推演` | `预测挑战`)
            if shouldSideBySidePickers {
                HStack(alignment: .center, spacing: 12) {
                    if prepared.variants.count > 1 {
                        StudioSlidingSegmentedControl(
                            options: variantOptions,
                            selection: variantOptionBinding,
                            style: .compact,
                            accessibilityTitle: "切换归约对比变体",
                            title: \.title
                        )
                        .frame(maxWidth: 420, alignment: .leading)
                    } else {
                        singleVariantReadout(variant: variant)
                    }

                    Spacer(minLength: 8)

                    modeTogglePicker(predictedCount: predictedCount, totalPredictable: totalPredictable)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    if prepared.variants.count > 1 {
                        StudioSlidingSegmentedControl(
                            options: variantOptions,
                            selection: variantOptionBinding,
                            style: .fullWidth,
                            accessibilityTitle: "切换归约对比变体",
                            title: \.title
                        )
                        .frame(maxWidth: 640, alignment: .leading)
                    } else {
                        singleVariantReadout(variant: variant)
                    }

                    modeTogglePicker(predictedCount: predictedCount, totalPredictable: totalPredictable)
                }
            }
        }
    }

    private func singleVariantReadout(variant: PreparedReductionVariant) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "function")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
            Text(variant.label)
                .font(EditorialFonts.scaledCodeInline(fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
        }
    }

    private func modeTogglePicker(predictedCount: Int, totalPredictable: Int) -> some View {
        HStack(spacing: 10) {
            StudioSlidingSegmentedControl(
                options: ReductionInteractionMode.allCases,
                selection: interactionModeBinding,
                style: .compact,
                accessibilityTitle: "切换观察推演与预测挑战模式",
                title: \.title
            )
            .fixedSize(horizontal: true, vertical: false)

            if isPredictModeActive && predictedCount > 0 {
                EditorialBadge(
                    "\(predictedCount)/\(totalPredictable)",
                    tone: predictedCount >= totalPredictable ? .verified : .accent,
                    systemImage: predictedCount >= totalPredictable ? "checkmark.seal.fill" : "sparkles"
                )
                .transition(.scale(scale: 0.88).combined(with: .opacity))
            }
        }
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: predictedCount)
    }

    // MARK: - Studio Tier 3 (Balanced 2-Column Insight & Proof Ledger)

    @ViewBuilder
    private func studioTierThree(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        hideSpoiler: Bool,
        predictedIndices: Set<Int>
    ) -> some View {
        let insightColumn = ReductionStepInsightPanel(
            step: step,
            variantSummary: variant.summary,
            compact: false,
            hideSpoiler: hideSpoiler,
            palette: palette,
            fontScale: fontScale,
            legibilityWeight: legibilityWeight
        )
        .equatable()

        let ledgerColumn = VStack(alignment: .leading, spacing: 14) {
            ReductionProofLedger(
                steps: steps,
                currentIndex: safeStepIndex,
                isPredictMode: isPredictModeActive,
                revealedMaxIndex: max(revealedMaxStepIndex, safeStepIndex),
                predictedIndices: predictedIndices,
                palette: palette,
                fontScale: fontScale,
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
                            .accessibilityHidden(true)
                        Text(relatedChapterTitle ?? scenario.relatedChapterLabel)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(ReductionQuietPillButtonStyle())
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
                            .accessibilityHidden(true)
                        Text(typeclassId)
                            .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                        if let kind = relatedTypeclassKind, !kind.isEmpty {
                            Text(kind)
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(1)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(ReductionQuietPillButtonStyle())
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
                .accessibilityHidden(true)
            Text("当前归约场景暂无可用步骤。")
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.vertical, 12)
    }

    // MARK: - Actions, Prediction Challenge & Auto-Play

    private func setPredictMode(_ enabled: Bool, fireHaptics: Bool = true) {
        guard isPredictModeActive != enabled else { return }
        if fireHaptics {
            StudioHaptics.selection()
        }
        stopAutoPlay()
        cancelAutoAdvance()
        EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
            if let externalPredictMode {
                externalPredictMode.wrappedValue = enabled
            } else {
                localPredictMode = enabled
            }
            resetPredictionStateForStep()
        }
    }

    private func handlePredictionSelection(
        _ option: PreparedPredictionOption,
        for step: PreparedReductionStep,
        in variant: PreparedReductionVariant
    ) {
        guard !solvedCurrentStepInSession else { return }

        if option.isCorrect {
            StudioHaptics.success()
            cancelAutoAdvance()
            let key = predictionStepKey(variantId: variant.id, stepIndex: step.index)
            onStepPredicted?(key)

            let markSolved = {
                solvedCurrentStepInSession = true
                activeMisconceptionHint = nil
                revealedMaxStepIndex = max(revealedMaxStepIndex, min(step.index + 1, steps.count - 1))
            }
            if reduceMotion {
                markSolved()
            } else {
                withAnimation(EditorialMotion.snappy, markSolved)
            }

            let targetIndex = step.index + 1
            let shouldAnimate = !reduceMotion
            let delayNanos: UInt64 = reduceMotion ? 700_000_000 : 920_000_000
            autoAdvanceTask = Task {
                try? await Task.sleep(nanoseconds: delayNanos)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard isPredictModeActive,
                          safeStepIndex == step.index,
                          targetIndex < steps.count else { return }
                    stepDirection = 1
                    if shouldAnimate {
                        withAnimation(EditorialMotion.heroMorph) {
                            currentStepIndex = targetIndex
                            resetPredictionStateForStep()
                        }
                    } else {
                        currentStepIndex = targetIndex
                        resetPredictionStateForStep()
                    }
                }
            }
        } else {
            StudioHaptics.softError()
            let applyWrong = {
                wrongOptionIdsForCurrentStep.insert(option.id)
                shakeTriggerByOptionId[option.id, default: 0] &+= 1
                activeMisconceptionHint = option.misconceptionCue
            }
            if reduceMotion {
                applyWrong()
            } else {
                withAnimation(EditorialMotion.disclosure, applyWrong)
            }
        }
    }

    private func advanceAfterSolvedPrediction() {
        cancelAutoAdvance()
        guard safeStepIndex < steps.count - 1 else { return }
        StudioHaptics.selection()
        stepDirection = 1
        let target = safeStepIndex + 1
        if reduceMotion {
            currentStepIndex = target
            resetPredictionStateForStep()
        } else {
            withAnimation(EditorialMotion.heroMorph) {
                currentStepIndex = target
                resetPredictionStateForStep()
            }
        }
    }

    private func resetPredictionStateForStep() {
        wrongOptionIdsForCurrentStep.removeAll()
        shakeTriggerByOptionId.removeAll()
        activeMisconceptionHint = nil
        solvedCurrentStepInSession = false
    }

    private func cancelAutoAdvance() {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
    }

    private func selectVariant(_ index: Int, fireHaptics: Bool = true) {
        let clamped = min(max(index, 0), max(prepared.variants.count - 1, 0))
        guard clamped != safeVariantIndex else { return }
        if fireHaptics {
            StudioHaptics.selection()
        }
        stopAutoPlay()
        cancelAutoAdvance()
        stepDirection = 1
        EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
            selectedVariantIndex = clamped
            currentStepIndex = 0
            revealedMaxStepIndex = 0
            resetPredictionStateForStep()
        }
        onActiveVariantChange?(clamped)
    }

    private func jumpToStep(_ index: Int, fromScrub: Bool) {
        let clamped = min(max(index, 0), max(steps.count - 1, 0))
        guard clamped != safeStepIndex else { return }
        StudioHaptics.selection()
        if isAutoPlaying || !fromScrub {
            stopAutoPlay()
        }
        cancelAutoAdvance()
        stepDirection = clamped >= safeStepIndex ? 1 : -1
        if reduceMotion || fromScrub {
            currentStepIndex = clamped
            resetPredictionStateForStep()
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = clamped
                resetPredictionStateForStep()
            }
        }
    }

    private func resetSteps() {
        stopAutoPlay()
        cancelAutoAdvance()
        let needsPredictionReset = !wrongOptionIdsForCurrentStep.isEmpty || solvedCurrentStepInSession || activeMisconceptionHint != nil
        guard safeStepIndex != 0 || needsPredictionReset else { return }
        StudioHaptics.tap()
        stepDirection = -1
        if reduceMotion {
            currentStepIndex = 0
            revealedMaxStepIndex = 0
            resetPredictionStateForStep()
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = 0
                revealedMaxStepIndex = 0
                resetPredictionStateForStep()
            }
        }
    }

    private func stepBackward() {
        stopAutoPlay()
        cancelAutoAdvance()
        guard safeStepIndex > 0 else { return }
        StudioHaptics.selection()
        stepDirection = -1
        if reduceMotion {
            currentStepIndex = safeStepIndex - 1
            resetPredictionStateForStep()
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = safeStepIndex - 1
                resetPredictionStateForStep()
            }
        }
    }

    private func stepForward() {
        stopAutoPlay()
        cancelAutoAdvance()
        guard safeStepIndex < steps.count - 1 else { return }
        StudioHaptics.selection()
        stepDirection = 1
        if reduceMotion {
            currentStepIndex = safeStepIndex + 1
            resetPredictionStateForStep()
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = safeStepIndex + 1
                resetPredictionStateForStep()
            }
        }
    }

    private func selectPlaybackSpeed(_ speed: PlaybackSpeed) {
        guard playbackSpeed != speed else { return }
        StudioHaptics.selection()
        playbackSpeed = speed
        if isAutoPlaying {
            startAutoPlayLoop()
        }
    }

    private func toggleAutoPlay() {
        StudioHaptics.tap()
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
                            withAnimation(EditorialMotion.heroMorph) {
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

// MARK: - Interaction Mode (`观察推演` | `预测挑战`) & Lightweight Variant Option

private struct ReductionVariantOption: Hashable, Identifiable {
    let index: Int
    let id: String
    let title: String
}

private enum ReductionInteractionMode: String, CaseIterable, Identifiable, Hashable {
    case observe
    case predict

    var id: String { rawValue }

    var title: String {
        switch self {
        case .observe: return "观察推演"
        case .predict: return "预测挑战"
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

// MARK: - Adaptive Quiet 3-Tone Editorial Syntax Palette (Synced 1:1 with HaskellSyntaxHighlighter)

private enum ReductionSyntaxColors {
    static var lightSyntax: EditorialSyntaxPalette {
        HaskellSyntaxHighlighter.syntaxPalette(onDarkWell: false)
    }

    static var darkSyntax: EditorialSyntaxPalette {
        HaskellSyntaxHighlighter.syntaxPalette(onDarkWell: true)
    }

    static func resolved(isDark: Bool) -> EditorialSyntaxPalette {
        isDark ? darkSyntax : lightSyntax
    }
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
        let allVariants = scenario.variants
        self.variants = allVariants.map { variant in
            let siblings = allVariants.filter { $0.id != variant.id }
            return PreparedReductionVariant(
                scenarioTitle: scenario.title,
                variant: variant,
                siblingVariants: siblings
            )
        }
    }
}

private struct PreparedPredictionOption: Equatable, Identifiable {
    let id: String
    let expression: String
    let isCorrect: Bool
    let misconceptionCue: String
    let highlightedLight: AttributedString
    let highlightedDark: AttributedString

    init(
        id: String,
        expression: String,
        isCorrect: Bool,
        misconceptionCue: String
    ) {
        self.id = id
        self.expression = expression
        self.isCorrect = isCorrect
        self.misconceptionCue = misconceptionCue
        self.highlightedLight = HaskellExpressionHighlighter.highlight(expression, isDark: false)
        self.highlightedDark = HaskellExpressionHighlighter.highlight(expression, isDark: true)
    }

    func attributed(isDark: Bool) -> AttributedString {
        isDark ? highlightedDark : highlightedLight
    }
}

private struct PreparedReductionVariant: Equatable, Identifiable {
    let id: String
    let label: String
    let shortLabel: String
    let expression: String
    let summary: String
    let steps: [PreparedReductionStep]

    init(
        scenarioTitle: String,
        variant: ReductionVariant,
        siblingVariants: [ReductionVariant]
    ) {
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
            let predictionOptions: [PreparedPredictionOption] = isFinal
                ? []
                : Self.buildPredictionOptions(
                    stepIndex: idx,
                    rawSteps: rawSteps,
                    variant: variant,
                    siblingVariants: siblingVariants
                )

            builtSteps.append(
                PreparedReductionStep(
                    index: idx,
                    raw: raw,
                    isFinalStep: isFinal,
                    incomingDiff: incomingDiff,
                    outgoingDiff: outgoingDiff,
                    predictionOptions: predictionOptions
                )
            )
        }
        self.steps = builtSteps
    }

    // MARK: - Deterministic Brilliant Prediction Deck Generator (Zero Runtime Allocation)

    private static func buildPredictionOptions(
        stepIndex: Int,
        rawSteps: [ReductionStep],
        variant: ReductionVariant,
        siblingVariants: [ReductionVariant]
    ) -> [PreparedPredictionOption] {
        guard stepIndex + 1 < rawSteps.count else { return [] }
        let current = rawSteps[stepIndex]
        let next = rawSteps[stepIndex + 1]
        let currentExpr = current.fullExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        let correctExpr = next.fullExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !correctExpr.isEmpty else { return [] }

        var distractors: [(expr: String, cue: String)] = []
        var usedExpressions: Set<String> = [correctExpr, currentExpr]

        func appendDistractor(_ rawExpr: String, cue: String) {
            guard distractors.count < 2 else { return }
            let trimmed = rawExpr.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= 140, !usedExpressions.contains(trimmed) else { return }
            usedExpressions.insert(trimmed)
            distractors.append((trimmed, cue))
        }

        let initialBinding = extractLetBinding(from: rawSteps.first?.fullExpression ?? "")

        // 1. Pedagogical Call-by-Need misconception distractors (let-thunk, skipped sharing, eager inner reduction)
        if let binding = extractLetBinding(from: currentExpr) {
            let duplicated = replaceIdentifier(binding.name, with: "(\(binding.rhs))", in: binding.body)
            appendDistractor(
                duplicated,
                cue: "这是 Call-by-Name 的重复展开；Call-by-Need 只在堆上建立单个共享 Thunk，不会急着把绑定体复制多份。"
            )
            if let eagerRhs = evaluateSimpleBinaryArithmetic(in: binding.rhs) {
                appendDistractor(
                    "let \(binding.name) = \(eagerRhs) in \(binding.body)",
                    cue: "这是急切求值（Call-by-Value）；惰性求值在绑定阶段不会立即计算右侧算术表达式。"
                )
                let eagerBody = replaceIdentifier(binding.name, with: eagerRhs, in: binding.body)
                appendDistractor(
                    eagerBody,
                    cue: "急切求值会提前算完绑定并代入；GHC 会先进入主体，等真正需求时再强制求值。"
                )
            }
        }

        if current.ruleKind.lowercased() == "share", let binding = initialBinding {
            let unshared = replaceIdentifier(binding.name, with: "(\(binding.rhs))", in: currentExpr)
            appendDistractor(
                unshared,
                cue: "忽略了堆节点共享（Sharing）：第一次求值后 Thunk 已被原地覆写，第二次引用直接复用结果。"
            )
        }

        if let eagerInner = reduceOneParenthesizedArithmetic(in: correctExpr) {
            appendDistractor(
                eagerInner,
                cue: "过早对内部子表达式执行了严格求值；惰性归约会在堆中保留未求值的 Thunk，而非立即折叠算术。"
            )
        }

        if currentExpr.contains("take ") && currentExpr.contains("[1..]") {
            appendDistractor(
                "take 3 [1, 2, 3]",
                cue: "无限流不会一次性展开完整列表；take 每次仅按需驱动 enumFrom 吐出一个 (:) 构造子。"
            )
        }

        if current.ruleKind.lowercased() == "shortcircuit" {
            if currentExpr.contains("False &&") {
                appendDistractor(
                    "False && undefined",
                    cue: "(&&) 对右操作数非严格：遇到 False 即立刻短路，绝不会去触碰右支的 undefined。"
                )
            } else if currentExpr.contains("Nothing >>=") {
                appendDistractor(
                    "Just (Nothing + 1)",
                    cue: "Monad 失败态命中 Nothing >>= _ = Nothing，会直接跳过右侧整个 lambda。"
                )
            } else if currentExpr.contains("take 0") {
                appendDistractor(
                    "1 : 2 : 3 : enumFrom 4",
                    cue: "take 0 _ = [] 是短路基准情形，会立即以 [] 收尾并丢弃尾部休眠 Thunk。"
                )
            }
        }

        if currentExpr.hasPrefix("do {") {
            let wrongSeq = correctExpr.replacingOccurrences(of: ">>=", with: ">>")
            appendDistractor(
                wrongSeq,
                cue: "注意 `<-` 绑定必须把解包出的值传给后续作用域，去糖后应使用 `(>>=)` 与 lambda，而非丢弃值的 `(>>)`。"
            )
        }

        // 2. Plausible step-skipping distractors from later steps of the same variant
        if stepIndex + 2 < rawSteps.count {
            appendDistractor(
                rawSteps[stepIndex + 2].fullExpression,
                cue: "这一步跳过了中间的按需归约环节；请追踪当前外层 Redex 精确的下一步重写。"
            )
        }
        if stepIndex + 1 < rawSteps.count - 1, let lastStep = rawSteps.last {
            appendDistractor(
                lastStep.fullExpression,
                cue: "这是最终范式而非当前单步结果；先确认紧接在当前 Redex 之后的中间状态。"
            )
        }
        if stepIndex + 3 < rawSteps.count {
            appendDistractor(
                rawSteps[stepIndex + 3].fullExpression,
                cue: "步幅跨得太远了，当前只需完成单个 Redex 的等式替换。"
            )
        }

        // 3. Analogous steps from sibling variants (e.g. foldl vs foldl' vs foldr)
        for sibling in siblingVariants {
            if distractors.count >= 2 { break }
            let candidateIndices = [stepIndex + 1, stepIndex, max(0, sibling.steps.count - 1)]
            for sIdx in candidateIndices where sibling.steps.indices.contains(sIdx) {
                appendDistractor(
                    sibling.steps[sIdx].fullExpression,
                    cue: "这是对照变体的求值路径，注意当前变体在严格性与求值顺序上的差异。"
                )
            }
        }

        // 4. Earlier-step or safe structural fallback (guarantees strictly 3 options for every step)
        if stepIndex > 0 {
            appendDistractor(
                rawSteps[stepIndex - 1].fullExpression,
                cue: "这是上一步的表达式，归约应当向前推进而不是回退。"
            )
        }

        for idx in 0..<rawSteps.count where idx != stepIndex && idx != stepIndex + 1 {
            appendDistractor(
                rawSteps[idx].fullExpression,
                cue: "该表达式属于本推演中的其他阶段，并非当前 Redex 的直接下一步。"
            )
        }

        if distractors.count < 2 {
            let trimmedRedex = current.redex.trimmingCharacters(in: .whitespacesAndNewlines)
            appendDistractor(
                "\(current.before)THUNK(\(trimmedRedex))\(current.after)",
                cue: "此处并不会将当前 Redex 原样再次封装为 Thunk。"
            )
        }
        if distractors.count < 2 {
            appendDistractor(
                "(\(correctExpr)) `seq` \(currentExpr)",
                cue: "GHC 不会在无 `seq` 标注时插入额外的强制求值屏障。"
            )
        }

        let rawOptions: [PreparedPredictionOption] = [
            PreparedPredictionOption(
                id: "\(variant.id)-\(stepIndex)-correct",
                expression: correctExpr,
                isCorrect: true,
                misconceptionCue: ""
            )
        ] + distractors.enumerated().map { offset, item in
            PreparedPredictionOption(
                id: "\(variant.id)-\(stepIndex)-d\(offset)",
                expression: item.expr,
                isCorrect: false,
                misconceptionCue: item.cue
            )
        }

        // Deterministic stable sort using FNV-1a hash so option order is evenly distributed across A/B/C with zero flicker
        return rawOptions.sorted { lhs, rhs in
            let lh = fnv1a64("\(variant.id)::\(stepIndex)::\(lhs.expression)")
            let rh = fnv1a64("\(variant.id)::\(stepIndex)::\(rhs.expression)")
            if lh != rh { return lh < rh }
            return lhs.expression < rhs.expression
        }
    }

    private static func fnv1a64(_ string: String) -> UInt64 {
        var hash: UInt64 = 14695981039346656037
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return hash
    }

    private static func extractLetBinding(from expr: String) -> (name: String, rhs: String, body: String)? {
        guard expr.hasPrefix("let "),
              let eqRange = expr.range(of: " = "),
              let inRange = expr.range(of: " in ", range: eqRange.upperBound..<expr.endIndex) else {
            return nil
        }
        let name = String(expr[expr.index(expr.startIndex, offsetBy: 4)..<eqRange.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        let rhs = String(expr[eqRange.upperBound..<inRange.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        let body = String(expr[inRange.upperBound...])
            .trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "'" }),
              !rhs.isEmpty, !body.isEmpty else {
            return nil
        }
        return (name, rhs, body)
    }

    private static func replaceIdentifier(_ identifier: String, with replacement: String, in source: String) -> String {
        let chars = Array(source)
        let count = chars.count
        var output = ""
        var i = 0
        while i < count {
            if chars[i].isLetter || chars[i] == "_" {
                let start = i
                while i < count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let word = String(chars[start..<i])
                output.append(word == identifier ? replacement : word)
            } else {
                output.append(chars[i])
                i += 1
            }
        }
        return output
    }

    private static func evaluateSimpleBinaryArithmetic(in expr: String) -> String? {
        let parts = expr.split(separator: " ").map(String.init)
        guard parts.count == 3, let lhs = Int(parts[0]), let rhs = Int(parts[2]) else {
            return nil
        }
        switch parts[1] {
        case "+": return String(lhs + rhs)
        case "-": return String(lhs - rhs)
        case "*": return String(lhs * rhs)
        default: return nil
        }
    }

    private static func reduceOneParenthesizedArithmetic(in expr: String) -> String? {
        let chars = Array(expr)
        var i = 0
        while i < chars.count {
            if chars[i] == "(" {
                var j = i + 1
                while j < chars.count && chars[j] != ")" && chars[j] != "(" {
                    j += 1
                }
                if j < chars.count && chars[j] == ")" {
                    let inner = String(chars[(i + 1)..<j]).trimmingCharacters(in: .whitespaces)
                    if let evaluated = evaluateSimpleBinaryArithmetic(in: inner) {
                        let prefix = String(chars[0..<i])
                        let suffix = String(chars[(j + 1)...])
                        return prefix + evaluated + suffix
                    }
                }
            }
            i += 1
        }
        return nil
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
    let predictionOptions: [PreparedPredictionOption]

    // Pre-highlighted AttributedStrings for 柔白 and 墨夜 wells (zero work in `body`)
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
        outgoingDiff: RedexContractumDiff?,
        predictionOptions: [PreparedPredictionOption]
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
        self.predictionOptions = predictionOptions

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

        let syntax = ReductionSyntaxColors.resolved(isDark: isDark)
        let defaultColor = syntax.ink
        let keywordColor = syntax.keyword
        let constructorColor = syntax.typeName
        let literalColor = syntax.literal
        let operatorColor = syntax.operator
        let punctuationColor = syntax.comment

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
                segment.foregroundColor = literalColor
                result.append(segment)
                continue
            }

            if ch.isNumber {
                let start = i
                while i < count && (chars[i].isNumber || chars[i] == ".") { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = literalColor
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
                    segment.inlinePresentationIntent = .stronglyEmphasized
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

// MARK: - Tier 1: Hero Equational Stage (Clean Architectural Recessed Tonal Plate)

private struct ReductionHeroStage: View, Equatable {
    let variantId: String
    let step: PreparedReductionStep
    let previousStep: PreparedReductionStep?
    let stepDirection: Int
    let compact: Bool
    let hideContractumSpoiler: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.step == rhs.step
            && lhs.previousStep?.index == rhs.previousStep?.index
            && lhs.stepDirection == rhs.stepDirection
            && lhs.compact == rhs.compact
            && lhs.hideContractumSpoiler == rhs.hideContractumSpoiler
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    /// Calibrated studio monospace progression: `19pt -> 21pt -> 24pt` (compact: `15pt -> 16.5pt -> 19pt`).
    private var expressionPointSize: CGFloat {
        if compact {
            switch fontScale {
            case .compact: return 15.0
            case .standard: return 16.5
            case .large: return 19.0
            }
        } else {
            switch fontScale {
            case .compact: return 19.0
            case .standard: return 21.0
            case .large: return 24.0
            }
        }
    }

    private var expressionFont: Font {
        .system(size: expressionPointSize, weight: .regular, design: .monospaced)
    }

    private var redexFont: Font {
        .system(size: expressionPointSize, weight: .semibold, design: .monospaced)
    }

    var body: some View {
        let style = step.presentation
        let redexAccent = style.redexColor(in: palette)
        let ruleAccent = style.accentColor(in: palette)
        let stageRailColor: Color = {
            if step.isFinalStep { return palette.jade }
            if style.badgeTone == .warn { return palette.vermilion }
            return palette.accent.opacity(palette.isDark ? 0.68 : 0.56)
        }()
        let cornerRadius = EditorialMetrics.plateCornerRadius + 4

        VStack(alignment: .leading, spacing: 0) {
            // Subtle previous-step equational continuity line
            if let prev = previousStep {
                HStack(spacing: 8) {
                    Text("=")
                        .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.codeMuted)
                        .accessibilityHidden(true)

                    Text(prev.fullExpression)
                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                        .foregroundStyle(palette.codeMuted)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)
                }
                .id("\(variantId)-prev-\(prev.index)")
                .transition(.opacity)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                    value: prev.index
                )
                .padding(.horizontal, compact ? 16 : 24)
                .padding(.top, compact ? 14 : 20)
                .padding(.bottom, 2)
                .accessibilityLabel("上一步表达式：\(prev.fullExpression)")
            }

            // Hero active expression (crisp monospace, directional step morph, auto-centering on active redex)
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
                                .padding(.horizontal, compact ? 7 : 9)
                                .padding(.vertical, compact ? 3.5 : 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(redexAccent.opacity(palette.isDark ? 0.18 : 0.10))
                                )
                                .overlay(alignment: .bottom) {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(redexAccent)
                                        .frame(height: 2.25)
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
                    .textSelection(.enabled)
                    .studioDirectionalSlide(
                        "\(variantId)-step-\(step.index)",
                        direction: stepDirection,
                        distance: 14,
                        animation: EditorialMotion.heroMorph
                    )
                    .padding(.horizontal, compact ? 16 : 24)
                    .padding(.top, previousStep == nil ? (compact ? 24 : 36) : (compact ? 14 : 22))
                    .padding(.bottom, compact ? 24 : 36)
                }
                .frame(maxWidth: .infinity, minHeight: compact ? 76 : 114, alignment: .leading)
                .onChange(of: step.index) { _, _ in
                    guard !step.redex.isEmpty else { return }
                    if reduceMotion {
                        proxy.scrollTo("activeRedexAnchor", anchor: .center)
                    } else {
                        withAnimation(EditorialMotion.heroMorph) {
                            proxy.scrollTo("activeRedexAnchor", anchor: .center)
                        }
                    }
                }
            }

            HairlineDivider()

            // Unmistakable single-line transformation bar (`redex  ⟹  contractum` or `redex  ⟹  ?` in Predict mode)
            HStack(alignment: .center, spacing: 14) {
                Group {
                    if hideContractumSpoiler {
                        let redexPreview = step.outgoingDiff?.fromRedex ?? step.redex
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .center, spacing: 9) {
                                Text(redexPreview)
                                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(redexAccent)
                                    .fixedSize(horizontal: true, vertical: false)

                                Text("⟹")
                                    .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.codeMuted)
                                    .accessibilityHidden(true)

                                HStack(spacing: 4) {
                                    Text("?")
                                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                                    Text("待预测")
                                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                }
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 2.5)
                                .background(palette.accentTint, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.6)
                                )
                                .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("预测挑战：\(redexPreview) 将归约为什么？")
                    } else if let outgoing = step.outgoingDiff {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .firstTextBaseline, spacing: 9) {
                                Text(outgoing.fromRedex)
                                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(redexAccent)
                                    .fixedSize(horizontal: true, vertical: false)

                                Text("⟹")
                                    .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.codeMuted)
                                    .accessibilityHidden(true)

                                Text(outgoing.toContractum)
                                    .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)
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
                                .foregroundStyle(palette.jade)
                                .accessibilityHidden(true)
                            Text("已达范式 · 无可继续归约子项")
                                .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.jade)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .studioDirectionalSlide(
                    "\(variantId)-diff-\(step.index)-\(hideContractumSpoiler)",
                    direction: stepDirection,
                    distance: 10,
                    animation: EditorialMotion.heroMorph
                )

                // Disciplined 2+1 semantic rule kind indicator (neutral slate for structural rules)
                HStack(spacing: 5) {
                    Circle()
                        .fill(hideContractumSpoiler ? palette.accent : ruleAccent)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                    Text(hideContractumSpoiler ? "主动预测" : style.semanticBadgeTitle)
                        .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(hideContractumSpoiler ? palette.accent : ruleAccent)
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(hideContractumSpoiler ? palette.accentTint : style.tintColor(in: palette))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, compact ? 16 : 24)
            .padding(.vertical, compact ? 11 : 14)
            .background(palette.codeHeader.opacity(palette.isDark ? 0.52 : 0.65))
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            // Refined 2.5pt semantic vertical left rail (zero circular rings or distracting target graphics)
            Rectangle()
                .fill(stageRailColor)
                .frame(width: 2.5)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                    value: step.index
                )
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                )
        )
        .draggable(step.fullExpression)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Tier 1.5: Brilliant.org Active Prediction Deck ("Play First, Predict, Then Explain")

private struct ReductionPredictionDeck: View, Equatable {
    let variantId: String
    let step: PreparedReductionStep
    let totalPredictableSteps: Int
    let wrongOptionIds: Set<String>
    let shakeTriggerByOptionId: [String: Int]
    let activeMisconceptionHint: String?
    let isSolved: Bool
    let isAlreadyMastered: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let legibilityWeight: LegibilityWeight?
    let onPickOption: (PreparedPredictionOption) -> Void
    let onAdvanceNext: () -> Void

    private static let optionLabels = ["A", "B", "C"]

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.step == rhs.step
            && lhs.totalPredictableSteps == rhs.totalPredictableSteps
            && lhs.wrongOptionIds == rhs.wrongOptionIds
            && lhs.shakeTriggerByOptionId == rhs.shakeTriggerByOptionId
            && lhs.activeMisconceptionHint == rhs.activeMisconceptionHint
            && lhs.isSolved == rhs.isSolved
            && lhs.isAlreadyMastered == rhs.isAlreadyMastered
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Crisp Brilliant prompt header
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: isSolved ? "checkmark.seal.fill" : "sparkles")
                        .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                        .foregroundStyle(isSolved ? palette.jade : palette.accent)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce.byLayer, value: isSolved)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)

                    Text("下一步会规约为什么？")
                        .font(EditorialFonts.scaled(
                            16,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                }

                Spacer(minLength: 8)

                if isAlreadyMastered || isSolved {
                    EditorialBadge("已预测掌握", tone: .verified, systemImage: "checkmark.circle.fill")
                } else {
                    EditorialBadge("+15 XP", tone: .neutral, systemImage: "sparkles")
                }
            }

            // 3 Deterministic, Tactile Candidate Expression Cards (100% Touch-First — Zero Keycaps)
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(step.predictionOptions.enumerated()), id: \.element.id) { idx, option in
                    let isWrong = wrongOptionIds.contains(option.id)
                    let isCorrectRevealed = isSolved && option.isCorrect
                    let shakeTrigger = shakeTriggerByOptionId[option.id] ?? 0
                    let badgeText = Self.optionLabels[safe: idx] ?? "\(idx + 1)"

                    let fillSurface: Color = {
                        if isCorrectRevealed { return palette.jadeTint }
                        if isWrong { return palette.vermilionTint }
                        return palette.folio
                    }()

                    let borderColor: Color = {
                        if isCorrectRevealed { return palette.jade.opacity(0.70) }
                        if isWrong { return palette.vermilion.opacity(0.60) }
                        return palette.isHighContrast ? palette.structuralRule : palette.hairline
                    }()

                    let badgeBg: Color = {
                        if isCorrectRevealed { return palette.jade }
                        if isWrong { return palette.vermilion }
                        return palette.linen
                    }()

                    let badgeFg: Color = (isCorrectRevealed || isWrong) ? palette.accentForeground : palette.secondaryInk

                    Button {
                        onPickOption(option)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Group {
                                if isCorrectRevealed {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .bold))
                                } else if isWrong {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 11.5, weight: .bold))
                                } else {
                                    Text(badgeText)
                                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                }
                            }
                            .foregroundStyle(badgeFg)
                            .frame(width: max(26, round(26 * fontScale.scaleMultiplier)), height: max(26, round(26 * fontScale.scaleMultiplier)))
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(badgeBg)
                            )
                            .accessibilityHidden(true)

                            Text(option.attributed(isDark: palette.isDark))
                                .font(EditorialFonts.scaledCode(14.5, weight: isCorrectRevealed ? .semibold : .regular, scale: fontScale))
                                .lineSpacing(4 * fontScale.codeScaleMultiplier)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            if isCorrectRevealed {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(EditorialFonts.scaled(18, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)
                                    .symbolEffect(.bounce.byLayer, value: isCorrectRevealed)
                                    .symbolEffectsRemoved(reduceMotion)
                                    .transition(.scale(scale: 0.65).combined(with: .opacity))
                                    .accessibilityHidden(true)
                            } else if isWrong {
                                Text("再想想")
                                    .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.vermilion)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .transition(.opacity)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(minHeight: 52, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(fillSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(
                                    borderColor,
                                    lineWidth: (isCorrectRevealed || isWrong || palette.isHighContrast) ? 1.25 : 0.6
                                )
                        )
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: isCorrectRevealed
                        )
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: isWrong
                        )
                    }
                    .buttonStyle(ReductionPredictionCardButtonStyle())
                    .disabled(isSolved)
                    .opacity(isSolved && !isCorrectRevealed ? 0.52 : 1.0)
                    .editorialShake(trigger: shakeTrigger, amplitude: 7)
                    .accessibilityLabel("候选项 \(badgeText)：\(option.expression)")
                    .accessibilityValue(isCorrectRevealed ? "预测正确" : (isWrong ? "暂不匹配，可重新选择" : "轻点预测"))
                }
            }
            .studioArchitecturalSettle("\(variantId)-predict-\(step.index)", offsetY: 6, animation: EditorialMotion.heroMorph)

            // Socratic Constructive Hint (revealed smoothly on wrong guess — encouraging, non-punitive!)
            EditorialFluidReveal(isExpanded: !wrongOptionIds.isEmpty && !isSolved) {
                HStack(alignment: .top, spacing: 0) {
                    Rectangle()
                        .fill(palette.accent)
                        .frame(width: 3)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Image(systemName: "lightbulb.max.fill")
                                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                                .accessibilityHidden(true)
                            Text("苏格拉底提示")
                                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                        }

                        Text("提示：当前触发「\(step.rule)」— 思考按需惰性求值会先替换哪一部分")
                            .font(EditorialFonts.scaled(14, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .lineSpacing(4 * fontScale.scaleMultiplier)
                            .fixedSize(horizontal: false, vertical: true)

                        if let cue = activeMisconceptionHint, !cue.isEmpty {
                            Text(cue)
                                .font(EditorialFonts.scaledFootnote(fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(4 * fontScale.scaleMultiplier)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(palette.accentTint)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            // Celebratory Jade Bar on Correct Guess (with instant CTA + automatic smooth advance)
            EditorialFluidReveal(isExpanded: isSolved) {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(EditorialFonts.scaled(18, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.jade)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("预测准确 · 触发「\(step.rule)」")
                            .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.jade)
                            .lineLimit(2)

                        Text("正在推进至第 \(step.index + 2) 步，或轻点右侧立即继续")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    Button {
                        onAdvanceNext()
                    } label: {
                        HStack(spacing: 4) {
                            Text("下一步")
                            Image(systemName: "arrow.right")
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    .fixedSize()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.jadeTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(palette.jade.opacity(0.45), lineWidth: 1)
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 2, style: .continuous)
                .fill(palette.folio.opacity(palette.isDark ? 0.65 : 0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 2, style: .continuous)
                .strokeBorder(
                    isSolved ? palette.jade.opacity(0.45) : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                    lineWidth: isSolved || palette.isHighContrast ? 1.25 : 0.5
                )
        )
    }
}

private struct ReductionPredictCompletionBanner: View {
    let variant: PreparedReductionVariant
    let totalVariants: Int
    let currentVariantIndex: Int
    let predictedIndices: Set<Int>
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onReplay: () -> Void
    let onNextVariant: (() -> Void)?

    var body: some View {
        let totalPredictable = max(variant.steps.count - 1, 1)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(EditorialFonts.scaled(20, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("已推演至最终范式")
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)
                    Text("本变体已预测掌握 \(predictedIndices.count) / \(totalPredictable) 步")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer(minLength: 8)
            }

            EditorialSegmentedProgressTrack(
                total: totalPredictable,
                completedIndices: predictedIndices,
                activeIndex: nil,
                compact: false
            )

            HStack(spacing: 10) {
                Button {
                    onReplay()
                } label: {
                    Label("再挑战一次", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                if let onNextVariant, totalVariants > 1 {
                    Button {
                        onNextVariant()
                    } label: {
                        HStack(spacing: 5) {
                            Text("切换对比变体 (\(currentVariantIndex + 1)/\(totalVariants))")
                            Image(systemName: "arrow.right")
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                }

                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.jadeTint, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.jade.opacity(0.45), lineWidth: 1)
        )
    }
}

// MARK: - Tier 2A: GPU-Scaled Progress Scrubber (Zero GeometryReader)

private struct ReductionProgressScrubber: View, Equatable {
    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let predictedIndices: Set<Int>
    let hideRuleSpoiler: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onJump: (Int) -> Void
    let onScrub: (Int) -> Void

    @State private var trackWidth: CGFloat = 1
    @State private var lastScrubbedIndex: Int = -1
    @Namespace private var scrubberNamespace

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.currentIndex == rhs.currentIndex
            && lhs.predictedIndices == rhs.predictedIndices
            && lhs.hideRuleSpoiler == rhs.hideRuleSpoiler
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.steps.count == rhs.steps.count
    }

    private var isAtLastStep: Bool {
        steps.isEmpty || currentIndex >= steps.count - 1
    }

    var body: some View {
        let count = max(steps.count, 1)

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                ForEach(steps) { step in
                    let isCurrent = step.index == currentIndex
                    let isCompleted = step.index < currentIndex
                    let isPredicted = predictedIndices.contains(step.index)
                    let barColor: Color = {
                        if isCurrent {
                            if step.isFinalStep || isPredicted { return palette.jade }
                            return palette.accent
                        }
                        if isPredicted {
                            return palette.jade.opacity(palette.isDark ? 0.72 : 0.62)
                        }
                        if isCompleted {
                            return palette.accent.opacity(0.46)
                        }
                        return palette.linen
                    }()

                    ZStack {
                        Capsule()
                            .fill(barColor)
                            .frame(maxWidth: .infinity)
                            .frame(height: 6)
                            .scaleEffect(x: 1.0, y: isCurrent ? 1.18 : 0.72, anchor: .center)

                        if isCurrent {
                            Capsule()
                                .strokeBorder(barColor.opacity(0.35), lineWidth: 1.5)
                                .frame(maxWidth: .infinity)
                                .frame(height: 11)
                                .matchedGeometryEffect(id: "scrubberActivePulse", in: scrubberNamespace)
                        }
                    }
                    .frame(height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onJump(step.index)
                        }
                        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
                        .accessibilityLabel(
                            hideRuleSpoiler && step.index >= currentIndex
                                ? "跳转至第 \(step.index + 1) 步"
                                : "跳转至第 \(step.index + 1) 步：\(step.rule)"
                        )
                }
            }
            .animation(EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion), value: currentIndex)
            .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: predictedIndices)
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
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    if currentIndex < count - 1 { onJump(currentIndex + 1) }
                case .decrement:
                    if currentIndex > 0 { onJump(currentIndex - 1) }
                @unknown default:
                    break
                }
            }

            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 4) {
                    Text("步骤")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.mutedInk)
                    Text("\(currentIndex + 1) / \(count)")
                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isAtLastStep ? palette.verified : palette.ink)
                        .contentTransition(.numericText())
                        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: currentIndex)
                }
                .accessibilityLabel("当前第 \(currentIndex + 1) 步，共 \(count) 步")

                Spacer(minLength: 8)

                if isAtLastStep {
                    Label {
                        Text("已达范式")
                    } icon: {
                        Image(systemName: "checkmark.seal.fill")
                            .symbolEffect(.bounce.byLayer, value: isAtLastStep)
                            .symbolEffectsRemoved(reduceMotion)
                    }
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.jade)
                    .lineLimit(1)
                } else if hideRuleSpoiler {
                    Text("已预测掌握 \(predictedIndices.count) / \(max(count - 1, 1)) 步")
                        .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                        .foregroundStyle(predictedIndices.isEmpty ? palette.mutedInk : palette.jade)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: predictedIndices.count
                        )
                        .lineLimit(1)
                } else if let currentStep = steps[safe: currentIndex] {
                    Text(currentStep.rule)
                        .font(EditorialFonts.scaledFootnote(fontScale))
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
    let isPredictMode: Bool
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

    @State private var resetBounceCount: Int = 0

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isAtFirstStep == rhs.isAtFirstStep
            && lhs.isAtLastStep == rhs.isAtLastStep
            && lhs.isAutoPlaying == rhs.isAutoPlaying
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.playbackSpeed == rhs.playbackSpeed
            && lhs.compact == rhs.compact
            && lhs.showButtonTitles == rhs.showButtonTitles
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        HStack(spacing: compact ? 8 : 10) {
            // Reset
            Button {
                resetBounceCount &+= 1
                onReset()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.subheadline.weight(.medium))
                    .symbolEffect(.bounce, value: resetBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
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
                        .accessibilityHidden(true)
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

            if !isPredictMode {
                // Prominent Play / Pause (Observe mode only — never spoils predictions!)
                Button(action: onTogglePlay) {
                    HStack(spacing: 6) {
                        Image(systemName: isAutoPlaying ? "pause.fill" : "play.fill")
                            .font(.caption.weight(.semibold))
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isAutoPlaying)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text(isAutoPlaying ? "暂停" : "自动演进")
                            .contentTransition(.opacity)
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                                value: isAutoPlaying
                            )
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: compact))
                .fixedSize()
                .accessibilityLabel(isAutoPlaying ? "暂停自动演进" : "开始自动演进")
            }

            // Next / Skip
            Button(action: onNext) {
                HStack(spacing: 5) {
                    if showButtonTitles {
                        Text(isPredictMode ? "跳过本步" : "下一步")
                            .lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .fixedSize()
            .disabled(isAtLastStep)
            .opacity(isAtLastStep ? 0.42 : 1.0)
            .accessibilityLabel(isPredictMode ? "跳过本步直接查看下一步" : "下一步")

            Spacer(minLength: 8)

            if !isPredictMode {
                // Compact native Speed Menu (>= 44pt touch target, aligned with transport controls)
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
                            .symbolEffect(.bounce, value: playbackSpeed)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text(playbackSpeed.label)
                            .font(EditorialFonts.monoNumeral)
                            .fontWeight(.semibold)
                            .contentTransition(.numericText())
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                value: playbackSpeed
                            )
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
                    .background(palette.folio, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .fixedSize(horizontal: true, vertical: false)
                    .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("演进倍速：\(playbackSpeed.label)")
            }
        }
    }
}

// MARK: - Tier 3A: Structured Current Step Insight Panel (Equatable Isolated)

private struct ReductionStepInsightPanel: View, Equatable {
    let step: PreparedReductionStep
    let variantSummary: String
    let compact: Bool
    let hideSpoiler: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.variantSummary == rhs.variantSummary
            && lhs.compact == rhs.compact
            && lhs.hideSpoiler == rhs.hideSpoiler
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        let style = step.presentation

        VStack(alignment: .leading, spacing: 14) {
            if hideSpoiler {
                // Spoiler-free active learning state ("Play First, Predict, Then Explain")
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "eye.slash")
                            .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                        Text("先预测，后揭晓解析")
                            .font(EditorialFonts.scaled(
                                15.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ))
                            .foregroundStyle(palette.ink)
                    }

                    Text("在上方选出你认为的下一步规约结果后，这里会自动展开当前步的精确规则与堆状态（Thunk / WHNF / 共享）说明。")
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(5 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(compact ? 14 : 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .fill(palette.folio)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
                )
            } else {
                // Current step insight plate (calm tonal surface — textbook-grade clarity)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 8) {
                        Circle()
                            .fill(style.accentColor(in: palette))
                            .frame(width: 6.5, height: 6.5)
                            .accessibilityHidden(true)

                        EditorialInlineText(
                            step.rule,
                            font: EditorialFonts.scaled(
                                16.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ),
                            color: palette.ink,
                            codePointSize: 14,
                            lineSpacing: 2,
                            lineLimit: 2,
                            showCodeBackground: false
                        )

                        Spacer(minLength: 6)

                        EditorialBadge(style.semanticBadgeTitle, tone: style.badgeTone)
                    }

                    EditorialInlineText(
                        step.explanation,
                        font: EditorialFonts.bodyProse,
                        color: palette.secondaryInk,
                        codePointSize: 14.5,
                        lineSpacing: 6.5
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    if let heapNote = step.trimmedHeapNote {
                        let accent = style.accentColor(in: palette)
                        let tint = style.tintColor(in: palette)

                        HStack(alignment: .top, spacing: 0) {
                            Rectangle()
                                .fill(accent)
                                .frame(width: 2.5)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 5) {
                                    Image(systemName: "memorychip")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(accent)
                                        .accessibilityHidden(true)
                                    Text("堆与求值状态")
                                        .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(accent)
                                }

                                EditorialInlineText(
                                    heapNote,
                                    font: EditorialFonts.scaledCode(13, scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: 13,
                                    lineSpacing: 4,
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
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("堆与求值状态：\(heapNote)")
                    }
                }
                .studioArchitecturalSettle("\(step.index)-\(hideSpoiler)", offsetY: 5, animation: EditorialMotion.heroMorph)
                .padding(compact ? 14 : 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .fill(palette.folio)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
                )
            }

            // Calm variant focus summary below (studio mode only)
            if !compact && !variantSummary.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("观察要点")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ledgerHighlightNamespace

    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let isPredictMode: Bool
    let revealedMaxIndex: Int
    let predictedIndices: Set<Int>
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelectStep: (Int) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.currentIndex == rhs.currentIndex
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.revealedMaxIndex == rhs.revealedMaxIndex
            && lhs.predictedIndices == rhs.predictedIndices
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.steps == rhs.steps
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("等式推导记录")
                    .font(EditorialFonts.scaled(
                        16.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Text(isPredictMode ? "共 \(steps.count) 步 · 预测后逐步解锁" : "共 \(steps.count) 步 · 轻点直达")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, 4)

            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(steps) { step in
                    let isMasked = isPredictMode && step.index > revealedMaxIndex && !predictedIndices.contains(step.index)
                    let isPredicted = predictedIndices.contains(step.index)

                    ReductionLedgerRow(
                        step: step,
                        isCurrent: step.index == currentIndex,
                        isVisited: step.index < currentIndex,
                        isMasked: isMasked,
                        isPredicted: isPredicted,
                        palette: palette,
                        fontScale: fontScale,
                        reduceMotion: reduceMotion,
                        highlightNamespace: ledgerHighlightNamespace,
                        onSelect: { onSelectStep(step.index) }
                    )
                    .equatable()
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: currentIndex
            )
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }
}

private struct ReductionLedgerRow: View, Equatable {
    let step: PreparedReductionStep
    let isCurrent: Bool
    let isVisited: Bool
    let isMasked: Bool
    let isPredicted: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let highlightNamespace: Namespace.ID
    let onSelect: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.isCurrent == rhs.isCurrent
            && lhs.isVisited == rhs.isVisited
            && lhs.isMasked == rhs.isMasked
            && lhs.isPredicted == rhs.isPredicted
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        let style = step.presentation
        let indicatorColor = (step.isFinalStep || isPredicted) ? palette.verified : palette.accent

        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                // Crisp 3pt active indicator rail gliding smoothly across steps
                ZStack {
                    if isCurrent {
                        Capsule()
                            .fill(indicatorColor)
                            .matchedGeometryEffect(id: "reductionLedgerActiveRail", in: highlightNamespace)
                    }
                }
                .frame(width: 3, height: 22)
                .padding(.top, 1)
                .accessibilityHidden(true)

                Text(step.stepNumberLabel)
                    .font(EditorialFonts.scaledCode(12.5, weight: isCurrent ? .semibold : .regular, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isCurrent ? indicatorColor : (isVisited ? palette.secondaryInk : palette.mutedInk))
                    .frame(width: max(22, fontScale.scaledCodePoints(22)), alignment: .leading)
                    .padding(.top, 1)

                if isMasked {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                        Text("完成前置预测后解锁此步")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
                    .transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: 3.5) {
                        composedExpressionText
                            .font(EditorialFonts.scaledCode(13, scale: fontScale))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("\(style.semanticBadgeTitle) · \(step.rule)")
                            .font(EditorialFonts.scaled(11.5, scale: fontScale))
                            .foregroundStyle(isCurrent ? palette.secondaryInk : palette.mutedInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 4)))

                    if isPredicted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.jade)
                            .symbolEffect(.bounce.byLayer, value: isPredicted)
                            .symbolEffectsRemoved(reduceMotion)
                            .padding(.top, 2)
                            .accessibilityLabel("已预测掌握")
                    }
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: isMasked
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background {
                if isCurrent {
                    RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                        .fill(palette.accentTint)
                        .matchedGeometryEffect(id: "reductionLedgerActiveFill", in: highlightNamespace)
                }
            }
        }
        .buttonStyle(ReductionLedgerRowButtonStyle(isCurrent: isCurrent))
        .disabled(isMasked)
        .opacity(isMasked ? 0.65 : 1.0)
        .accessibilityLabel(
            isMasked
                ? "第 \(step.index + 1) 步，尚未解锁"
                : "第 \(step.index + 1) 步，\(step.rule)，表达式 \(step.fullExpression)"
        )
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
    }

    private var composedExpressionText: Text {
        let baseColor = isCurrent ? palette.ink : palette.secondaryInk
        let highlightColor: Color = {
            if step.isFinalStep { return palette.jade }
            if isCurrent { return palette.vermilion }
            return palette.ink
        }()
        return Text(step.before).foregroundStyle(baseColor)
            + Text(step.redex).foregroundStyle(highlightColor).bold()
            + Text(step.after).foregroundStyle(baseColor)
    }
}

// MARK: - Rule Kind Semantic Presentation (Strict 2+1 Studio Palette)

private struct RuleKindPresentation: Equatable {
    let semanticBadgeTitle: String
    let badgeTone: EditorialBadgeTone
    let systemImage: String
    private let normalizedKind: String
    private let isFinalStep: Bool

    init(kind: String, isFinalStep: Bool) {
        self.normalizedKind = kind.lowercased()
        self.isFinalStep = isFinalStep

        // Final Normal Form strictly uses Muted Sage (.verified)
        if isFinalStep && (self.normalizedKind == "normal" || self.normalizedKind == "nf" || self.normalizedKind == "share") {
            self.semanticBadgeTitle = "已达范式"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"
            return
        }

        switch self.normalizedKind {
        // Muted Rose-Terracotta strictly for Thunk / space-leak allocation warnings
        case "thunk":
            self.semanticBadgeTitle = "Thunk 挂起"
            self.badgeTone = .warn
            self.systemImage = "tray.full"

        // Signature Indigo strictly for key algebraic & strictness rules
        case "whnf", "strict":
            self.semanticBadgeTitle = "弱头范式"
            self.badgeTone = .accent
            self.systemImage = "bolt.fill"
        case "shortcircuit":
            self.semanticBadgeTitle = "短路求值"
            self.badgeTone = .accent
            self.systemImage = "scissors"
        case "law":
            self.semanticBadgeTitle = "代数定律"
            self.badgeTone = .accent
            self.systemImage = "equal.circle"

        // Calm Neutral Ink/Slate for standard structural reduction steps
        case "share":
            self.semanticBadgeTitle = "共享覆写"
            self.badgeTone = .neutral
            self.systemImage = "arrow.triangle.merge"
        case "beta":
            self.semanticBadgeTitle = "β-归约"
            self.badgeTone = .neutral
            self.systemImage = "function"
        case "eta":
            self.semanticBadgeTitle = "η-归约"
            self.badgeTone = .neutral
            self.systemImage = "equal"
        case "pattern":
            self.semanticBadgeTitle = "模式匹配"
            self.badgeTone = .neutral
            self.systemImage = "square.grid.2x2"
        case "desugar":
            self.semanticBadgeTitle = "语法去糖"
            self.badgeTone = .neutral
            self.systemImage = "wand.and.stars"
        case "fix", "corecursion":
            self.semanticBadgeTitle = "不动点展开"
            self.badgeTone = .neutral
            self.systemImage = "infinity"

        // Muted Sage strictly for Normal Form
        case "normal", "nf":
            self.semanticBadgeTitle = "已达范式"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"

        default:
            self.semanticBadgeTitle = isFinalStep ? "已达范式" : "等式归约"
            self.badgeTone = isFinalStep ? .verified : .neutral
            self.systemImage = isFinalStep ? "checkmark.seal" : "arrow.right.circle"
        }
    }

    /// Strict 2+1 redex underline color: Muted Rose-Terracotta for active redex, Muted Sage for Normal Form.
    func redexColor(in palette: EditorialPalette) -> Color {
        isFinalStep ? palette.jade : palette.vermilion
    }

    /// Strict 2+1 semantic rule color: Neutral slate for structural rules, Indigo for algebraic focus,
    /// Rose-Terracotta for thunk allocation warnings, and Sage for Normal Form.
    func accentColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn, .fault: return palette.vermilion
        case .verified: return palette.jade
        case .accent: return palette.accent
        case .neutral: return palette.secondaryInk
        }
    }

    func tintColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn, .fault: return palette.vermilionTint
        case .verified: return palette.jadeTint
        case .accent: return palette.accentTint
        case .neutral: return palette.linen
        }
    }
}

// MARK: - Layout-Stable Tactile Button Styles (>= 44pt Touch Targets, Zero Jitter)

private struct ReductionQuietPillButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.linen : palette.folio)
            )
            .overlay(
                Capsule()
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

private struct ReductionPredictionCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.978 : 1.0))
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

private struct ReductionLedgerRowButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isCurrent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? (isCurrent ? palette.accentTint.opacity(0.65) : palette.linen) : Color.clear)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.985 : 1.0))
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
            .hoverEffect(.highlight)
            .animation(EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

// MARK: - Safe Collection Subscript Helper

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
