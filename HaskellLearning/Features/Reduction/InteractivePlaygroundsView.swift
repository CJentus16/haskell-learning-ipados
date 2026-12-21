import AVFoundation
import SwiftUI

// MARK: - Playground Viewport Width Environment

private struct StudioPlaygroundWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private extension EnvironmentValues {
    var studioPlaygroundWidth: CGFloat {
        get { self[StudioPlaygroundWidthKey.self] }
        set { self[StudioPlaygroundWidthKey.self] = newValue }
    }
}

// MARK: - Interactive Playgrounds Entry & Sidebar Components

/// Spacious iPadOS detail workspace hosting the 3 tactile FP Instruments:
///   1. Cube Composer (Pure-Haskell Higher-Order Pipeline)
///   2. Enso Dataflow (Type-Adaptive Maybe / Either Short-Circuit Graph)
///   3. Strudel Rhythm (Pure-Function Cycle Transforms + Safe Native Percussion Synth)
public struct InteractivePlaygroundsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init() {}

    public var body: some View {
        ZStack {
            StudioCanvasBackdrop()

            GeometryReader { proxy in
                let detailWidth = proxy.size.width
                let horizontalInset: CGFloat = horizontalSizeClass == .regular ? 28 : 16

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        playgroundMasthead

                        HairlineDivider()

                        Group {
                            switch store.selectedPlayground {
                            case .cubeComposer:
                                CubeComposerLabView()
                            case .ensoDataflow:
                                EnsoDataflowLabView()
                            case .strudelRhythm:
                                StrudelRhythmLabView()
                            }
                        }
                        .id(store.selectedPlayground)
                    }
                    .frame(maxWidth: 1120, alignment: .leading)
                    .padding(.horizontal, horizontalInset)
                    .padding(.top, 18)
                    .padding(.bottom, 48)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .studioArchitecturalSettle(store.selectedPlayground)
                }
                .environment(\.studioPlaygroundWidth, detailWidth)
            }
        }
    }

    private var playgroundMasthead: some View {
        let kind = store.selectedPlayground
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: kind.iconName)
                .font(EditorialFonts.scaled(17, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.accent)
                .frame(width: 38, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.accentTint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(palette.accent.opacity(0.24), lineWidth: 0.75)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 8) {
                    Text(kind.title)
                        .font(EditorialFonts.scaledHeading(fontScale, design: .serif))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    EditorialBadge("交互工坊 \(kind.indexNumber)", tone: .accent)
                }

                Text(kind.subtitle)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            Button {
                StudioHaptics.tap()
                store.jumpToChapter(kind.relatedChapterId)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "book.closed")
                        .font(.caption.weight(.semibold))
                    Text("第 \(String(format: "%02d", kind.relatedChapterId)) 章")
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("前往关联章节第 \(kind.relatedChapterId) 章")
        }
    }
}

/// Reusable sidebar rows for the 3 Interactive FP Instruments, ready to embed inside `ReductionSidebarView`.
public struct InteractivePlaygroundSidebarRows: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public var body: some View {
        ForEach(InteractivePlaygroundKind.allCases) { kind in
            let isSelected = store.selectedPlayground == kind
            StudioSidebarRow(
                title: kind.title,
                subtitle: sidebarSubtitle(for: kind),
                isSelected: isSelected,
                action: {
                    guard store.selectedPlayground != kind || store.reductionSubmode != .playgrounds else { return }
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                        store.reductionSubmode = .playgrounds
                        store.selectedPlayground = kind
                    }
                },
                leading: {
                    StudioSidebarIndexBadge(kind.indexNumber, isSelected: isSelected)
                },
                trailing: {
                    trailingStatus(for: kind, isSelected: isSelected)
                }
            )
        }
    }

    private func sidebarSubtitle(for kind: InteractivePlaygroundKind) -> String {
        switch kind {
        case .cubeComposer:
            return "高阶函数流水线"
        case .ensoDataflow:
            return "类型自适应数据流"
        case .strudelRhythm:
            return "纯函数循环节拍"
        }
    }

    @ViewBuilder
    private func trailingStatus(for kind: InteractivePlaygroundKind, isSelected: Bool) -> some View {
        switch kind {
        case .cubeComposer:
            let solvedCount = CubeComposerPuzzle.all.filter { store.isPlaygroundSolved($0.id) }.count
            Text("\(solvedCount)/\(CubeComposerPuzzle.all.count)")
                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(solvedCount == CubeComposerPuzzle.all.count ? palette.verified : (isSelected ? palette.accent : palette.mutedInk))
                .fixedSize()
        case .ensoDataflow:
            Text("4 节点")
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                .fixedSize()
        case .strudelRhythm:
            Text("16 步")
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                .fixedSize()
        }
    }
}

// MARK: - Shared Hardware-Grade Tactile Ruler Scrubber

/// Teenage Engineering / Apple Darkroom / Flighty inspired precision hardware ruler scrubber.
/// Features precision hairline tick marks, sculpted active fill bar, tactile pill thumb,
/// 1:1 DragGesture scrubbing with integer detent haptics, >=44pt touch target, and full VoiceOver support.
private struct StudioPrecisionScrubber: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let label: String
    let valueText: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let accentColor: Color
    var isDisabled: Bool = false
    let accessibilityLabel: String
    var onValueStep: ((Int) -> Void)? = nil

    @State private var isDragging: Bool = false

    private var span: Int {
        max(1, range.upperBound - range.lowerBound)
    }

    private var normalizedFraction: CGFloat {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return CGFloat(clamped - range.lowerBound) / CGFloat(span)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(valueText)
                    .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isDisabled ? palette.mutedInk : accentColor)
                    .contentTransition(.numericText())
                    .lineLimit(1)
            }

            GeometryReader { proxy in
                let width = max(proxy.size.width, 40)
                let thumbHalfWidth: CGFloat = 9
                let trackLeft = thumbHalfWidth
                let trackWidth = max(1, width - thumbHalfWidth * 2)
                let thumbX = trackLeft + normalizedFraction * trackWidth
                let centerY = proxy.size.height * 0.5

                ZStack(alignment: .leading) {
                    // Precision hairline ruler ticks + sculpted rail + active fill bar
                    Canvas { context, size in
                        let midY = size.height * 0.5
                        let totalSteps = span

                        // Precision ruler tick marks
                        for stepOffset in 0...totalSteps {
                            let stepValue = range.lowerBound + stepOffset
                            let fraction = CGFloat(stepOffset) / CGFloat(totalSteps)
                            let x = trackLeft + fraction * trackWidth
                            let isEndpoint = stepOffset == 0 || stepOffset == totalSteps
                            let isZeroDatum = stepValue == 0 && range.lowerBound < 0 && range.upperBound > 0
                            let isMajor = isEndpoint || isZeroDatum || (totalSteps <= 8) || (stepValue % 4 == 0)

                            let tickHalfH: CGFloat = isZeroDatum ? 9.0 : (isMajor ? 7.5 : 4.2)
                            var tick = Path()
                            tick.move(to: CGPoint(x: x, y: midY - tickHalfH))
                            tick.addLine(to: CGPoint(x: x, y: midY + tickHalfH))

                            let isCovered = stepValue <= value && !isDisabled
                            let tickColor: Color = {
                                if isZeroDatum {
                                    return palette.ink.opacity(isDisabled ? 0.25 : 0.65)
                                }
                                if isCovered {
                                    return accentColor.opacity(isMajor ? 0.55 : 0.30)
                                }
                                return isMajor
                                    ? palette.structuralRule.opacity(0.65)
                                    : palette.hairline.opacity(0.85)
                            }()

                            context.stroke(
                                tick,
                                with: .color(tickColor),
                                style: StrokeStyle(lineWidth: isZeroDatum ? 1.25 : (isMajor ? 1.0 : 0.65), lineCap: .round)
                            )

                            if isZeroDatum {
                                let dotR: CGFloat = 1.6
                                let dotRect = CGRect(x: x - dotR, y: midY + tickHalfH + 2.5, width: dotR * 2, height: dotR * 2)
                                context.fill(Path(ellipseIn: dotRect), with: .color(palette.mutedInk.opacity(0.75)))
                            }
                        }

                        // Base architectural rail
                        let railH: CGFloat = 4.0
                        let railRect = CGRect(x: trackLeft, y: midY - railH * 0.5, width: trackWidth, height: railH)
                        context.fill(
                            Path(roundedRect: railRect, cornerRadius: railH * 0.5),
                            with: .color(palette.linen)
                        )

                        // Sculpted active fill bar
                        let activeW = max(railH, normalizedFraction * trackWidth)
                        let activeRect = CGRect(x: trackLeft, y: midY - railH * 0.5, width: activeW, height: railH)
                        context.fill(
                            Path(roundedRect: activeRect, cornerRadius: railH * 0.5),
                            with: .color(isDisabled ? palette.mutedInk.opacity(0.35) : accentColor)
                        )
                    }
                    .allowsHitTesting(false)

                    // Sculpted hardware pill thumb
                    let thumbW: CGFloat = isDragging ? 20 : 18
                    let thumbH: CGFloat = isDragging ? 26 : 24
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.elevatedSurface)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(
                                isDisabled ? palette.hairline : accentColor,
                                lineWidth: isDragging ? 1.8 : 1.35
                            )
                        RoundedRectangle(cornerRadius: 1, style: .continuous)
                            .fill(isDisabled ? palette.mutedInk.opacity(0.35) : accentColor)
                            .frame(width: 1.5, height: 10)
                    }
                    .frame(width: thumbW, height: thumbH)
                    .shadow(
                        color: Color.black.opacity(palette.isDark ? 0.34 : 0.12),
                        radius: isDragging ? 3.5 : 2.0,
                        y: 1
                    )
                    .position(x: thumbX, y: centerY)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                        value: isDragging
                    )
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard !isDisabled else { return }
                            if !isDragging {
                                isDragging = true
                            }
                            let clampedX = min(max(gesture.location.x - trackLeft, 0), trackWidth)
                            let ratio = clampedX / trackWidth
                            let rawStep = range.lowerBound + Int((Double(ratio) * Double(span)).rounded())
                            let bounded = min(max(rawStep, range.lowerBound), range.upperBound)
                            if bounded != value {
                                value = bounded
                                StudioHaptics.selection()
                                onValueStep?(bounded)
                            }
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
            }
            .frame(height: EditorialMetrics.minTapTarget)
            .opacity(isDisabled ? 0.42 : 1.0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            guard !isDisabled else { return }
            let delta = direction == .increment ? 1 : -1
            let next = min(max(value + delta, range.lowerBound), range.upperBound)
            if next != value {
                value = next
                StudioHaptics.selection()
                onValueStep?(next)
            }
        }
    }
}

// MARK: - ====================================================================
// MARK: - INSTRUMENT 1: CUBE COMPOSER (Pure-Haskell Higher-Order Pipeline)
// MARK: - ====================================================================

private struct CubeToken: Identifiable, Equatable, Hashable {
    let id: String
    let value: Int
}

