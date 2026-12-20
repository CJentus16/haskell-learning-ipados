import SwiftUI
import UIKit

// MARK: - Equational Reduction Stepper View

/// High-performance interactive step-by-step equational reduction player for Haskell
/// Call-by-Need evaluation, fold comparison, Monad desugaring, and lazy stream sharing.
///
/// Performance architecture:
/// - Precomputes tokenized syntax highlights, redex-to-contractum diffs, and semantic rule
///   metadata ONCE per scenario load (never inside `body`).
/// - Isolates interactive controls, progress scrubber, obsidian expression well, rule card,
///   and lazy step timeline into `Equatable` subviews to eliminate cascading invalidations.
/// - Zero global `AppStateStore` dependency, zero `ViewThatFits` double-measurement passes,
///   zero runtime hex-string parsing in `body`, and strict auto-play task cancellation.
public struct ReductionStepperView: View {
    public let scenario: ReductionScenario
    public var compact: Bool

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
    @State private var showAllSteps: Bool = false
    @State private var autoPlayTask: Task<Void, Never>? = nil

    public init(scenario: ReductionScenario, compact: Bool = false) {
        self.scenario = scenario
        self.compact = compact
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
        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 12 : 16) {
            if let variant = activeVariant, let step = activeStep {
                ReductionStepperHeader(
                    num: prepared.num,
                    title: compact ? prepared.shortTitle : prepared.title,
                    stepIndex: safeStepIndex,
                    stepCount: steps.count,
                    compact: compact,
                    palette: palette,
                    legibilityWeight: legibilityWeight
                )
                .equatable()

                if prepared.variants.count > 1 {
                    ReductionVariantStrip(
                        variants: prepared.variants,
                        selectedIndex: safeVariantIndex,
                        compact: compact,
                        palette: palette,
                        reduceMotion: reduceMotion,
                        onSelect: selectVariant
                    )
                    .equatable()
                }

                if !variant.summary.isEmpty {
                    Text(variant.summary)
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }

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

                ReductionExpressionWell(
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

                ReductionRuleCard(
                    step: step,
                    palette: palette,
                    legibilityWeight: legibilityWeight,
                    reduceMotion: reduceMotion
                )
                .equatable()

                ReductionTransportBar(
                    isAtFirstStep: safeStepIndex == 0,
                    isAtLastStep: steps.isEmpty || safeStepIndex >= steps.count - 1,
                    isAutoPlaying: isAutoPlaying,
                    playbackSpeed: playbackSpeed,
                    compact: compact,
                    isRegularWidth: horizontalSizeClass == .regular,
                    palette: palette,
                    reduceMotion: reduceMotion,
                    onReset: resetSteps,
                    onPrevious: stepBackward,
                    onTogglePlay: toggleAutoPlay,
                    onNext: stepForward,
                    onCycleSpeed: cyclePlaybackSpeed
                )
                .equatable()

                if !compact {
                    ReductionAllStepsDrawer(
                        steps: steps,
                        currentIndex: safeStepIndex,
                        isExpanded: showAllSteps,
                        palette: palette,
                        legibilityWeight: legibilityWeight,
                        onToggleExpand: toggleAllSteps,
                        onSelectStep: { idx in
                            jumpToStep(idx, fromScrub: false)
                        }
                    )
                    .equatable()
                }
            } else {
                emptyScenarioPlaceholder
            }
        }
        .padding(compact ? 14 : 20)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 4, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius + 4, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.5 : 1)
        )
        .onChange(of: scenario) { _, newScenario in
            stopAutoPlay()
            prepared = PreparedReductionScenario(scenario: newScenario)
            selectedVariantIndex = 0
            currentStepIndex = 0
            stepDirection = 1
            showAllSteps = false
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
        guard index != safeVariantIndex else { return }
        stopAutoPlay()
        stepDirection = 1
        if reduceMotion {
            selectedVariantIndex = index
            currentStepIndex = 0
        } else {
            withAnimation(stepAnimation) {
                selectedVariantIndex = index
                currentStepIndex = 0
            }
        }
    }

    private func jumpToStep(_ index: Int, fromScrub: Bool) {
        let clamped = min(max(index, 0), max(steps.count - 1, 0))
        guard clamped != safeStepIndex else { return }
        if !fromScrub {
            stopAutoPlay()
        } else if isAutoPlaying {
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

    private func toggleAllSteps() {
        if reduceMotion {
            showAllSteps.toggle()
        } else {
            withAnimation(EditorialMotion.snappy) {
                showAllSteps.toggle()
            }
        }
    }

    private func cyclePlaybackSpeed() {
        playbackSpeed = playbackSpeed.next
        if isAutoPlaying {
            // Restart timer loop cleanly with the new interval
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

private enum PlaybackSpeed: String, CaseIterable, Equatable, Sendable {
    case slow
    case normal
    case brisk

    var label: String {
        switch self {
        case .slow: return "0.75×"
        case .normal: return "1.0×"
        case .brisk: return "1.5×"
        }
    }

    var next: PlaybackSpeed {
        switch self {
        case .slow: return .normal
        case .normal: return .brisk
        case .brisk: return .slow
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

// MARK: - Static Calibrated Colors (Zero Runtime Hex Parsing)

private enum ReductionColors {
    static let darkOnAccent = Color(.sRGB, red: 0.059, green: 0.067, blue: 0.082, opacity: 1) // #0F1115
    static let lightOnAccent = Color(.sRGB, red: 0.988, green: 0.984, blue: 0.973, opacity: 1) // #FCFBF8
    static let warmAmber = Color(.sRGB, red: 0.875, green: 0.541, blue: 0.365, opacity: 1) // #DF8A5D
    static let lightWellStroke = Color(.sRGB, red: 0.102, green: 0.106, blue: 0.118, opacity: 0.20)
    static let tokenKeyword = Color(.sRGB, red: 0.678, green: 0.773, blue: 0.961, opacity: 1) // Soft Cobalt
    static let tokenConstructor = Color(.sRGB, red: 0.914, green: 0.757, blue: 0.533, opacity: 1) // Warm Parchment Gold
    static let tokenNumber = Color(.sRGB, red: 0.631, green: 0.855, blue: 0.745, opacity: 1) // Luminous Mint
    static let tokenOperator = Color(.sRGB, red: 0.455, green: 0.749, blue: 0.698, opacity: 1) // Seafoam Accent
    static let tokenPunctuation = Color(.sRGB, red: 0.620, green: 0.659, blue: 0.722, opacity: 0.85)
    static let tokenDefault = Color(.sRGB, red: 0.910, green: 0.925, blue: 0.949, opacity: 0.92)
    static let tokenContractum = Color(.sRGB, red: 0.506, green: 0.820, blue: 0.655, opacity: 1) // Crisp Sage
}

// MARK: - Precomputed Cache Models (Built Once Per Scenario)

private struct PreparedReductionScenario: Equatable {
    let scenarioId: String
    let num: String
    let title: String
    let shortTitle: String
    let variants: [PreparedReductionVariant]

    init(scenario: ReductionScenario) {
        self.scenarioId = scenario.id
        self.num = scenario.num
        self.title = scenario.title
        self.shortTitle = scenario.shortTitle
        self.variants = scenario.variants.map(PreparedReductionVariant.init(variant:))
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

    init(variant: ReductionVariant) {
        self.id = variant.id
        self.label = variant.label
        self.shortLabel = variant.shortLabel
        self.expression = variant.expression
        self.summary = variant.summary

        let rawSteps = variant.steps
        let count = rawSteps.count
        var builtSteps: [PreparedReductionStep] = []
        builtSteps.reserveCapacity(count)

        // Precompute step-to-step contractum diffs once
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

        // Precompute copyable trace text once
        var lines: [String] = ["-- \(variant.label)"]
        lines.reserveCapacity(count + 2)
        for (idx, step) in rawSteps.enumerated() {
            let prefix = idx == 0 ? "  " : "= "
            lines.append("\(prefix)\(step.fullExpression)   -- [\(idx + 1)] \(step.rule)")
        }
        self.fullTraceMarkdown = lines.joined(separator: "\n")
    }

    private static func computeDiff(from current: ReductionStep, to next: ReductionStep) -> RedexContractumDiff? {
        let fromRedex = current.redex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fromRedex.isEmpty else { return nil }

        let nextFull = next.fullExpression

        // Fast exact-envelope match: nextFull == current.before + contractum + current.after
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

        // Fallback: common prefix/suffix diff on full expressions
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

        // If full expression replaced completely (e.g. final Normal Form)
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

private enum HeapStateKind: Equatable {
    case thunkSuspended
    case whnfForcing
    case graphShared
    case shortCircuited
    case normalForm
    case note

    var shortBadge: String {
        switch self {
        case .thunkSuspended: return "THUNK 悬置"
        case .whnfForcing: return "WHNF 求值"
        case .graphShared: return "HEAP 共享"
        case .shortCircuited: return "短路丢弃"
        case .normalForm: return "NORMAL FORM"
        case .note: return "堆状态"
        }
    }

    var iconName: String {
        switch self {
        case .thunkSuspended: return "tray.full"
        case .whnfForcing: return "bolt.fill"
        case .graphShared: return "point.topleft.down.to.point.bottomright.curvepath"
        case .shortCircuited: return "scissors"
        case .normalForm: return "checkmark.seal.fill"
        case .note: return "memorychip"
        }
    }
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
    let heapStateKind: HeapStateKind?
    let incomingDiff: RedexContractumDiff?
    let outgoingDiff: RedexContractumDiff?

    // Pre-highlighted AttributedStrings for the always-dark obsidian expression well
    let beforeAttributed: AttributedString
    let afterAttributed: AttributedString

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

        if self.trimmedHeapNote != nil {
            let kind = raw.ruleKind.lowercased()
            if isFinalStep {
                self.heapStateKind = .normalForm
            } else {
                switch kind {
                case "thunk": self.heapStateKind = .thunkSuspended
                case "whnf", "strict": self.heapStateKind = .whnfForcing
                case "share": self.heapStateKind = .graphShared
                case "shortcircuit": self.heapStateKind = .shortCircuited
                default: self.heapStateKind = .note
                }
            }
        } else {
            self.heapStateKind = nil
        }

        self.beforeAttributed = HaskellExpressionHighlighter.highlight(raw.before)
        self.afterAttributed = HaskellExpressionHighlighter.highlight(raw.after)
    }
}

// MARK: - Single-Pass O(n) Haskell Expression Highlighter (No Regex)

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

    static func highlight(_ source: String) -> AttributedString {
        guard !source.isEmpty else { return AttributedString() }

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
                segment.foregroundColor = ReductionColors.tokenDefault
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
                segment.foregroundColor = ReductionColors.tokenNumber
                result.append(segment)
                continue
            }

            if ch.isNumber {
                let start = i
                while i < count && (chars[i].isNumber || chars[i] == ".") { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = ReductionColors.tokenNumber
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
                    segment.foregroundColor = ReductionColors.tokenKeyword
                } else if ch.isUppercase {
                    segment.foregroundColor = ReductionColors.tokenConstructor
                } else {
                    segment.foregroundColor = ReductionColors.tokenDefault
                }
                result.append(segment)
                continue
            }

            if operatorScalars.contains(ch) {
                let start = i
                while i < count && operatorScalars.contains(chars[i]) { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = ReductionColors.tokenOperator
                result.append(segment)
                continue
            }

            if delimiterScalars.contains(ch) {
                let start = i
                while i < count && delimiterScalars.contains(chars[i]) { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = ReductionColors.tokenPunctuation
                result.append(segment)
                continue
            }

            var segment = AttributedString(String(ch))
            segment.foregroundColor = ReductionColors.tokenDefault
            result.append(segment)
            i += 1
        }

        return result
    }
}

// MARK: - Isolated Equatable Subviews

private struct ReductionStepperHeader: View, Equatable {
    let num: String
    let title: String
    let stepIndex: Int
    let stepCount: Int
    let compact: Bool
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            HStack(spacing: 8) {
                Text(num)
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(palette.accentTint)
                    )

                Text(title)
                    .font(compact ? EditorialFonts.cardTitle : EditorialFonts.subheading)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            Text("Step \(stepIndex + 1) / \(max(stepCount, 1))")
                .font(EditorialFonts.monoNumeral)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accent)
                .contentTransition(.numericText())
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(palette.accentTint, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.65 : 0.30), lineWidth: 1)
                )
                .accessibilityLabel("当前第 \(stepIndex + 1) 步，共 \(stepCount) 步")
        }
    }
}

private struct ReductionVariantStrip: View, Equatable {
    let variants: [PreparedReductionVariant]
    let selectedIndex: Int
    let compact: Bool
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onSelect: (Int) -> Void

    @Namespace private var pillNamespace

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selectedIndex == rhs.selectedIndex
            && lhs.compact == rhs.compact
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.variants == rhs.variants
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(variants.enumerated()), id: \.element.id) { idx, item in
                    let isSelected = (idx == selectedIndex)
                    Button {
                        onSelect(idx)
                    } label: {
                        ZStack {
                            if isSelected {
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .fill(palette.accent)
                                    .matchedGeometryEffect(id: "activeVariantPill", in: pillNamespace)
                            } else {
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .fill(palette.linen)
                            }

                            Text(compact ? item.shortLabel : item.label)
                                .font(EditorialFonts.codeCaption)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .foregroundStyle(
                                    isSelected
                                        ? (palette.isDark ? ReductionColors.darkOnAccent : ReductionColors.lightOnAccent)
                                        : palette.ink
                                )
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.4 : 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 38)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("归约变体：\(item.label)")
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
                }
            }
            .padding(.vertical, 2)
        }
    }
}