private enum CubeOperation: String, CaseIterable, Identifiable, Hashable, Sendable {
    case mapAdd1
    case mapMul2
    case mapSub1
    case filterEven
    case filterGt3
    case reverse
    case take3
    case drop1
    case concatStep
    case concatDup
    case zipWithAddIdx
    case zipWithMulIdx

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .mapAdd1: return "map (+1)"
        case .mapMul2: return "map (*2)"
        case .mapSub1: return "map (subtract 1)"
        case .filterEven: return "filter even"
        case .filterGt3: return "filter (>3)"
        case .reverse: return "reverse"
        case .take3: return "take 3"
        case .drop1: return "drop 1"
        case .concatStep: return "concatMap (\\x -> [x, x+1])"
        case .concatDup: return "concatMap (\\x -> [x, x])"
        case .zipWithAddIdx: return "zipWith (+) [1..]"
        case .zipWithMulIdx: return "zipWith (*) [1..]"
        }
    }

    var shortLabel: String {
        switch self {
        case .mapAdd1: return "map (+1)"
        case .mapMul2: return "map (*2)"
        case .mapSub1: return "map (-1)"
        case .filterEven: return "filter even"
        case .filterGt3: return "filter (>3)"
        case .reverse: return "reverse"
        case .take3: return "take 3"
        case .drop1: return "drop 1"
        case .concatStep: return "concatMap [x,x+1]"
        case .concatDup: return "concatMap [x,x]"
        case .zipWithAddIdx: return "zipWith (+) [1..]"
        case .zipWithMulIdx: return "zipWith (*) [1..]"
        }
    }

    var categoryNote: String {
        switch self {
        case .mapAdd1, .mapMul2, .mapSub1: return "映射"
        case .filterEven, .filterGt3: return "过滤"
        case .reverse, .take3, .drop1: return "结构"
        case .concatStep, .concatDup: return "展开"
        case .zipWithAddIdx, .zipWithMulIdx: return "配对"
        }
    }

    /// Transforms token sequences while preserving semantic token IDs for spatial choreography.
    func apply(to input: [CubeToken]) -> [CubeToken] {
        switch self {
        case .mapAdd1:
            return input.map { CubeToken(id: $0.id, value: $0.value + 1) }
        case .mapMul2:
            return input.map { CubeToken(id: $0.id, value: $0.value * 2) }
        case .mapSub1:
            return input.map { CubeToken(id: $0.id, value: $0.value - 1) }
        case .filterEven:
            return input.filter { $0.value % 2 == 0 }
        case .filterGt3:
            return input.filter { $0.value > 3 }
        case .reverse:
            return Array(input.reversed())
        case .take3:
            return Array(input.prefix(3))
        case .drop1:
            return Array(input.dropFirst(1))
        case .concatStep:
            return input.flatMap { token in
                [
                    CubeToken(id: "\(token.id).0", value: token.value),
                    CubeToken(id: "\(token.id).1", value: token.value + 1)
                ]
            }
        case .concatDup:
            return input.flatMap { token in
                [
                    CubeToken(id: "\(token.id).0", value: token.value),
                    CubeToken(id: "\(token.id).1", value: token.value)
                ]
            }
        case .zipWithAddIdx:
            return input.enumerated().map { idx, token in
                CubeToken(id: token.id, value: token.value + (idx + 1))
            }
        case .zipWithMulIdx:
            return input.enumerated().map { idx, token in
                CubeToken(id: token.id, value: token.value * (idx + 1))
            }
        }
    }
}

private struct CubeStageItem: Identifiable, Equatable {
    let id: UUID
    let operation: CubeOperation

    init(id: UUID = UUID(), operation: CubeOperation) {
        self.id = id
        self.operation = operation
    }
}

private struct CubeComposerPuzzle: Identifiable, Equatable {
    let id: String
    let indexLabel: String
    let title: String
    let subtitle: String
    let input: [Int]
    let target: [Int]
    let initialOperations: [CubeOperation]
    let availableOperations: [CubeOperation]
    let hint: String

    var initialTokens: [CubeToken] {
        input.enumerated().map { idx, val in
            CubeToken(id: "\(id)-in-\(idx)", value: val)
        }
    }

    var targetTokens: [CubeToken] {
        target.enumerated().map { idx, val in
            CubeToken(id: "\(id)-goal-\(idx)", value: val)
        }
    }

    static let all: [CubeComposerPuzzle] = [
        CubeComposerPuzzle(
            id: "cube-01",
            indexLabel: "01",
            title: "映射与翻转",
            subtitle: "将每个元素加 1 并逆序排列，体验 map 与 reverse 的自由组合",
            input: [1, 2, 3, 4],
            target: [5, 4, 3, 2],
            initialOperations: [.mapAdd1],
            availableOperations: [.mapAdd1, .mapMul2, .reverse, .drop1, .take3],
            hint: "在 map (+1) 之后接上 reverse（或先 reverse 再 map (+1)）即可得到 [5, 4, 3, 2]。"
        ),
        CubeComposerPuzzle(
            id: "cube-02",
            indexLabel: "02",
            title: "过滤与截断",
            subtitle: "筛选偶数并取前 3 项后反转，观察惰性流水线中的长度收缩",
            input: [1, 2, 3, 4, 5, 6, 7, 8],
            target: [6, 4, 2],
            initialOperations: [.filterEven],
            availableOperations: [.filterEven, .filterGt3, .take3, .drop1, .reverse],
            hint: "先 filter even 得到 [2, 4, 6, 8]，再 take 3 截断为 [2, 4, 6]，最后 reverse。"
        ),
        CubeComposerPuzzle(
            id: "cube-03",
            indexLabel: "03",
            title: "组合变换",
            subtitle: "串联 map、filter 与 reverse，对比数学右向左组合记法 (.)",
            input: [1, 2, 3, 4, 5],
            target: [12, 8, 4],
            initialOperations: [.mapAdd1],
            availableOperations: [.mapAdd1, .mapMul2, .filterEven, .filterGt3, .reverse, .take3],
            hint: "尝试 map (+1) → filter even → map (*2) → reverse。"
        ),
        CubeComposerPuzzle(
            id: "cube-04",
            indexLabel: "04",
            title: "扁平展开 concatMap",
            subtitle: "用列表单子绑定 concatMap 扩增元素，再筛选并翻倍",
            input: [1, 3, 5],
            target: [4, 8, 12],
            initialOperations: [.concatStep],
            availableOperations: [.concatStep, .concatDup, .filterEven, .mapMul2, .take3, .reverse],
            hint: "concatMap (\\x -> [x, x+1]) 会展开出 [1, 2, 3, 4, 5, 6]，接着 filter even 再 map (*2)。"
        ),
        CubeComposerPuzzle(
            id: "cube-05",
            indexLabel: "05",
            title: "拉链配对 zipWith",
            subtitle: "按位置与无限列表 [1..] 逐项相加，再截断并翻转",
            input: [2, 4, 6, 8],
            target: [9, 6, 3],
            initialOperations: [.zipWithAddIdx],
            availableOperations: [.zipWithAddIdx, .zipWithMulIdx, .take3, .reverse, .filterGt3, .mapSub1],
            hint: "zipWith (+) [1..] 产生 [3, 6, 9, 12]，接上 take 3 与 reverse 即可匹配目标。"
        ),
    ]
}

public struct CubeComposerLabView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @Namespace private var liveOutputNamespace

    @State private var puzzleIndex: Int = 0
    @State private var stages: [CubeStageItem] = CubeComposerPuzzle.all[0].initialOperations.map { CubeStageItem(operation: $0) }
    @State private var showHint: Bool = false
    @State private var completionBloomProgress: CGFloat = 0

    private let maxStages = 6

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900
    }

    private var puzzle: CubeComposerPuzzle {
        CubeComposerPuzzle.all[min(max(puzzleIndex, 0), CubeComposerPuzzle.all.count - 1)]
    }

    private var intermediateSnapshots: [(stage: CubeStageItem, tokens: [CubeToken])] {
        var current = puzzle.initialTokens
        var result: [(CubeStageItem, [CubeToken])] = []
        result.reserveCapacity(stages.count)
        for stage in stages {
            current = stage.operation.apply(to: current)
            result.append((stage, current))
        }
        return result
    }

    private var finalTokens: [CubeToken] {
        intermediateSnapshots.last?.tokens ?? puzzle.initialTokens
    }

    private var finalOutput: [Int] {
        finalTokens.map(\.value)
    }

    private var isMatched: Bool {
        finalOutput == puzzle.target
    }

    private var composedHaskellExpression: String {
        let inputLiteral = "[\(puzzle.input.map(String.init).joined(separator: ", "))]"
        guard !stages.isEmpty else {
            return "id $ \(inputLiteral)"
        }
        let chain = stages.reversed().map(\.operation.haskellCode).joined(separator: " . ")
        return "\(chain) $ \(inputLiteral)"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            puzzleSelectorStrip
            puzzleHeaderSection
            HairlineDivider()

            if isWideLandscape {
                HStack(alignment: .top, spacing: 24) {
                    pipelineFlowColumn
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        targetComparisonSection
                        HairlineDivider()
                        functionPaletteSection
                        HairlineDivider()
                        haskellExpressionSection
                    }
                    .frame(width: min(max(playgroundWidth * 0.39, 344), 424), alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    pipelineFlowColumn
                    HairlineDivider()
                    targetComparisonSection
                    HairlineDivider()
                    functionPaletteSection
                    HairlineDivider()
                    haskellExpressionSection
                }
            }
        }
        .onChange(of: finalOutput) { _, newValue in
            if newValue == puzzle.target {
                StudioHaptics.success()
                store.markPlaygroundSolved(puzzle.id, xp: 25)
                triggerCompletionBloom()
            }
        }
    }

    private func triggerCompletionBloom() {
        guard !reduceMotion else { return }
        let next = floor(completionBloomProgress) + 1.0
        withAnimation(.easeOut(duration: 0.72)) {
            completionBloomProgress = next
        }
    }

    // MARK: Puzzle Selector Strip

    private var puzzleSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(CubeComposerPuzzle.all.enumerated()), id: \.element.id) { idx, item in
                    let isSelected = idx == puzzleIndex
                    let isSolved = store.isPlaygroundSolved(item.id)

                    Button {
                        selectPuzzle(at: idx)
                    } label: {
                        HStack(spacing: 6) {
                            Text(item.indexLabel)
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(isSelected ? palette.accentForeground : (isSolved ? palette.verified : palette.mutedInk))

                            Text(item.title)
                                .font(EditorialFonts.scaled(13, weight: isSelected ? .semibold : .medium, scale: fontScale))
                                .foregroundStyle(isSelected ? palette.accentForeground : palette.ink)
                                .lineLimit(1)

                            if isSolved {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(isSelected ? palette.accentForeground : palette.verified)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.accent : palette.folio)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent : (isSolved ? palette.verified.opacity(0.35) : palette.hairline),
                                    lineWidth: isSelected ? 1.0 : 0.75
                                )
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("关卡 \(item.indexLabel) \(item.title)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: Open Architectural Puzzle Header

    private var puzzleHeaderSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("\(puzzle.indexLabel) · \(puzzle.title)")
                            .font(EditorialFonts.scaledSubhead(fontScale))
                            .foregroundStyle(palette.ink)

                        if isMatched {
                            EditorialBadge("序列匹配", tone: .verified, systemImage: "checkmark.seal.fill")
                        } else {
                            EditorialBadge("\(stages.count) 阶组合", tone: .neutral)
                        }
                    }

                    Text(puzzle.subtitle)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                            showHint.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "lightbulb")
                                .font(.caption.weight(.semibold))
                            Text("提示")
                                .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        }
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .accessibilityLabel("显示或隐藏解题提示")

                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                            stages.removeAll()
                        }
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .disabled(stages.isEmpty)
                    .accessibilityLabel("清空已拼接函数")
                }
            }

            if showHint {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text(puzzle.hint)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: Left Column — Open Live Pipeline Stages with Spatial Token Choreography

    private var pipelineFlowColumn: some View {
        let snapshots = intermediateSnapshots

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("实时转换流水线")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                Spacer()
                Text("输入 → \(stages.count) 阶函数 → 输出")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            // Input sequence floating cleanly on open canvas
            HStack(alignment: .center, spacing: 12) {
                EditorialBadge("输入序列", tone: .neutral)
                CubeTokenStripView(
                    tokens: puzzle.initialTokens,
                    verified: false
                )
                Spacer(minLength: 4)
                Text("[\(puzzle.input.map(String.init).joined(separator: ", "))]")
                    .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.65)
            )

            // User-composed intermediate stages
            if snapshots.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                    Text("轻点高阶函数积木，在此构建纯函数转换流水线")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(palette.hairline)
                )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(snapshots.enumerated()), id: \.element.stage.id) { idx, entry in
                        let isLast = idx == snapshots.count - 1
                        cubeStageRow(
                            index: idx,
                            stage: entry.stage,
                            intermediateTokens: entry.tokens,
                            isLast: isLast,
                            isVerifiedEnd: isLast && isMatched
                        )
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .top).combined(with: .opacity),
                                removal: .scale(scale: 0.94).combined(with: .opacity)
                            )
                        )
                    }
                }
                .animation(
                    EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                    value: stages
                )
            }
        }
    }

    private func cubeStageRow(
        index: Int,
        stage: CubeStageItem,
        intermediateTokens: [CubeToken],
        isLast: Bool,
        isVerifiedEnd: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Subtle vertical architectural stem
            HStack(spacing: 6) {
                Rectangle()
                    .fill(isVerifiedEnd ? palette.verified.opacity(0.65) : palette.accent.opacity(0.45))
                    .frame(width: 1.5, height: 12)
                    .padding(.leading, 18)

                Text("Step \(index + 1)")
                    .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(String(format: "%02d", index + 1))
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isVerifiedEnd ? palette.verified : palette.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isVerifiedEnd ? palette.verifiedTint : palette.accentTint)
                        )

                    Text(HaskellSyntaxHighlighter.highlight(stage.operation.haskellCode, onDarkWell: palette.isDark))
                        .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)

                    Spacer(minLength: 4)

                    HStack(spacing: 2) {
                        Button {
                            moveStage(at: index, delta: -1)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(index > 0 ? palette.secondaryInk : palette.mutedInk.opacity(0.3))
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .disabled(index == 0)
                        .accessibilityLabel("上移 \(stage.operation.shortLabel)")

                        Button {
                            moveStage(at: index, delta: 1)
                        } label: {
                            Image(systemName: "arrow.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(!isLast ? palette.secondaryInk : palette.mutedInk.opacity(0.3))
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .disabled(isLast)
                        .accessibilityLabel("下移 \(stage.operation.shortLabel)")

                        Button {
                            removeStage(at: index)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.secondaryInk)
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .accessibilityLabel("移除 \(stage.operation.shortLabel)")
                    }
                }

                // Live intermediate geometric tokens with semantic identity choreography
                HStack(alignment: .center, spacing: 10) {
                    Text("→")
                        .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(isVerifiedEnd ? palette.verified : palette.accent)

                    if intermediateTokens.isEmpty {
                        Text("[]  (空序列)")
                            .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                    } else {
                        CubeTokenStripView(
                            tokens: intermediateTokens,
                            verified: isVerifiedEnd
                        )
                    }

                    Spacer(minLength: 4)

                    Text("\(intermediateTokens.count) 项")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isVerifiedEnd ? palette.idiomaticSurface : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isVerifiedEnd ? palette.verified.opacity(0.55) : palette.hairline,
                        lineWidth: isVerifiedEnd ? 1.15 : 0.65
                    )
            )
        }
    }

    // MARK: Right Column Top — Target Comparison + Muted Sage Completion Bloom

    private var targetComparisonSection: some View {
        ZStack {
            // One-shot Muted Sage celebratory completion bloom (zero idle loop)
            CubeCompletionBloomCanvas(
                progress: completionBloomProgress,
                color: palette.verified
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    EditorialBadge(
                        "目标序列",
                        tone: isMatched ? .verified : .accent,
                        systemImage: isMatched ? "checkmark.circle.fill" : "flag.checkered"
                    )

                    Spacer(minLength: 4)

                    if isMatched {
                        EditorialBadge("+25 XP", tone: .verified, systemImage: "sparkles")
                            .transition(.scale(scale: 0.78).combined(with: .opacity))
                    }
                }

                Text(isMatched ? "输出完全一致，纯函数组合验证通过" : "调整流水线函数顺序，使终态输出匹配目标序列")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(isMatched ? palette.verified : palette.secondaryInk)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("目标")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .frame(width: 32, alignment: .leading)
                        CubeTokenStripView(
                            tokens: puzzle.targetTokens,
                            verified: isMatched
                        )
                    }

                    HStack(spacing: 8) {
                        Text("当前")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(isMatched ? palette.verified : palette.accent)
                            .frame(width: 32, alignment: .leading)

                        if finalTokens.isEmpty {
                            Text("[]")
                                .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                        } else {
                            CubeTokenStripView(
                                tokens: finalTokens,
                                verified: isMatched,
                                matchedNamespace: liveOutputNamespace
                            )
                        }
                    }
                }

                if isMatched {
                    let hasNext = puzzleIndex + 1 < CubeComposerPuzzle.all.count
                    Button {
                        StudioHaptics.impact()
                        selectPuzzle(at: hasNext ? puzzleIndex + 1 : 0)
                    } label: {
                        HStack(spacing: 6) {
                            Text(hasNext ? "下一关" : "重温第 01 关")
                            Image(systemName: hasNext ? "arrow.right" : "arrow.counterclockwise")
                                .font(.caption.weight(.bold))
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    .accessibilityLabel(hasNext ? "前往下一关" : "返回第一关")
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isMatched ? palette.idiomaticSurface : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isMatched ? palette.verified.opacity(0.60) : palette.hairline,
                        lineWidth: isMatched ? 1.25 : 0.65
                    )
            )
        }
        .animation(EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion), value: isMatched)
    }

    // MARK: Right Column Mid — Open Function Block Palette (No Nested Outer Card)

    private var functionPaletteSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("高阶函数积木")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                Text("最多 \(maxStages) 阶")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(puzzle.availableOperations) { op in
                    Button {
                        appendStage(op)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.accent)

                            Text(op.shortLabel)
                                .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.ink)

                            Text(op.categoryNote)
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                        }
                        .padding(.horizontal, 11)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .disabled(stages.count >= maxStages)
                    .opacity(stages.count >= maxStages ? 0.45 : 1.0)
                    .accessibilityLabel("追加 \(op.haskellCode)")
                }
            }
        }
    }

    // MARK: Right Column Bottom — Live Composed Haskell Formula

    private var haskellExpressionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("等价 Haskell 函数组合")
                    .font(EditorialFonts.scaled(
                        12.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ))
                    .foregroundStyle(palette.secondaryInk)

                Spacer()

                Text("(f . g) x = f (g x)")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(HaskellSyntaxHighlighter.highlight(composedHaskellExpression, onDarkWell: palette.isDark))
                    .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)

                Text("-- => [\(finalOutput.map(String.init).joined(separator: ", "))]")
                    .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isMatched ? palette.verified : palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(palette.codeWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.75)
            )
        }
    }

    // MARK: Actions

    private func selectPuzzle(at idx: Int) {
        guard idx != puzzleIndex, CubeComposerPuzzle.all.indices.contains(idx) else { return }
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
            puzzleIndex = idx
            stages = CubeComposerPuzzle.all[idx].initialOperations.map { CubeStageItem(operation: $0) }
            showHint = false
        }
    }

    private func appendStage(_ op: CubeOperation) {
        guard stages.count < maxStages else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
            stages.append(CubeStageItem(operation: op))
        }
    }

    private func removeStage(at index: Int) {
        guard stages.indices.contains(index) else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
            stages.remove(at: index)
        }
    }

    private func moveStage(at index: Int, delta: Int) {
        let target = index + delta
        guard stages.indices.contains(index), stages.indices.contains(target) else { return }
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
            stages.swapAt(index, target)
        }
    }
}

/// One-shot Muted Sage celebratory architectural bloom ring (strictly zero idle loop).
private struct CubeCompletionBloomCanvas: View, Animatable {
    var progress: CGFloat
    let color: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let frac = progress - floor(progress)
            guard frac > 0.002 && frac < 0.998 else { return }

            let inset = -14.0 * frac
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
            let fade = Double(1.0 - frac)
            let path = Path(roundedRect: rect, cornerRadius: 14 + 6 * frac)
            context.stroke(
                path,
                with: .color(color.opacity(0.42 * fade)),
                style: StrokeStyle(lineWidth: 2.2 * CGFloat(fade) + 0.5)
            )
        }
    }
}

// MARK: Cube Sculptural Geometric Tiles (2+1 Monochrome-to-Indigo, Semantic Token IDs)

private struct CubeTokenStripView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tokens: [CubeToken]
    let verified: Bool
    var matchedNamespace: Namespace.ID? = nil

    var body: some View {
        EditorialFlowLayout(horizontalSpacing: 7, verticalSpacing: 7) {
            ForEach(tokens) { token in
                tileView(for: token)
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.72).combined(with: .opacity),
                            removal: .scale(scale: 0.65).combined(with: .opacity)
                        )
                    )
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
            value: tokens
        )
    }

    @ViewBuilder
    private func tileView(for token: CubeToken) -> some View {
        if let ns = matchedNamespace {
            CubeGeometricTile(value: token.value, verified: verified)
                .matchedGeometryEffect(id: token.id, in: ns)
        } else {
            CubeGeometricTile(value: token.value, verified: verified)
        }
    }
}

private struct CubeGeometricTile: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let value: Int
    let verified: Bool

    private var shapeKind: Int {
        abs(value) % 4
    }

    private var isIndigoTone: Bool {
        value % 2 == 0
    }

    private var fillColor: Color {
        if verified { return palette.verifiedTint }
        return isIndigoTone ? palette.accentTint : palette.folio
    }

    private var strokeColor: Color {
        if verified { return palette.verified.opacity(0.65) }
        return isIndigoTone ? palette.accent.opacity(0.55) : palette.structuralRule.opacity(0.65)
    }

    private var textColor: Color {
        if verified { return palette.verified }
        return isIndigoTone ? palette.accent : palette.ink
    }

    var body: some View {
        let tileSize: CGFloat = fontScale == .large ? 40 : 36
        ZStack {
            tileShape
                .fill(fillColor)
            tileShape
                .stroke(strokeColor, lineWidth: 1.0)

            Text("\(value)")
                .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                .foregroundStyle(textColor)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(width: tileSize, height: tileSize)
        .accessibilityLabel("数值 \(value)")
    }

    private var tileShape: AnyShape {
        switch shapeKind {
        case 0:
            return AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        case 1:
            return AnyShape(StudioDiamondShape())
        case 2:
            return AnyShape(Capsule(style: .continuous))
        default:
            return AnyShape(StudioHexagonShape())
        }
    }
}