private struct ReductionProgressScrubber: View, Equatable {
    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onJump: (Int) -> Void
    let onScrub: (Int) -> Void

    @State private var lastScrubbedIndex: Int = -1

    static func == (lhs: Self, rhs: Self) -> Bool {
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
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let totalWidth = max(geo.size.width, 1)
                let count = max(steps.count, 1)

                HStack(spacing: 5) {
                    ForEach(steps) { step in
                        let isCurrent = step.index == currentIndex
                        let isCompleted = step.index < currentIndex
                        let barColor: Color = isCurrent
                            ? (step.isFinalStep ? palette.verified : palette.warn)
                            : (isCompleted ? palette.accent : palette.hairline)

                        Capsule()
                            .fill(barColor)
                            .frame(maxWidth: .infinity)
                            .frame(height: 7)
                            // Pure GPU scale transform — zero vertical layout shift!
                            .scaleEffect(x: 1.0, y: isCurrent ? 1.0 : 0.62, anchor: .center)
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
                .gesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { value in
                            let ratio = min(max(value.location.x / totalWidth, 0), 0.9999)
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
            }
            .frame(height: 21)

            HStack {
                Text("起始表达式")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)

                Spacer()

                if isAtLastStep {
                    Label("已达范式 Normal Form", systemImage: "checkmark.seal.fill")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.verified)
                } else {
                    Text("点击或滑动进度轨可直达任意步骤")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
    }
}

private struct ReductionExpressionWell: View, Equatable {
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

    static func == (lhs: Self, rhs: Self) -> Bool {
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
        let offsetX: CGFloat = stepDirection >= 0 ? 12 : -12
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: offsetX)),
            removal: .opacity
        )
    }

    var body: some View {
        let redexAccent = step.presentation.redexHighlightColor(in: palette)

        VStack(alignment: .leading, spacing: 0) {
            // Top bar inside obsidian well
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(redexAccent)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)

                    Text(step.isFinalStep ? "NORMAL FORM" : "ACTIVE REDEX")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(redexAccent)
                }

                Spacer(minLength: 8)

                Button {
                    copyToPasteboard(step.fullExpression)
                } label: {
                    Label(didCopy ? "已复制" : "复制当前式", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(didCopy ? palette.codeAccent : palette.codeMuted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(didCopy ? "已复制当前表达式" : "复制当前归约表达式")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.035))

            Rectangle()
                .fill(Color.white.opacity(palette.isHighContrast ? 0.24 : 0.10))
                .frame(height: 1)

            // Previous step ghost preview for equational continuity
            if let prev = previousStep {
                HStack(spacing: 8) {
                    Text("上一步")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.codeMuted)
                        .fixedSize()

                    Image(systemName: "arrow.turn.down.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.codeMuted.opacity(0.75))
                        .accessibilityHidden(true)

                    Text(prev.fullExpression)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(palette.codeMuted.opacity(0.85))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 2)
                .accessibilityLabel("前一步表达式：\(prev.fullExpression)")
            }

            // Main Active Expression with GPU-composited step transition & precomputed syntax highlighting
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(alignment: .center, spacing: 0) {
                        if !step.before.isEmpty {
                            Text(step.beforeAttributed)
                                .font(compact ? EditorialFonts.codeInline : .system(.title3, design: .monospaced))
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        if !step.redex.isEmpty {
                            Text(step.redex)
                                .font(compact ? EditorialFonts.codeInline.weight(.semibold) : .system(.title3, design: .monospaced).weight(.semibold))
                                .foregroundStyle(ReductionColors.lightOnAccent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(redexAccent.opacity(0.26))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(redexAccent, lineWidth: palette.isHighContrast ? 2.0 : 1.5)
                                )
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 3)
                                .id("activeRedexAnchor")
                        }

                        if !step.after.isEmpty {
                            Text(step.afterAttributed)
                                .font(compact ? EditorialFonts.codeInline : .system(.title3, design: .monospaced))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .id("\(variantId)-step-\(step.index)")
                    .transition(expressionTransition)
                    .padding(.horizontal, 16)
                    .padding(.vertical, compact ? 14 : 20)
                }
                .frame(maxWidth: .infinity, minHeight: compact ? 56 : 74, alignment: .leading)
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

            // Redex -> Contractum visual preview strip (what this redex contracts into next)
            if let outgoing = step.outgoingDiff {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)

                HStack(spacing: 8) {
                    Text("归约变换")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.codeMuted)
                        .fixedSize()

                    Text(outgoing.fromRedex)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(redexAccent)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.codeMuted)
                        .accessibilityHidden(true)

                    Text(outgoing.toContractum)
                        .font(EditorialFonts.codeCaption.weight(.medium))
                        .foregroundStyle(ReductionColors.tokenContractum)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.025))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("归约变换：\(outgoing.fromRedex) 归约为 \(outgoing.toContractum)")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    palette.isDark ? palette.structuralRule : ReductionColors.lightWellStroke,
                    lineWidth: palette.isHighContrast ? 1.5 : 1
                )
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
        .accessibilityElement(children: .combine)
        .accessibilityLabel("当前归约表达式：\(step.fullExpression)，活跃归约子项：\(step.redex)")
        .accessibilityHint("可拖放此表达式或长按复制完整推导过程")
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