private struct StudioDiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        let inset: CGFloat = 1.5
        let r = rect.insetBy(dx: inset, dy: inset)
        var path = Path()
        path.move(to: CGPoint(x: r.midX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        path.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.midY))
        path.closeSubpath()
        return path
    }
}

private struct StudioHexagonShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let radius = min(rect.width, rect.height) * 0.48
        var path = Path()
        for i in 0..<6 {
            let angle = CGFloat(i) * (.pi / 3.0) - (.pi / 6.0)
            let pt = CGPoint(x: cx + cos(angle) * radius, y: cy + sin(angle) * radius)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - ====================================================================
// MARK: - INSTRUMENT 2: ENSO DATAFLOW (Type-Adaptive Maybe / Either Pipeline)
// MARK: - ====================================================================

private enum EnsoPipelineMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case maybe
    case either

    var id: String { rawValue }

    var title: String {
        switch self {
        case .maybe: return "Maybe 管道"
        case .either: return "Either 报错传播"
        }
    }

    var typeSignature: String {
        switch self {
        case .maybe: return "Maybe Int"
        case .either: return "Either String Int"
        }
    }
}

private enum EnsoPureMap: String, CaseIterable, Identifiable, Hashable, Sendable {
    case times2
    case plus5
    case absVal
    case square

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .times2: return "(* 2)"
        case .plus5: return "(+ 5)"
        case .absVal: return "abs"
        case .square: return "(^ 2)"
        }
    }

    func apply(_ x: Int) -> Int {
        switch self {
        case .times2: return x * 2
        case .plus5: return x + 5
        case .absVal: return abs(x)
        case .square: return x * x
        }
    }
}

private enum EnsoFlowValue: Equatable {
    case valid(Int)
    case failed(String)

    var isValid: Bool {
        if case .valid = self { return true }
        return false
    }

    func formatted(mode: EnsoPipelineMode) -> String {
        switch (mode, self) {
        case (.maybe, .valid(let v)):
            return "Just \(v)"
        case (.maybe, .failed):
            return "Nothing"
        case (.either, .valid(let v)):
            return "Right \(v)"
        case (.either, .failed(let err)):
            return "Left \"\(err)\""
        }
    }
}

public struct EnsoDataflowLabView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var mode: EnsoPipelineMode = .maybe
    @State private var inputIsPresent: Bool = true
    @State private var inputInt: Int = 12
    @State private var selectedMap: EnsoPureMap = .times2
    @State private var divisor: Int = 2

    /// Monotonic one-shot animation counter for living signal beads along Bézier wires (ZERO idle loop).
    @State private var signalProgress: CGFloat = 0

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900
    }

    // MARK: Pure Monadic Pipeline Evaluation

    private var node1Value: EnsoFlowValue {
        if inputIsPresent {
            return .valid(inputInt)
        }
        return .failed("EmptyInput")
    }

    private var node2Value: EnsoFlowValue {
        switch node1Value {
        case .valid(let x):
            return .valid(selectedMap.apply(x))
        case .failed(let err):
            return .failed(err)
        }
    }

    private var node3Value: EnsoFlowValue {
        switch node2Value {
        case .valid(let x):
            if divisor == 0 {
                return .failed("DivByZero")
            }
            return .valid(x / divisor)
        case .failed(let err):
            return .failed(err)
        }
    }

    private var monadicExpression: String {
        let start = node1Value.formatted(mode: mode)
        let divFn = mode == .maybe ? "safeDiv \(divisor)" : "safeDivE \(divisor)"
        return "\(start) >>= pure . \(selectedMap.haskellCode) >>= \(divFn)"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            modeHeaderBar
            HairlineDivider()
            openDataflowStage
            HairlineDivider()
            monadicCodeSection
        }
        .onChange(of: mode) { _, _ in
            triggerSignalPulse()
        }
        .onChange(of: node3Value) { _, newValue in
            if !newValue.isValid {
                store.markPlaygroundSolved("enso-shortcircuit", xp: 25)
            }
        }
    }

    private func triggerSignalPulse() {
        guard !reduceMotion else { return }
        let next = floor(signalProgress) + 1.0
        withAnimation(.easeOut(duration: 0.65)) {
            signalProgress = next
        }
    }

    // MARK: Header & Mode Switcher

    private var modeHeaderBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                StudioSlidingSegmentedControl(
                    options: EnsoPipelineMode.allCases,
                    selection: $mode,
                    style: .compact,
                    accessibilityTitle: "选择效应管道类型",
                    title: \.title
                )

                Spacer(minLength: 8)

                quickExperimentButton
            }

            VStack(alignment: .leading, spacing: 10) {
                StudioSlidingSegmentedControl(
                    options: EnsoPipelineMode.allCases,
                    selection: $mode,
                    style: .fullWidth,
                    accessibilityTitle: "选择效应管道类型",
                    title: \.title
                )
                quickExperimentButton
            }
        }
    }

    private var quickExperimentButton: some View {
        let isShortCircuited = !node3Value.isValid
        return Button {
            StudioHaptics.impact()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                if isShortCircuited {
                    inputIsPresent = true
                    divisor = 2
                } else {
                    divisor = 0
                }
            }
            triggerSignalPulse()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isShortCircuited ? "arrow.counterclockwise" : "bolt.slash")
                    .font(.caption.weight(.semibold))
                Text(isShortCircuited ? "恢复通路 (d = 2)" : "触发除零短路 (d = 0)")
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: isShortCircuited ? palette.verified : palette.fault))
    }

    // MARK: Open 4-Node Visual Dataflow Stage (Zero Outer Nested Card)

    private var openDataflowStage: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("4 节点实时数据流")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                EditorialBadge(mode.typeSignature, tone: .neutral)

                Spacer()

                if node3Value.isValid {
                    EditorialBadge("通路求值", tone: .verified, systemImage: "checkmark.circle.fill")
                } else {
                    EditorialBadge("短路传播", tone: .fault, systemImage: "exclamationmark.triangle.fill")
                }
            }

            if isWideLandscape {
                ensoFourColumnGraph
            } else {
                ensoTwoByTwoGraph
            }
        }
    }

    private var ensoNodeHeight: CGFloat {
        fontScale == .large ? 276 : 254
    }

    private var ensoFourColumnGraph: some View {
        let nodeGap: CGFloat = 24
        let h = ensoNodeHeight
        return HStack(alignment: .top, spacing: nodeGap) {
            ensoNode1.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            ensoNode2.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            ensoNode3.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            ensoNode4.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
        }
        .background {
            GeometryReader { proxy in
                let nodeWidth = max(120, (proxy.size.width - nodeGap * 3) / 4.0)
                EnsoWireCanvas(
                    isFourColumn: true,
                    nodeWidth: nodeWidth,
                    nodeHeight: h,
                    nodeGap: nodeGap,
                    rowGap: 0,
                    wire1Valid: node1Value.isValid,
                    wire2Valid: node2Value.isValid,
                    wire3Valid: node3Value.isValid,
                    palette: palette,
                    signalProgress: signalProgress
                )
            }
            .allowsHitTesting(false)
        }
    }

    private var ensoTwoByTwoGraph: some View {
        let nodeGap: CGFloat = 22
        let rowGap: CGFloat = 42
        let h = ensoNodeHeight
        return VStack(alignment: .leading, spacing: rowGap) {
            HStack(alignment: .top, spacing: nodeGap) {
                ensoNode1.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
                ensoNode2.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            }
            HStack(alignment: .top, spacing: nodeGap) {
                ensoNode3.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
                ensoNode4.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            }
        }
        .background {
            GeometryReader { proxy in
                let nodeWidth = max(140, (proxy.size.width - nodeGap) / 2.0)
                EnsoWireCanvas(
                    isFourColumn: false,
                    nodeWidth: nodeWidth,
                    nodeHeight: h,
                    nodeGap: nodeGap,
                    rowGap: rowGap,
                    wire1Valid: node1Value.isValid,
                    wire2Valid: node2Value.isValid,
                    wire3Valid: node3Value.isValid,
                    palette: palette,
                    signalProgress: signalProgress
                )
            }
            .allowsHitTesting(false)
        }
    }

    private var ensoNode1: some View {
        let validTitle = mode == .maybe ? "Just" : "Right"
        let failTitle = mode == .maybe ? "Nothing" : "Left"

        return ensoNodeShell(
            index: "01",
            title: "输入",
            isShortCircuited: !node1Value.isValid,
            isTerminalSuccess: false,
            preview: node1Value.formatted(mode: mode),
            previewTone: node1Value.isValid ? .accent : .fault
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ensoMiniToggle(title: validTitle, active: inputIsPresent, tone: .accent) {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            inputIsPresent = true
                        }
                        triggerSignalPulse()
                    }
                    ensoMiniToggle(title: failTitle, active: !inputIsPresent, tone: .fault) {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            inputIsPresent = false
                        }
                        triggerSignalPulse()
                    }
                }

                StudioPrecisionScrubber(
                    label: "Int",
                    valueText: "\(inputInt)",
                    value: $inputInt,
                    range: -6...18,
                    accentColor: palette.accent,
                    isDisabled: !inputIsPresent,
                    accessibilityLabel: "输入整数值"
                ) { _ in
                    triggerSignalPulse()
                }
            }
        }
    }

    private var ensoNode2: some View {
        let shortCircuited = !node1Value.isValid
        return ensoNodeShell(
            index: "02",
            title: "纯映射 fmap",
            isShortCircuited: shortCircuited,
            isTerminalSuccess: false,
            preview: node2Value.formatted(mode: mode),
            previewTone: node2Value.isValid ? .accent : .fault
        ) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)], spacing: 5) {
                ForEach(EnsoPureMap.allCases) { fn in
                    let selected = selectedMap == fn
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            selectedMap = fn
                        }
                        triggerSignalPulse()
                    } label: {
                        Text(fn.haskellCode)
                            .font(EditorialFonts.scaledCode(12, weight: selected ? .bold : .medium, scale: fontScale))
                            .foregroundStyle(selected ? palette.accentForeground : palette.ink)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(selected ? palette.accent : palette.codeWell)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(selected ? palette.accent : palette.hairline, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .opacity(shortCircuited ? 0.52 : 1.0)
                    .accessibilityLabel("选择映射函数 \(fn.haskellCode)")
                }
            }
        }
    }

    private var ensoNode3: some View {
        let upstreamFailed = !node2Value.isValid
        let localFailed = !upstreamFailed && divisor == 0

        return ensoNodeShell(
            index: "03",
            title: "安全绑定 >>=",
            isShortCircuited: upstreamFailed || localFailed,
            isTerminalSuccess: false,
            preview: node3Value.formatted(mode: mode),
            previewTone: node3Value.isValid ? .accent : .fault
        ) {
            VStack(alignment: .leading, spacing: 8) {
                StudioPrecisionScrubber(
                    label: "safeDiv",
                    valueText: divisor == 0 ? "d = 0 !" : "d = \(divisor)",
                    value: $divisor,
                    range: 0...6,
                    accentColor: divisor == 0 ? palette.fault : palette.accent,
                    isDisabled: upstreamFailed,
                    accessibilityLabel: "除数参数"
                ) { _ in
                    triggerSignalPulse()
                }

                Text(upstreamFailed ? "上游已短路，自动跳过" : (divisor == 0 ? "除数为 0 → 触发短路" : "整除安全返回"))
                    .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(localFailed || upstreamFailed ? palette.fault : palette.mutedInk)
                    .lineLimit(1)
            }
        }
    }

    private var ensoNode4: some View {
        let isValid = node3Value.isValid
        return ensoNodeShell(
            index: "04",
            title: "输出",
            isShortCircuited: !isValid,
            isTerminalSuccess: isValid,
            preview: mode.typeSignature,
            previewTone: .neutral
        ) {
            VStack(alignment: .leading, spacing: 8) {
                Text(node3Value.formatted(mode: mode))
                    .font(EditorialFonts.scaledCode(17, weight: .bold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isValid ? palette.verified : palette.fault)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Text(isValid ? "管道求值成功，结果安全封装在容器内。" : "错误值沿 >>= 短路传递，无需异常捕获。")
                    .font(EditorialFonts.scaled(11.5, weight: .regular, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ensoNodeShell<Content: View>(
        index: String,
        title: String,
        isShortCircuited: Bool,
        isTerminalSuccess: Bool,
        preview: String,
        previewTone: EditorialBadgeTone,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let borderColor: Color = {
            if isShortCircuited { return palette.fault.opacity(0.48) }
            if isTerminalSuccess { return palette.verified.opacity(0.55) }
            return palette.hairline
        }()

        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(index)
                        .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isShortCircuited ? palette.fault : (isTerminalSuccess ? palette.verified : palette.accent))

                    Text(title)
                        .font(EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                content()
                Spacer(minLength: 0)
            }
            .padding(13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isShortCircuited ? palette.antiPatternSurface : (isTerminalSuccess ? palette.idiomaticSurface : palette.folio))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isShortCircuited || isTerminalSuccess ? 1.05 : 0.7)
            )

            // Signature Enso Live Data Preview Pill directly beneath every node
            HStack(spacing: 5) {
                Circle()
                    .fill(previewDotColor(for: previewTone))
                    .frame(width: 5.5, height: 5.5)

                Text(preview)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(previewTextColor(for: previewTone))
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .center)
            .background(
                Capsule(style: .continuous)
                    .fill(previewBackgroundColor(for: previewTone))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(previewBorderColor(for: previewTone), lineWidth: 0.65)
            )
        }
    }

    private func previewDotColor(for tone: EditorialBadgeTone) -> Color {
        switch tone {
        case .accent: return palette.accent
        case .fault, .warn: return palette.fault
        case .verified: return palette.verified
        case .neutral: return palette.mutedInk
        }
    }

    private func previewTextColor(for tone: EditorialBadgeTone) -> Color {
        switch tone {
        case .accent: return palette.accent
        case .fault, .warn: return palette.fault
        case .verified: return palette.verified
        case .neutral: return palette.secondaryInk
        }
    }

    private func previewBackgroundColor(for tone: EditorialBadgeTone) -> Color {
        switch tone {
        case .accent: return palette.accentTint
        case .fault, .warn: return palette.faultTint
        case .verified: return palette.verifiedTint
        case .neutral: return palette.linen
        }
    }

    private func previewBorderColor(for tone: EditorialBadgeTone) -> Color {
        switch tone {
        case .accent: return palette.accent.opacity(0.28)
        case .fault, .warn: return palette.fault.opacity(0.32)
        case .verified: return palette.verified.opacity(0.32)
        case .neutral: return palette.hairline
        }
    }

    private func ensoMiniToggle(
        title: String,
        active: Bool,
        tone: EditorialBadgeTone,
        action: @escaping () -> Void
    ) -> some View {
        let activeColor = tone == .fault ? palette.fault : palette.accent
        return Button(action: action) {
            Text(title)
                .font(EditorialFonts.scaledCode(11.5, weight: active ? .bold : .medium, scale: fontScale))
                .foregroundStyle(active ? palette.accentForeground : palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(active ? activeColor : palette.codeWell)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(active ? activeColor : palette.hairline, lineWidth: 0.7)
                )
        }
        .buttonStyle(StudioTactileButtonStyle())
    }

    // MARK: Open Monadic Expression Section

    private var monadicCodeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("实时单子绑定表达式")
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)

                Spacer()

                Text(mode == .maybe ? "Monad Maybe" : "Monad (Either String)")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text(HaskellSyntaxHighlighter.highlight(monadicExpression, onDarkWell: palette.isDark))
                        .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: true, vertical: false)

                    Text("-- => \(node3Value.formatted(mode: mode))")
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(node3Value.isValid ? palette.verified : palette.fault)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(HaskellSyntaxHighlighter.highlight(monadicExpression, onDarkWell: palette.isDark))
                        .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("-- => \(node3Value.formatted(mode: mode))")
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(node3Value.isValid ? palette.verified : palette.fault)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(palette.codeWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.75)
            )
        }
    }
}

/// Animatable single-canvas cubic Bézier wire layer with living one-shot signal propagation beads.
/// Strictly zero idle loop: renders luminous beads ONLY while `signalProgress` is animating between integers.
private struct EnsoWireCanvas: View, Animatable {
    let isFourColumn: Bool
    let nodeWidth: CGFloat
    let nodeHeight: CGFloat
    let nodeGap: CGFloat
    let rowGap: CGFloat
    let wire1Valid: Bool
    let wire2Valid: Bool
    let wire3Valid: Bool
    let palette: EditorialPalette
    var signalProgress: CGFloat

    var animatableData: CGFloat {
        get { signalProgress }
        set { signalProgress = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            let portYOffset = (nodeHeight - 36) * 0.5
            let rawFrac = signalProgress - floor(signalProgress)
            let isPulsing = rawFrac > 0.002 && rawFrac < 0.998

            let wire1Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.00, end: 0.40) : nil
            let wire2Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.30, end: 0.70) : nil
            let wire3Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.60, end: 1.00) : nil

            if isFourColumn {
                let y = portYOffset

                // Wire 1: Node 1 -> Node 2
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: y),
                    to: CGPoint(x: nodeWidth + nodeGap, y: y),
                    wireColor: wire1Valid ? palette.accent : palette.fault,
                    beadColor: wire1Valid ? palette.accent : palette.fault,
                    dashed: !wire1Valid,
                    pulseT: wire1Pulse
                )

                // Wire 2: Node 2 -> Node 3
                let x2Start = nodeWidth * 2 + nodeGap
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: x2Start, y: y),
                    to: CGPoint(x: x2Start + nodeGap, y: y),
                    wireColor: wire2Valid ? palette.accent : palette.fault,
                    beadColor: wire2Valid ? palette.accent : palette.fault,
                    dashed: !wire2Valid,
                    pulseT: wire2Pulse
                )

                // Wire 3: Node 3 -> Node 4
                let x3Start = nodeWidth * 3 + nodeGap * 2
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: x3Start, y: y),
                    to: CGPoint(x: x3Start + nodeGap, y: y),
                    wireColor: wire3Valid ? palette.verified : palette.fault,
                    beadColor: wire3Valid ? palette.accent : palette.fault,
                    dashed: !wire3Valid,
                    pulseT: wire3Pulse
                )
            } else {
                let yRow1 = portYOffset
                let yRow2 = nodeHeight + rowGap + portYOffset

                // Node 1 -> Node 2
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: yRow1),
                    to: CGPoint(x: nodeWidth + nodeGap, y: yRow1),
                    wireColor: wire1Valid ? palette.accent : palette.fault,
                    beadColor: wire1Valid ? palette.accent : palette.fault,
                    dashed: !wire1Valid,
                    pulseT: wire1Pulse
                )

                // S-Curve: Node 2 bottom-center -> Node 3 top-center
                let sStart = CGPoint(x: nodeWidth * 1.5 + nodeGap, y: nodeHeight + 6)
                let sEnd = CGPoint(x: nodeWidth * 0.5, y: nodeHeight + rowGap - 6)
                drawSCurveWire(
                    in: &context,
                    from: sStart,
                    to: sEnd,
                    wireColor: wire2Valid ? palette.accent : palette.fault,
                    beadColor: wire2Valid ? palette.accent : palette.fault,
                    dashed: !wire2Valid,
                    pulseT: wire2Pulse
                )

                // Node 3 -> Node 4
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: yRow2),
                    to: CGPoint(x: nodeWidth + nodeGap, y: yRow2),
                    wireColor: wire3Valid ? palette.verified : palette.fault,
                    beadColor: wire3Valid ? palette.accent : palette.fault,
                    dashed: !wire3Valid,
                    pulseT: wire3Pulse
                )
            }
        }
    }

    private func segmentProgress(_ phase: CGFloat, start: CGFloat, end: CGFloat) -> CGFloat? {
        guard phase >= start && phase <= end else { return nil }
        return (phase - start) / max(0.001, end - start)
    }

    private func drawHorizontalWire(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        wireColor: Color,
        beadColor: Color,
        dashed: Bool,
        pulseT: CGFloat?
    ) {
        let midX = (start.x + end.x) * 0.5
        let c1 = CGPoint(x: midX, y: start.y)
        let c2 = CGPoint(x: midX, y: end.y)
        drawCubicWire(
            in: &context,
            p0: start,
            c1: c1,
            c2: c2,
            p3: end,
            wireColor: wireColor,
            beadColor: beadColor,
            dashed: dashed,
            pulseT: pulseT
        )
    }

    private func drawSCurveWire(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        wireColor: Color,
        beadColor: Color,
        dashed: Bool,
        pulseT: CGFloat?
    ) {
        let midY = (start.y + end.y) * 0.5
        let c1 = CGPoint(x: start.x, y: midY)
        let c2 = CGPoint(x: end.x, y: midY)
        drawCubicWire(
            in: &context,
            p0: start,
            c1: c1,
            c2: c2,
            p3: end,
            wireColor: wireColor,
            beadColor: beadColor,
            dashed: dashed,
            pulseT: pulseT
        )
    }

    private func drawCubicWire(
        in context: inout GraphicsContext,
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint,
        wireColor: Color,
        beadColor: Color,
        dashed: Bool,
        pulseT: CGFloat?
    ) {
        var path = Path()
        path.move(to: p0)
        path.addCurve(to: p3, control1: c1, control2: c2)

        let style = dashed
            ? StrokeStyle(lineWidth: 2.0, lineCap: .round, dash: [5, 4])
            : StrokeStyle(lineWidth: 2.25, lineCap: .round)
        context.stroke(path, with: .color(wireColor.opacity(0.88)), style: style)

        // Clean socket dots
        let r: CGFloat = 3.2
        context.fill(Path(ellipseIn: CGRect(x: p0.x - r, y: p0.y - r, width: r * 2, height: r * 2)), with: .color(wireColor))
        context.fill(Path(ellipseIn: CGRect(x: p3.x - r, y: p3.y - r, width: r * 2, height: r * 2)), with: .color(wireColor))

        // Living luminous signal bead gliding along the exact cubic Bézier trajectory
        if let t = pulseT {
            let edgeFade = Double(sin(min(max(t, 0), 1) * .pi))

            // Tapered luminous trail
            let trailSteps = 7
            let trailSpan: CGFloat = 0.34
            for i in 0..<trailSteps {
                let f0 = max(0, t - trailSpan * CGFloat(trailSteps - i) / CGFloat(trailSteps))
                let f1 = max(0, t - trailSpan * CGFloat(trailSteps - i - 1) / CGFloat(trailSteps))
                guard f1 > f0 else { continue }
                var seg = Path()
                seg.move(to: cubicBezierPoint(t: f0, p0: p0, c1: c1, c2: c2, p3: p3))
                seg.addLine(to: cubicBezierPoint(t: f1, p0: p0, c1: c1, c2: c2, p3: p3))
                let ratio = Double(i + 1) / Double(trailSteps)
                context.stroke(
                    seg,
                    with: .color(beadColor.opacity(0.75 * ratio * max(0.35, edgeFade))),
                    style: StrokeStyle(lineWidth: 2.6 + CGFloat(ratio) * 1.4, lineCap: .round)
                )
            }

            let head = cubicBezierPoint(t: t, p0: p0, c1: c1, c2: c2, p3: p3)

            // Restrained luminous halo (zero harsh glare)
            let haloR: CGFloat = 7.2
            context.fill(
                Path(ellipseIn: CGRect(x: head.x - haloR, y: head.y - haloR, width: haloR * 2, height: haloR * 2)),
                with: .color(beadColor.opacity(0.22 * max(0.35, edgeFade)))
            )

            // Crisp solid signal bead
            let coreR: CGFloat = 3.8
            context.fill(
                Path(ellipseIn: CGRect(x: head.x - coreR, y: head.y - coreR, width: coreR * 2, height: coreR * 2)),
                with: .color(beadColor)
            )

            // Crisp center pinpoint
            let pinR: CGFloat = 1.5
            context.fill(
                Path(ellipseIn: CGRect(x: head.x - pinR, y: head.y - pinR, width: pinR * 2, height: pinR * 2)),
                with: .color(palette.accentForeground.opacity(0.92))
            )
        }
    }

    private func cubicBezierPoint(
        t: CGFloat,
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint
    ) -> CGPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t
        let x = uuu * p0.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + ttt * p3.x
        let y = uuu * p0.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + ttt * p3.y
        return CGPoint(x: x, y: y)
    }
}