private struct ReductionRuleCard: View, Equatable {
    let step: PreparedReductionStep
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.palette == rhs.palette
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        let style = step.presentation

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                EditorialBadge(style.badgeTitle, tone: style.badgeTone, systemImage: style.systemImage)

                Text(step.rule)
                    .font(EditorialFonts.cardTitle)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(2)

                Spacer(minLength: 4)
            }

            Text(step.explanation)
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.secondaryInk)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)

            if let heapNote = step.trimmedHeapNote, let heapKind = step.heapStateKind {
                let tint = style.heapTintColor(in: palette)

                HStack(alignment: .top, spacing: 10) {
                    HStack(spacing: 5) {
                        Image(systemName: heapKind.iconName)
                            .font(.caption2.weight(.semibold))
                        Text(heapKind.shortBadge)
                            .font(EditorialFonts.monoBadge)
                    }
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(tint.opacity(palette.isDark ? 0.18 : 0.12))
                    )
                    .fixedSize()

                    Text(heapNote)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                        .fill(palette.linen)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 1)
                )
                .accessibilityElement(children: .combine)
                .accessibilityLabel("堆与求值状态：\(heapNote)")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                .fill(palette.canvas.opacity(palette.isDark ? 0.55 : 0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }
}

private struct ReductionTransportBar: View, Equatable {
    let isAtFirstStep: Bool
    let isAtLastStep: Bool
    let isAutoPlaying: Bool
    let playbackSpeed: PlaybackSpeed
    let compact: Bool
    let isRegularWidth: Bool
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onReset: () -> Void
    let onPrevious: () -> Void
    let onTogglePlay: () -> Void
    let onNext: () -> Void
    let onCycleSpeed: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isAtFirstStep == rhs.isAtFirstStep
            && lhs.isAtLastStep == rhs.isAtLastStep
            && lhs.isAutoPlaying == rhs.isAutoPlaying
            && lhs.playbackSpeed == rhs.playbackSpeed
            && lhs.compact == rhs.compact
            && lhs.isRegularWidth == rhs.isRegularWidth
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onReset) {
                Label("重置", systemImage: "arrow.counterclockwise")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 22)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .disabled(isAtFirstStep && !isAutoPlaying)
            .opacity((isAtFirstStep && !isAutoPlaying) ? 0.45 : 1.0)
            .accessibilityLabel("重置归约到第 1 步")

            Button(action: onPrevious) {
                if compact && !isRegularWidth {
                    Label("上一步", systemImage: "chevron.backward")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 22)
                } else {
                    Label("上一步", systemImage: "chevron.backward")
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .disabled(isAtFirstStep)
            .opacity(isAtFirstStep ? 0.45 : 1.0)
            .accessibilityLabel("上一步归约")

            Button(action: onTogglePlay) {
                Label(
                    isAutoPlaying ? "暂停" : (reduceMotion ? "慢速步进" : "自动步进"),
                    systemImage: isAutoPlaying ? "pause.fill" : "play.fill"
                )
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: compact))
            .accessibilityLabel(isAutoPlaying ? "暂停自动归约步进" : "开始自动归约步进")

            Button(action: onNext) {
                if compact && !isRegularWidth {
                    Label("下一步", systemImage: "chevron.forward")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 22)
                } else {
                    Label("下一步", systemImage: "chevron.forward")
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .disabled(isAtLastStep)
            .opacity(isAtLastStep ? 0.45 : 1.0)
            .accessibilityLabel("下一步归约")

            Spacer(minLength: 4)

            Button(action: onCycleSpeed) {
                HStack(spacing: 4) {
                    Image(systemName: "gauge.with.needle")
                        .font(.caption2.weight(.semibold))
                    Text(playbackSpeed.label)
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
            .accessibilityLabel("自动步进倍速 \(playbackSpeed.label)")
            .accessibilityHint("轻点切换 0.75 倍、1.0 倍或 1.5 倍速度")
        }
    }
}