// MARK: - ====================================================================
// MARK: - INSTRUMENT 3: STRUDEL / TIDAL RHYTHM (OP-1 Pure-Function Sequencer)
// MARK: - ====================================================================

private enum RhythmVoice: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case kick = 0
    case snare = 1
    case hat = 2
    case rim = 3

    var id: Int { rawValue }

    var codeLabel: String {
        switch self {
        case .kick: return "bd"
        case .snare: return "sn"
        case .hat: return "hh"
        case .rim: return "rm"
        }
    }

    var chineseName: String {
        switch self {
        case .kick: return "底鼓"
        case .snare: return "军鼓"
        case .hat: return "踩镲"
        case .rim: return "木鱼"
        }
    }

    /// The 3 primary accent brushes for direct radial wheel editing.
    static let wheelBrushes: [RhythmVoice] = [.kick, .snare, .rim]
}

private enum StrudelPreset: String, CaseIterable, Identifiable, Hashable, Sendable {
    case classic
    case syncopated
    case minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "四拍脉冲"
        case .syncopated: return "切分律动"
        case .minimal: return "极简织体"
        }
    }

    var tidalPattern: String {
        switch self {
        case .classic: return "bd hh sn hh [bd,hh] hh sn hh"
        case .syncopated: return "bd ~ hh ~ sn ~ hh bd ~ hh bd ~ sn ~ hh sn"
        case .minimal: return "bd ~ ~ hh ~ ~ sn ~ ~ hh bd ~ hh ~ sn ~"
        }
    }

    /// 16-step base cycle representation.
    var baseSteps: [Set<RhythmVoice>] {
        switch self {
        case .classic:
            return [
                [.kick], [], [.hat], [],
                [.snare], [], [.hat], [],
                [.kick, .hat], [], [.hat], [],
                [.snare], [], [.hat], []
            ]
        case .syncopated:
            return [
                [.kick], [], [.hat], [],
                [.snare], [], [.hat], [.kick],
                [], [.hat], [.kick], [],
                [.snare], [], [.hat], [.snare]
            ]
        case .minimal:
            return [
                [.kick], [], [], [.hat],
                [], [], [.snare], [],
                [], [.hat], [.kick], [],
                [.hat], [], [.snare], []
            ]
        }
    }
}

private enum StrudelTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case fast2
    case rev
    case every2Rev
    case shift2
    case maskEven
    case euclid5

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .fast2: return "fast 2"
        case .rev: return "rev"
        case .every2Rev: return "every 2 rev"
        case .shift2: return "(2/16 ~>)"
        case .maskEven: return "mask even"
        case .euclid5: return "euclid 5 16"
        }
    }

    var shortCaption: String {
        switch self {
        case .fast2: return "倍速"
        case .rev: return "倒放"
        case .every2Rev: return "偶周倒放"
        case .shift2: return "移相 +2"
        case .maskEven: return "偶步掩码"
        case .euclid5: return "欧几里得"
        }
    }

    func apply(to steps: [Set<RhythmVoice>], cycleIndex: Int) -> [Set<RhythmVoice>] {
        let count = steps.count
        guard count == 16 else { return steps }

        switch self {
        case .fast2:
            return (0..<16).map { i in
                let srcA = (i * 2) % 16
                let srcB = (srcA + 1) % 16
                return steps[srcA].union(steps[srcB])
            }
        case .rev:
            return Array(steps.reversed())
        case .every2Rev:
            return (cycleIndex % 2 == 1) ? Array(steps.reversed()) : steps
        case .shift2:
            return (0..<16).map { i in
                steps[(i - 2 + 16) % 16]
            }
        case .maskEven:
            return (0..<16).map { i in
                (i % 2 == 0) ? steps[i] : []
            }
        case .euclid5:
            // Deterministic Bjorklund Euclidean rhythm E(5, 16) -> steps 0, 3, 6, 10, 13
            let euclidIndices: Set<Int> = [0, 3, 6, 10, 13]
            return (0..<16).map { i in
                var cell = steps[i]
                if euclidIndices.contains(i) {
                    cell.insert(.rim)
                }
                return cell
            }
        }
    }
}

/// Safe, zero-dependency pure-Swift procedural percussion synthesizer (`AVAudioEngine`).
/// Strictly STOPPED by default, initialized lazily only when the user explicitly taps Play,
/// and torn down immediately on Pause / disappear / background / workspace switch.
@MainActor
private final class StudioRhythmAudioEngine {
    private var engine: AVAudioEngine?
    private var playerNodes: [RhythmVoice: AVAudioPlayerNode] = [:]
    private var buffers: [RhythmVoice: AVAudioPCMBuffer] = [:]
    private var isEngineRunning: Bool = false

    func prepareAndStartIfPossible() {
        guard !isEngineRunning else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true, options: [])
        } catch {
            // Gracefully degrade on Simulator or restricted audio routes without stalling UI
        }

        let newEngine = AVAudioEngine()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else {
            return
        }

        var nodes: [RhythmVoice: AVAudioPlayerNode] = [:]
        var synthesized: [RhythmVoice: AVAudioPCMBuffer] = [:]

        for voice in RhythmVoice.allCases {
            let node = AVAudioPlayerNode()
            newEngine.attach(node)
            newEngine.connect(node, to: newEngine.mainMixerNode, format: format)
            nodes[voice] = node
            if let buffer = Self.synthesizeBuffer(for: voice, format: format) {
                synthesized[voice] = buffer
            }
        }

        newEngine.mainMixerNode.outputVolume = 0.55

        do {
            newEngine.prepare()
            try newEngine.start()
            for node in nodes.values {
                node.play()
            }
            self.engine = newEngine
            self.playerNodes = nodes
            self.buffers = synthesized
            self.isEngineRunning = true
        } catch {
            // Simulator without audio device: release cleanly and allow visual-only playback
            newEngine.stop()
            self.engine = nil
            self.playerNodes = [:]
            self.buffers = [:]
            self.isEngineRunning = false
        }
    }

    func trigger(_ voices: Set<RhythmVoice>) {
        guard isEngineRunning, !voices.isEmpty else { return }
        for voice in voices {
            guard let node = playerNodes[voice], let buffer = buffers[voice] else { continue }
            if !node.isPlaying {
                node.play()
            }
            node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        }
    }

    func stopAndRelease() {
        for node in playerNodes.values {
            node.stop()
        }
        engine?.stop()
        engine?.reset()
        engine = nil
        playerNodes.removeAll()
        buffers.removeAll()
        isEngineRunning = false
    }

    private static func synthesizeBuffer(for voice: RhythmVoice, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let duration: Double = {
            switch voice {
            case .kick: return 0.145
            case .snare: return 0.095
            case .hat: return 0.040
            case .rim: return 0.075
            }
        }()
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return nil }
        buffer.frameLength = frameCount
        guard let channel = buffer.floatChannelData?[0] else { return nil }

        var rngState: UInt32 = 0x5EED_1234
        func nextNoise() -> Float {
            rngState = rngState &* 1664525 &+ 1013904223
            let normalized = Float(rngState >> 9) / Float(1 << 23)
            return (normalized * 2.0) - 1.0
        }

        var phase: Double = 0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let sample: Float
            switch voice {
            case .kick:
                let freq = 46.0 + 96.0 * exp(-t * 36.0)
                phase += (2.0 * .pi * freq) / sampleRate
                let env = Float(exp(-t * 24.0))
                sample = sin(Float(phase)) * env * 0.72
            case .snare:
                let env = Float(exp(-t * 38.0))
                let body = sin(Float(2.0 * .pi * 188.0 * t)) * Float(exp(-t * 48.0)) * 0.30
                let noise = nextNoise() * env * 0.36
                sample = body + noise
            case .hat:
                let env = Float(exp(-t * 88.0))
                let shimmer = sin(Float(2.0 * .pi * 6420.0 * t)) * 0.12
                sample = (nextNoise() * 0.22 + shimmer) * env
            case .rim:
                // Minimalist marimba / woodblock chime
                let env = Float(exp(-t * 42.0))
                let f1 = sin(Float(2.0 * .pi * 660.0 * t))
                let f2 = sin(Float(2.0 * .pi * 1320.0 * t)) * 0.25
                sample = (f1 + f2) * env * 0.42
            }
            // Gentle 2ms fade-in prevents clicks
            let fadeIn = Float(min(1.0, t / 0.002))
            channel[i] = sample * fadeIn
        }
        return buffer
    }
}

public struct StrudelRhythmLabView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.isWorkspaceActive) private var isWorkspaceActive
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var preset: StrudelPreset = .classic
    @State private var baseSteps: [Set<RhythmVoice>] = StrudelPreset.classic.baseSteps
    @State private var selectedBrushVoice: RhythmVoice = .kick
    @State private var activeTransforms: [StrudelTransform] = [.every2Rev, .euclid5]
    @State private var bpm: Int = 116
    @State private var isPlaying: Bool = false
    @State private var currentStep: Int = 0
    @State private var currentCycle: Int = 0
    @State private var sweepSteps: CGFloat = 0
    @State private var tappedStepIndex: Int? = nil
    @State private var tapPulseProgress: CGFloat = 0
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var audioEngine = StudioRhythmAudioEngine()

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900
    }

    private var isPatternCustomized: Bool {
        baseSteps != preset.baseSteps
    }

    private var cycle1Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 0)
    }

    private var cycle2Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 1)
    }

    private var activeDisplaySteps: [Set<RhythmVoice>] {
        currentCycle % 2 == 0 ? cycle1Steps : cycle2Steps
    }

    private var formattedBasePattern: String {
        guard isPatternCustomized else {
            return preset.tidalPattern
        }
        let allOddsEmpty = stride(from: 1, to: 16, by: 2).allSatisfy { baseSteps[$0].isEmpty }
        let indices = allOddsEmpty ? Array(stride(from: 0, to: 16, by: 2)) : Array(0..<16)
        return indices.map { idx in
            let cell = baseSteps[idx]
            if cell.isEmpty { return "~" }
            let sorted = cell.sorted { $0.rawValue < $1.rawValue }.map(\.codeLabel)
            if sorted.count == 1 { return sorted[0] }
            return "[\(sorted.joined(separator: ","))]"
        }.joined(separator: " ")
    }

    private var tidalExpression: String {
        let base = "sound \"\(formattedBasePattern)\""
        guard !activeTransforms.isEmpty else { return base }
        let chain = activeTransforms.reversed().map(\.haskellCode).joined(separator: " . ")
        return "\(chain) $ \(base)"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            presetControlHeader
            HairlineDivider()

            if isWideLandscape {
                HStack(alignment: .top, spacing: 24) {
                    wheelInstrumentColumn(wheelDiameter: 274)
                        .frame(width: 318, alignment: .top)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        dualCycleMatrixSection
                        HairlineDivider()
                        transformCombinatorSection
                        HairlineDivider()
                        tidalExpressionSection
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    wheelInstrumentColumn(wheelDiameter: 248)
                    HairlineDivider()
                    dualCycleMatrixSection
                    HairlineDivider()
                    transformCombinatorSection
                    HairlineDivider()
                    tidalExpressionSection
                }
            }
        }
        .onChange(of: preset) { _, newPreset in
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                baseSteps = newPreset.baseSteps
            }
        }
        .onDisappear {
            stopPlayback()
        }
        .onChange(of: isWorkspaceActive) { _, active in
            if !active { stopPlayback() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { stopPlayback() }
        }
        .onChange(of: store.reductionSubmode) { _, mode in
            if mode != .playgrounds { stopPlayback() }
        }
        .onChange(of: store.selectedPlayground) { _, kind in
            if kind != .strudelRhythm { stopPlayback() }
        }
    }

    // MARK: Preset Header

    private var presetControlHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                StudioSlidingSegmentedControl(
                    options: StrudelPreset.allCases,
                    selection: $preset,
                    style: .compact,
                    accessibilityTitle: "选择基础节奏型",
                    title: \.title
                )

                Spacer(minLength: 8)

                if isPatternCustomized {
                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            baseSteps = preset.baseSteps
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.caption2.weight(.semibold))
                            Text("还原预设")
                                .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                        }
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                }

                EditorialBadge(isPlaying ? "C\((currentCycle % 2) + 1) · 播放中" : "已就绪", tone: isPlaying ? .accent : .neutral)
            }

            VStack(alignment: .leading, spacing: 10) {
                StudioSlidingSegmentedControl(
                    options: StrudelPreset.allCases,
                    selection: $preset,
                    style: .fullWidth,
                    accessibilityTitle: "选择基础节奏型",
                    title: \.title
                )

                HStack(spacing: 8) {
                    EditorialBadge(isPlaying ? "C\((currentCycle % 2) + 1) · 播放中" : "已就绪", tone: isPlaying ? .accent : .neutral)
                    Spacer()
                    if isPatternCustomized {
                        Button {
                            StudioHaptics.tap()
                            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                baseSteps = preset.baseSteps
                            }
                        } label: {
                            Text("还原预设")
                                .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    }
                }
            }
        }
    }

    // MARK: Left Column — Enlarged Interactive 16-Step Circular Rhythm Wheel + Hardware Transport

    private func wheelInstrumentColumn(wheelDiameter: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("16 步互动周期环")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                Spacer()
                Text("轻点辐条编排重音")
                    .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            ZStack {
                StrudelCycleWheelCanvas(
                    steps: activeDisplaySteps,
                    activeStep: currentStep,
                    sweepSteps: sweepSteps,
                    isPlaying: isPlaying,
                    tappedStep: tappedStepIndex,
                    tapPulseProgress: tapPulseProgress,
                    brushVoice: selectedBrushVoice,
                    palette: palette
                )
                .frame(width: wheelDiameter, height: wheelDiameter)
                .contentShape(Circle())
                .gesture(
                    SpatialTapGesture()
                        .onEnded { value in
                            handleWheelTap(at: value.location, canvasSize: CGSize(width: wheelDiameter, height: wheelDiameter))
                        }
                )
                .accessibilityLabel("16 步周期环，轻点任意辐条切换节奏重音")

                // Clean open architectural center readout (ZERO concentric bullseyes)
                VStack(spacing: 2) {
                    Text(String(format: "%02d", currentStep + 1))
                        .font(EditorialFonts.scaledCode(28, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isPlaying ? palette.accent : palette.ink)
                        .contentTransition(.numericText())
                    Text("CYCLE \((currentCycle % 2) + 1)")
                        .font(EditorialFonts.scaledCode(10, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, alignment: .center)

            // Tactile voice accent brush selector (kick / snare / rim)
            HStack(spacing: 6) {
                ForEach(RhythmVoice.wheelBrushes) { voice in
                    let isSelected = selectedBrushVoice == voice
                    Button {
                        StudioHaptics.selection()
                        selectedBrushVoice = voice
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(brushSwatchColor(for: voice, selected: isSelected))
                                .frame(width: 6, height: 6)
                            Text(voice.codeLabel)
                                .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale))
                            Text(voice.chineseName)
                                .font(EditorialFonts.scaled(11.5, weight: isSelected ? .semibold : .medium, scale: fontScale))
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.ink)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isSelected ? brushActiveFill(for: voice) : palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(isSelected ? brushActiveFill(for: voice) : palette.hairline, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("画笔音色 \(voice.chineseName) \(voice.codeLabel)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            // Hardware Transport & BPM Strip
            HStack(spacing: 8) {
                tempoStepper
                Spacer(minLength: 4)
                playToggleButton
            }
        }
    }

    private func brushSwatchColor(for voice: RhythmVoice, selected: Bool) -> Color {
        if selected { return palette.accentForeground }
        switch voice {
        case .kick: return palette.ink
        case .snare: return palette.accent
        case .rim: return palette.verified
        case .hat: return palette.secondaryInk
        }
    }

    private func brushActiveFill(for voice: RhythmVoice) -> Color {
        switch voice {
        case .kick: return palette.ink
        case .snare: return palette.accent
        case .rim: return palette.verified
        case .hat: return palette.secondaryInk
        }
    }

    private var tempoStepper: some View {
        HStack(spacing: 1) {
            ForEach([96, 116, 132], id: \.self) { value in
                let selected = bpm == value
                Button {
                    StudioHaptics.selection()
                    bpm = value
                } label: {
                    Text("\(value)")
                        .font(EditorialFonts.scaledCode(11.5, weight: selected ? .bold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(selected ? palette.accent : palette.secondaryInk)
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selected ? palette.accentTint : Color.clear)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("\(value) BPM")
            }

            Text("BPM")
                .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 8)
        }
        .background(Capsule(style: .continuous).fill(palette.folio))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }

    private var playToggleButton: some View {
        Button {
            if isPlaying {
                StudioHaptics.tap()
                stopPlayback()
            } else {
                StudioHaptics.impact()
                startPlayback()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.caption.weight(.bold))
                Text(isPlaying ? "停止" : "试听")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
        .accessibilityLabel(isPlaying ? "停止节拍试听" : "开始试听节拍")
    }

    private func handleWheelTap(at location: CGPoint, canvasSize: CGSize) {
        let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
        let radius = min(canvasSize.width, canvasSize.height) * 0.345
        let dx = location.x - center.x
        let dy = location.y - center.y
        let distance = hypot(dx, dy)

        // Ignore accidental taps inside the center numeric readout
        guard distance >= radius * 0.28 && distance <= min(canvasSize.width, canvasSize.height) * 0.54 else {
            return
        }

        var theta = atan2(Double(dy), Double(dx)) + (.pi * 0.5)
        if theta < 0 {
            theta += 2.0 * .pi
        }
        let stepIndex = Int((theta / (2.0 * .pi) * 16.0).rounded()) % 16

        StudioHaptics.tap()
        tappedStepIndex = stepIndex

        if baseSteps[stepIndex].contains(selectedBrushVoice) {
            baseSteps[stepIndex].remove(selectedBrushVoice)
        } else {
            baseSteps[stepIndex].insert(selectedBrushVoice)
        }

        if !reduceMotion {
            let nextPulse = floor(tapPulseProgress) + 1.0
            withAnimation(.easeOut(duration: 0.42)) {
                tapPulseProgress = nextPulse
            }
        }

        store.markPlaygroundSolved("strudel-compose", xp: 25)
    }

    // MARK: Right Column — Open Dual-Cycle Step Matrix (Zero Heavy Outer Box)

    private var dualCycleMatrixSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("双周期线性步进矩阵")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                Text("Cycle 1 vs Cycle 2")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            cycleMatrixSection(
                label: "CYCLE 1",
                steps: cycle1Steps,
                isActiveCycle: isPlaying && (currentCycle % 2 == 0)
            )

            HairlineDivider()

            cycleMatrixSection(
                label: "CYCLE 2",
                steps: cycle2Steps,
                isActiveCycle: isPlaying && (currentCycle % 2 == 1),
                compact: true
            )
        }
    }

    private func cycleMatrixSection(
        label: String,
        steps: [Set<RhythmVoice>],
        isActiveCycle: Bool,
        compact: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 6) {
            HStack {
                Text(label)
                    .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(isActiveCycle ? palette.accent : palette.mutedInk)
                Spacer()
                if activeTransforms.contains(.every2Rev) && label == "CYCLE 2" {
                    Text("every 2 rev 生效 · 镜像倒放")
                        .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.accent)
                }
            }

            ForEach(RhythmVoice.allCases) { voice in
                HStack(spacing: 6) {
                    Text(voice.codeLabel)
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 22, alignment: .leading)

                    HStack(spacing: 3) {
                        ForEach(0..<16, id: \.self) { stepIdx in
                            let hasHit = steps[stepIdx].contains(voice)
                            let isPlayhead = isActiveCycle && currentStep == stepIdx
                            let isQuarterBeat = stepIdx % 4 == 0

                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(cellFill(hasHit: hasHit, isPlayhead: isPlayhead, voice: voice))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                        .strokeBorder(
                                            isPlayhead
                                                ? palette.accent
                                                : (isQuarterBeat && !hasHit ? palette.structuralRule.opacity(0.35) : palette.hairline.opacity(0.75)),
                                            lineWidth: isPlayhead ? 1.1 : 0.5
                                        )
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: compact ? 13 : 18)
                        }
                    }
                }
            }
        }
    }

    private func cellFill(hasHit: Bool, isPlayhead: Bool, voice: RhythmVoice) -> Color {
        if hasHit {
            if isPlayhead {
                return palette.accent
            }
            switch voice {
            case .kick:
                return palette.ink.opacity(palette.isDark ? 0.88 : 0.86)
            case .snare:
                return palette.accent.opacity(palette.isDark ? 0.78 : 0.82)
            case .hat:
                return palette.secondaryInk.opacity(palette.isDark ? 0.62 : 0.55)
            case .rim:
                return palette.verified.opacity(palette.isDark ? 0.78 : 0.75)
            }
        }
        return isPlayhead ? palette.accentTint : palette.codeWell
    }

    // MARK: Right Column — Open Composable Pure Transforms Dock

    private var transformCombinatorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("纯函数节奏变换器")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                Button {
                    StudioHaptics.tap()
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        activeTransforms.removeAll()
                    }
                } label: {
                    Text("清空变换")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                }
                .buttonStyle(EditorialGhostButtonStyle())
                .disabled(activeTransforms.isEmpty)
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(StrudelTransform.allCases) { transform in
                    let isActive = activeTransforms.contains(transform)

                    Button {
                        toggleTransform(transform)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "plus.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isActive ? palette.accentForeground : palette.accent)

                            Text(transform.haskellCode)
                                .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(isActive ? palette.accentForeground : palette.ink)

                            Text(transform.shortCaption)
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(isActive ? palette.accentForeground.opacity(0.85) : palette.mutedInk)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isActive ? palette.accent : palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isActive ? palette.accent : palette.hairline, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("切换纯函数变换 \(transform.haskellCode)")
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Right Column — Live Tidal / Haskell Expression Well

    private var tidalExpressionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("实时 TidalCycles / Haskell 表达式")
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)

                Spacer()

                Text("Pattern ControlMap")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            Text(HaskellSyntaxHighlighter.highlight(tidalExpression, onDarkWell: palette.isDark))
                .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.codeWell)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                )
        }
    }

    // MARK: Pure Evaluation & Playback Lifecycle

    private func evaluateCycle(index: Int) -> [Set<RhythmVoice>] {
        var steps = baseSteps
        for transform in activeTransforms {
            steps = transform.apply(to: steps, cycleIndex: index)
        }
        return steps
    }

    private func toggleTransform(_ transform: StrudelTransform) {
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if let existing = activeTransforms.firstIndex(of: transform) {
                activeTransforms.remove(at: existing)
            } else {
                activeTransforms.append(transform)
            }
        }
        if activeTransforms.count >= 2 {
            store.markPlaygroundSolved("strudel-compose", xp: 25)
        }
    }

    private func startPlayback() {
        stopPlayback()
        audioEngine.prepareAndStartIfPossible()
        isPlaying = true
        currentStep = 0
        currentCycle = 0
        sweepSteps = 0

        stepTask = Task { @MainActor in
            var totalSteps = 0
            while !Task.isCancelled && isPlaying {
                let step = totalSteps % 16
                let cycle = totalSteps / 16
                currentStep = step
                currentCycle = cycle

                let steps = evaluateCycle(index: cycle)
                audioEngine.trigger(steps[step])

                let stepSeconds = 60.0 / Double(max(bpm, 60)) / 4.0
                if !reduceMotion {
                    withAnimation(.linear(duration: stepSeconds)) {
                        sweepSteps = CGFloat(totalSteps + 1)
                    }
                } else {
                    sweepSteps = CGFloat(totalSteps)
                }

                let sleepNanos = UInt64(stepSeconds * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepNanos)
                guard !Task.isCancelled else { break }

                totalSteps += 1
            }
        }
    }

    private func stopPlayback() {
        stepTask?.cancel()
        stepTask = nil
        isPlaying = false
        sweepSteps = CGFloat(currentStep)
        audioEngine.stopAndRelease()
    }
}