private struct ReductionAllStepsDrawer: View, Equatable {
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let isExpanded: Bool
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?
    let onToggleExpand: () -> Void
    let onSelectStep: (Int) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.currentIndex == rhs.currentIndex
            && lhs.isExpanded == rhs.isExpanded
            && lhs.palette == rhs.palette
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.steps == rhs.steps
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HairlineDivider()

            Button(action: onToggleExpand) {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 14)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))

                    Text("全部步骤一览")
                        .font(EditorialFonts.captionProse)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                        .foregroundStyle(palette.ink)

                    Text("共 \(steps.count) 步")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)

                    Spacer()

                    Text(isExpanded ? "收起" : "展开")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(isExpanded ? "收起全部归约步骤一览" : "展开全部 \(steps.count) 步归约一览")

            if isExpanded {
                // LazyVStack with NO nested horizontal ScrollViews per row -> silky 120fps scroll
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(steps) { step in
                        ReductionTimelineRow(
                            step: step,
                            isCurrent: step.index == currentIndex,
                            palette: palette,
                            onSelect: { onSelectStep(step.index) }
                        )
                        .equatable()
                    }
                }
            }
        }
    }
}

private struct ReductionTimelineRow: View, Equatable {
    let step: PreparedReductionStep
    let isCurrent: Bool
    let palette: EditorialPalette
    let onSelect: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.isCurrent == rhs.isCurrent
            && lhs.palette == rhs.palette
    }

    var body: some View {
        let style = step.presentation

        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                Text(step.stepNumberLabel)
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(.semibold)
                    .foregroundStyle(isCurrent ? palette.accent : palette.mutedInk)
                    .frame(width: 24, alignment: .leading)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 5) {
                    // Single composed Text wraps naturally with highlighted redex (zero nested ScrollView)
                    composedExpressionText
                        .font(EditorialFonts.codeCaption)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        EditorialBadge(style.badgeTitle, tone: style.badgeTone)
                        Text(step.rule)
                            .font(EditorialFonts.footnote)
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(isCurrent ? palette.accentTint : palette.canvas.opacity(palette.isDark ? 0.45 : 0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .strokeBorder(
                        isCurrent ? palette.accent.opacity(0.6) : palette.hairline,
                        lineWidth: isCurrent ? 1.25 : 0.75
                    )
            )
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("第 \(step.index + 1) 步，\(step.rule)，表达式 \(step.fullExpression)")
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
    }

    private var composedExpressionText: Text {
        let baseColor = palette.ink
        let highlightColor = step.isFinalStep ? palette.verified : palette.accent
        return Text(step.before).foregroundStyle(baseColor)
            + Text(step.redex).foregroundStyle(highlightColor).bold()
            + Text(step.after).foregroundStyle(baseColor)
    }
}