/// Interactive OP-1 inspired 16-step radial sequencer canvas (single crisp perimeter 16-gon rail, ZERO concentric bullseyes).
/// Smooth continuous rotating sweep hand while playing; strictly stopped and zero idle CPU when paused.
private struct StrudelCycleWheelCanvas: View, Animatable {
    let steps: [Set<RhythmVoice>]
    let activeStep: Int
    var sweepSteps: CGFloat
    let isPlaying: Bool
    let tappedStep: Int?
    var tapPulseProgress: CGFloat
    let brushVoice: RhythmVoice
    let palette: EditorialPalette

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(sweepSteps, tapPulseProgress) }
        set {
            sweepSteps = newValue.first
            tapPulseProgress = newValue.second
        }
    }

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let half = min(size.width, size.height) * 0.5
            let radius = min(size.width, size.height) * 0.345

            // Single delicate outer architectural 16-gon rail (ZERO concentric bullseye rings)
            var rail = Path()
            for i in 0..<16 {
                let angle = (Double(i) / 16.0) * 2.0 * .pi - (.pi * 0.5)
                let pt = CGPoint(
                    x: center.x + CGFloat(cos(angle)) * radius,
                    y: center.y + CGFloat(sin(angle)) * radius
                )
                if i == 0 { rail.move(to: pt) } else { rail.addLine(to: pt) }
            }
            rail.closeSubpath()
            context.stroke(rail, with: .color(palette.hairline), lineWidth: 1.05)

            // Crisp luminous rotating sweep wedge + hand (ONLY while playing; zero idle motion)
            let handAngle = (Double(isPlaying ? sweepSteps : CGFloat(activeStep)) / 16.0) * 2.0 * .pi - (.pi * 0.5)
            if isPlaying {
                let trailArcRadians = (2.0 * .pi) / 16.0 * 1.45
                let wedgeSteps = 8
                for s in 0..<wedgeSteps {
                    let frac0 = Double(s) / Double(wedgeSteps)
                    let frac1 = Double(s + 1) / Double(wedgeSteps)
                    let a0 = handAngle - trailArcRadians * (1.0 - frac0)
                    let a1 = handAngle - trailArcRadians * (1.0 - frac1)

                    var slice = Path()
                    let innerStart = radius * 0.48
                    let outerEnd = radius - 2
                    slice.move(to: CGPoint(x: center.x + CGFloat(cos(a0)) * innerStart, y: center.y + CGFloat(sin(a0)) * innerStart))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a0)) * outerEnd, y: center.y + CGFloat(sin(a0)) * outerEnd))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * outerEnd, y: center.y + CGFloat(sin(a1)) * outerEnd))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * innerStart, y: center.y + CGFloat(sin(a1)) * innerStart))
                    slice.closeSubpath()

                    context.fill(slice, with: .color(palette.accent.opacity(0.13 * frac1)))
                }
            }

            // 16 discrete interactive radial step spokes & voice nodes
            let tapFrac = tapPulseProgress - floor(tapPulseProgress)
            let hasTapPulse = tapFrac > 0.002 && tapFrac < 0.998

            for i in 0..<16 {
                let angle = (Double(i) / 16.0) * 2.0 * .pi - (.pi * 0.5)
                let cosA = CGFloat(cos(angle))
                let sinA = CGFloat(sin(angle))
                let isQuarter = (i % 4 == 0)
                let isCurrent = isPlaying && (i == activeStep)
                let voices = steps[i]

                let innerR = radius - (isQuarter ? 13 : 7.5)
                let outerR = radius + (voices.isEmpty ? 5 : 13)
                let p0 = CGPoint(x: center.x + cosA * innerR, y: center.y + sinA * innerR)
                let p1 = CGPoint(x: center.x + cosA * outerR, y: center.y + sinA * outerR)

                var tick = Path()
                tick.move(to: p0)
                tick.addLine(to: p1)

                let strokeColor: Color = {
                    if isCurrent { return palette.accent }
                    if voices.contains(.kick) { return palette.ink }
                    if voices.contains(.snare) { return palette.accent.opacity(0.86) }
                    if voices.contains(.rim) { return palette.verified }
                    if voices.contains(.hat) { return palette.secondaryInk }
                    return isQuarter ? palette.structuralRule.opacity(0.65) : palette.hairline
                }()

                let lineWidth: CGFloat = isCurrent ? 3.8 : (voices.isEmpty ? (isQuarter ? 1.5 : 1.0) : 3.0)
                context.stroke(tick, with: .color(strokeColor), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                // Perimeter step marker block (larger & more tactile for interactive beats)
                let nodeCenter = CGPoint(x: center.x + cosA * radius, y: center.y + sinA * radius)
                if !voices.isEmpty || isCurrent {
                    let nodeR: CGFloat = isCurrent ? 5.2 : 3.6
                    let rect = CGRect(x: nodeCenter.x - nodeR, y: nodeCenter.y - nodeR, width: nodeR * 2, height: nodeR * 2)
                    context.fill(Path(roundedRect: rect, cornerRadius: 2.2), with: .color(strokeColor))
                } else {
                    let dotR: CGFloat = isQuarter ? 2.2 : 1.6
                    let rect = CGRect(x: nodeCenter.x - dotR, y: nodeCenter.y - dotR, width: dotR * 2, height: dotR * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(palette.structuralRule.opacity(isQuarter ? 0.55 : 0.35)))
                }

                // Subtle one-shot radial selection pulse on tapped spoke
                if hasTapPulse, let tapped = tappedStep, tapped == i {
                    let pulseColor: Color = {
                        switch brushVoice {
                        case .kick: return palette.ink
                        case .snare: return palette.accent
                        case .rim: return palette.verified
                        case .hat: return palette.secondaryInk
                        }
                    }()
                    let pulseR = 6.0 + 13.0 * tapFrac
                    let fade = Double(1.0 - tapFrac)
                    let pulseRect = CGRect(x: nodeCenter.x - pulseR, y: nodeCenter.y - pulseR, width: pulseR * 2, height: pulseR * 2)
                    context.stroke(
                        Path(ellipseIn: pulseRect),
                        with: .color(pulseColor.opacity(0.55 * fade)),
                        style: StrokeStyle(lineWidth: 1.8 * CGFloat(fade) + 0.4)
                    )
                }

                // Cardinal step labels (01, 05, 09, 13) cleanly inside canvas bounds
                if isQuarter {
                    let labelR = min(radius + 23.0, half - 14.0)
                    let labelPos = CGPoint(x: center.x + cosA * labelR, y: center.y + sinA * labelR)
                    let labelText = Text(String(format: "%02d", i + 1))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(isCurrent ? palette.accent : palette.mutedInk)
                    context.draw(labelText, at: labelPos, anchor: .center)
                }
            }

            // Crisp single Indigo sweep hand needle pointing to active orbital angle
            let needleStart = CGPoint(
                x: center.x + CGFloat(cos(handAngle)) * (radius * 0.46),
                y: center.y + CGFloat(sin(handAngle)) * (radius * 0.46)
            )
            let needleEnd = CGPoint(
                x: center.x + CGFloat(cos(handAngle)) * (radius + (isPlaying ? 3.0 : -11.0)),
                y: center.y + CGFloat(sin(handAngle)) * (radius + (isPlaying ? 3.0 : -11.0))
            )
            var needle = Path()
            needle.move(to: needleStart)
            needle.addLine(to: needleEnd)
            context.stroke(
                needle,
                with: .color(isPlaying ? palette.accent : palette.mutedInk.opacity(0.55)),
                style: StrokeStyle(lineWidth: isPlaying ? 2.4 : 1.8, lineCap: .round)
            )

            if isPlaying {
                let tipR: CGFloat = 3.6
                context.fill(
                    Path(ellipseIn: CGRect(x: needleEnd.x - tipR, y: needleEnd.y - tipR, width: tipR * 2, height: tipR * 2)),
                    with: .color(palette.accent)
                )
            }
        }
    }
}