// MARK: - Rule Kind Semantic Presentation

private struct RuleKindPresentation: Equatable {
    let badgeTitle: String
    let badgeTone: EditorialBadgeTone
    let systemImage: String
    private let normalizedKind: String
    private let isFinalStep: Bool

    init(kind: String, isFinalStep: Bool) {
        self.normalizedKind = kind.lowercased()
        self.isFinalStep = isFinalStep

        switch self.normalizedKind {
        case "pattern":
            self.badgeTitle = "模式匹配"
            self.badgeTone = .accent
            self.systemImage = "square.grid.2x2"
        case "beta":
            self.badgeTitle = "β-代换"
            self.badgeTone = .accent
            self.systemImage = "function"
        case "eta":
            self.badgeTitle = "η-规约"
            self.badgeTone = .accent
            self.systemImage = "equal"
        case "thunk":
            self.badgeTitle = "Thunk 悬置"
            self.badgeTone = .warn
            self.systemImage = "clock.arrow.2.circlepath"
        case "whnf", "strict":
            self.badgeTitle = "WHNF 强制"
            self.badgeTone = .warn
            self.systemImage = "bolt.fill"
        case "share":
            self.badgeTitle = isFinalStep ? "范式 / 共享" : "图共享"
            self.badgeTone = .verified
            self.systemImage = "arrow.triangle.merge"
        case "law":
            self.badgeTitle = "代数定律"
            self.badgeTone = .neutral
            self.systemImage = "equal.circle"
        case "desugar":
            self.badgeTitle = "语法去糖"
            self.badgeTone = .neutral
            self.systemImage = "wand.and.stars"
        case "shortcircuit":
            self.badgeTitle = "短路求值"
            self.badgeTone = .verified
            self.systemImage = "scissors"
        case "fix", "corecursion":
            self.badgeTitle = "不动点展开"
            self.badgeTone = .accent
            self.systemImage = "infinity"
        case "normal", "nf":
            self.badgeTitle = "范式"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"
        default:
            self.badgeTitle = kind.uppercased()
            self.badgeTone = .neutral
            self.systemImage = "arrow.right.circle"
        }
    }

    func redexHighlightColor(in palette: EditorialPalette) -> Color {
        if isFinalStep || normalizedKind == "share" || normalizedKind == "shortcircuit" || normalizedKind == "normal" || normalizedKind == "nf" {
            return palette.codeAccent
        }
        switch normalizedKind {
        case "thunk", "whnf", "strict":
            return ReductionColors.warmAmber
        default:
            return palette.codeAccent
        }
    }

    func heapTintColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn: return palette.warn
        case .verified: return palette.verified
        case .fault: return palette.fault
        default: return palette.accent
        }
    }
}
