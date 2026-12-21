import AVFoundation
import Observation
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
///   3. Strudel Rhythm (Single Signature 16-Step Radial Wheel + Safe Native Percussion Synth)
public struct InteractivePlaygroundsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// Quantized to 24pt increments via `.onGeometryChange` so scrolling never triggers layout cascades.
    @State private var quantizedWidth: CGFloat = 0

    public init() {}

    public var body: some View {
        let horizontalInset: CGFloat = horizontalSizeClass == .regular ? 28 : 16

        ZStack {
            StudioCanvasBackdrop()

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
                }
                .frame(maxWidth: 1120, alignment: .leading)
                .padding(.horizontal, horizontalInset)
                .padding(.top, 18)
                .padding(.bottom, 48)
                .frame(maxWidth: .infinity, alignment: .center)
                .studioArchitecturalSettle(store.selectedPlayground)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                let raw = proxy.size.width
                guard raw.isFinite, raw > 0 else { return 0 }
                return (raw / 24.0).rounded() * 24.0
            } action: { newWidth in
                if newWidth > 0, quantizedWidth != newWidth {
                    quantizedWidth = newWidth
                }
            }
            .environment(\.studioPlaygroundWidth, quantizedWidth)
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

/// Braun / Teenage Engineering inspired precision hardware ruler scrubber.
/// Uses directional-intent `DragGesture(minimumDistance: 4)` so vertical `ScrollView` swipes
/// are never hijacked, paired with direct `SpatialTapGesture` tick snapping, crisp spring thumb
/// expansion, numeric detent bounce, >=44pt touch target, and full VoiceOver support.
private struct StudioPrecisionScrubber: View {
    private enum ScrubDragIntent {
        case undecided
        case horizontal
        case vertical
    }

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
    @State private var dragIntent: ScrubDragIntent = .undecided
    @State private var trackContainerWidth: CGFloat = 160
    @State private var detentBounceCount: Int = 0

    private var span: Int {
        max(1, range.upperBound - range.lowerBound)
    }

    private var normalizedFraction: CGFloat {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return CGFloat(clamped - range.lowerBound) / CGFloat(span)
    }

    private func stepForLocationX(_ x: CGFloat, containerWidth: CGFloat) -> Int {
        let thumbHalfWidth: CGFloat = 11
        let trackLeft = thumbHalfWidth
        let trackWidth = max(1, containerWidth - thumbHalfWidth * 2)
        let clampedX = min(max(x - trackLeft, 0), trackWidth)
        let ratio = clampedX / trackWidth
        let rawStep = range.lowerBound + Int((Double(ratio) * Double(span)).rounded())
        return min(max(rawStep, range.lowerBound), range.upperBound)
    }

    private func commitStep(_ next: Int) {
        guard next != value else { return }
        value = next
        if !reduceMotion {
            detentBounceCount &+= 1
        }
        StudioHaptics.selection()
        onValueStep?(next)
    }

    var body: some View {
        let safeWidth = max(trackContainerWidth, 48)
        let thumbHalfWidth: CGFloat = 11
        let trackLeft = thumbHalfWidth
        let trackWidth = max(1, safeWidth - thumbHalfWidth * 2)
        let thumbX = trackLeft + normalizedFraction * trackWidth
        let centerY = EditorialMetrics.minTapTarget * 0.5
        let isReduceMotionEnabled = reduceMotion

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
                    .contentTransition(.numericText(value: Double(value)))
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: value
                    )
                    .keyframeAnimator(
                        initialValue: CGFloat(1.0),
                        trigger: detentBounceCount
                    ) { content, scale in
                        content.scaleEffect(isReduceMotionEnabled ? 1.0 : scale, anchor: .trailing)
                    } keyframes: { _ in
                        KeyframeTrack {
                            SpringKeyframe(1.13, duration: 0.08, spring: .snappy(duration: 0.14))
                            SpringKeyframe(1.0, duration: 0.18, spring: .smooth(duration: 0.22))
                        }
                    }
                    .lineLimit(1)
            }

            ZStack(alignment: .leading) {
                // Precision hairline ruler ticks + sculpted rail + active fill bar
                Canvas { context, size in
                    let midY = size.height * 0.5
                    let totalSteps = span
                    let localTrackLeft = thumbHalfWidth
                    let localTrackWidth = max(1, size.width - thumbHalfWidth * 2)

                    for stepOffset in 0...totalSteps {
                        let stepValue = range.lowerBound + stepOffset
                        let fraction = CGFloat(stepOffset) / CGFloat(totalSteps)
                        let x = localTrackLeft + fraction * localTrackWidth
                        let isEndpoint = stepOffset == 0 || stepOffset == totalSteps
                        let isZeroDatum = stepValue == 0 && range.lowerBound < 0 && range.upperBound > 0
                        let isSelectedTick = stepValue == value && !isDisabled
                        let isMajor = isEndpoint || isZeroDatum || (totalSteps <= 8) || (stepValue % 4 == 0)

                        let tickHalfH: CGFloat = isSelectedTick ? 10.0 : (isZeroDatum ? 9.0 : (isMajor ? 7.5 : 4.2))
                        var tick = Path()
                        tick.move(to: CGPoint(x: x, y: midY - tickHalfH))
                        tick.addLine(to: CGPoint(x: x, y: midY + tickHalfH))

                        let isCovered = stepValue <= value && !isDisabled
                        let tickColor: Color = {
                            if isSelectedTick {
                                return accentColor.opacity(0.85)
                            }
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
                            style: StrokeStyle(
                                lineWidth: isSelectedTick ? 1.4 : (isZeroDatum ? 1.25 : (isMajor ? 1.0 : 0.65)),
                                lineCap: .round
                            )
                        )

                        if isZeroDatum {
                            let dotR: CGFloat = 1.6
                            let dotRect = CGRect(x: x - dotR, y: midY + tickHalfH + 2.5, width: dotR * 2, height: dotR * 2)
                            context.fill(Path(ellipseIn: dotRect), with: .color(palette.mutedInk.opacity(0.75)))
                        }
                    }

                    // Base architectural rail
                    let railH: CGFloat = 4.0
                    let railRect = CGRect(x: localTrackLeft, y: midY - railH * 0.5, width: localTrackWidth, height: railH)
                    context.fill(
                        Path(roundedRect: railRect, cornerRadius: railH * 0.5),
                        with: .color(palette.linen)
                    )

                    // Sculpted active fill bar
                    let activeW = max(railH, normalizedFraction * localTrackWidth)
                    let activeRect = CGRect(x: localTrackLeft, y: midY - railH * 0.5, width: activeW, height: railH)
                    context.fill(
                        Path(roundedRect: activeRect, cornerRadius: railH * 0.5),
                        with: .color(isDisabled ? palette.mutedInk.opacity(0.35) : accentColor)
                    )
                }
                .allowsHitTesting(false)

                // Sculpted hardware pill thumb (expands with spring on drag; flat machined bevel, zero heavy shadow)
                let thumbW: CGFloat = isDragging ? 22 : 18
                let thumbH: CGFloat = isDragging ? 28 : 24
                ZStack {
                    if isDragging && !isDisabled {
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .fill(accentColor.opacity(0.16))
                            .frame(width: thumbW + 8, height: thumbH + 8)
                            .transition(.scale(scale: 0.78).combined(with: .opacity))
                    }

                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(palette.elevatedSurface)
                        .frame(width: thumbW, height: thumbH)

                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            isDisabled ? palette.hairline : accentColor,
                            lineWidth: isDragging ? 1.9 : 1.35
                        )
                        .frame(width: thumbW, height: thumbH)

                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .strokeBorder(palette.plateTopRim.opacity(0.8), lineWidth: 0.5)
                        .frame(width: thumbW - 3.5, height: thumbH - 3.5)

                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(isDisabled ? palette.mutedInk.opacity(0.35) : accentColor)
                        .frame(width: isDragging ? 2.0 : 1.5, height: isDragging ? 12 : 10)
                }
                .position(x: thumbX, y: centerY)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                    value: isDragging
                )
                .animation(
                    isDragging ? nil : EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: value
                )
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity)
            .frame(height: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { proxy in
                let w = proxy.size.width
                return (w.isFinite && w > 0) ? w.rounded() : 160
            } action: { newWidth in
                if abs(trackContainerWidth - newWidth) >= 1 {
                    trackContainerWidth = newWidth
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { gesture in
                        guard !isDisabled else { return }
                        let dx = abs(gesture.translation.width)
                        let dy = abs(gesture.translation.height)

                        if dragIntent == .undecided {
                            if dy > dx * 1.1 && dy > 4 {
                                dragIntent = .vertical
                                return
                            }
                            if dx >= 4 && dx >= dy {
                                dragIntent = .horizontal
                                isDragging = true
                            } else {
                                return
                            }
                        }

                        guard dragIntent == .horizontal else { return }
                        let bounded = stepForLocationX(gesture.location.x, containerWidth: safeWidth)
                        commitStep(bounded)
                    }
                    .onEnded { _ in
                        dragIntent = .undecided
                        isDragging = false
                    }
            )
            .simultaneousGesture(
                SpatialTapGesture()
                    .onEnded { tap in
                        guard !isDisabled else { return }
                        let bounded = stepForLocationX(tap.location.x, containerWidth: safeWidth)
                        commitStep(bounded)
                    }
            )
            .opacity(isDisabled ? 0.42 : 1.0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            guard !isDisabled else { return }
            let delta = direction == .increment ? 1 : -1
            let next = min(max(value + delta, range.lowerBound), range.upperBound)
            commitStep(next)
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

    @Namespace private var puzzleTabNamespace

    @State private var puzzleIndex: Int = 0
    @State private var stages: [CubeStageItem] = CubeComposerPuzzle.all[0].initialOperations.map { CubeStageItem(operation: $0) }
    @State private var showHint: Bool = false
    @State private var completionBloomProgress: CGFloat = 0
    @State private var pipelineFlowProgress: CGFloat = 0

    private let maxStages = 6
    private static let choreographySpring: Animation = .spring(response: 0.38, dampingFraction: 0.82)

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900
    }

    private var puzzle: CubeComposerPuzzle {
        CubeComposerPuzzle.all[min(max(puzzleIndex, 0), CubeComposerPuzzle.all.count - 1)]
    }

    private func computeIntermediateSnapshots() -> [(stage: CubeStageItem, tokens: [CubeToken])] {
        var current = puzzle.initialTokens
        var result: [(CubeStageItem, [CubeToken])] = []
        result.reserveCapacity(stages.count)
        for stage in stages {
            current = stage.operation.apply(to: current)
            result.append((stage, current))
        }
        return result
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
        let snapshots = computeIntermediateSnapshots()
        let finalTokens = snapshots.last?.tokens ?? puzzle.initialTokens
        let finalOutput = finalTokens.map(\.value)
        let isMatched = finalOutput == puzzle.target

        VStack(alignment: .leading, spacing: 18) {
            puzzleSelectorStrip
            puzzleHeaderSection(isMatched: isMatched)
            HairlineDivider()

            if isWideLandscape {
                HStack(alignment: .top, spacing: 24) {
                    pipelineFlowColumn(snapshots: snapshots, isMatched: isMatched)
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        targetComparisonSection(finalTokens: finalTokens, isMatched: isMatched)
                        HairlineDivider()
                        functionPaletteSection
                        HairlineDivider()
                        haskellExpressionSection(finalOutput: finalOutput, isMatched: isMatched)
                    }
                    .frame(width: min(max(playgroundWidth * 0.39, 344), 424), alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    pipelineFlowColumn(snapshots: snapshots, isMatched: isMatched)
                    HairlineDivider()
                    targetComparisonSection(finalTokens: finalTokens, isMatched: isMatched)
                    HairlineDivider()
                    functionPaletteSection
                    HairlineDivider()
                    haskellExpressionSection(finalOutput: finalOutput, isMatched: isMatched)
                }
            }
        }
        .onChange(of: finalOutput) { _, newValue in
            if newValue == puzzle.target {
                StudioHaptics.success()
                store.markPlaygroundSolved(puzzle.id)
                triggerCompletionBloom()
            }
        }
    }

    private func triggerCompletionBloom() {
        guard !reduceMotion else { return }
        let next = floor(completionBloomProgress) + 1.0
        withAnimation(.easeOut(duration: 0.78)) {
            completionBloomProgress = next
        }
    }

    private func triggerPipelineFlow() {
        guard !reduceMotion else { return }
        let next = floor(pipelineFlowProgress) + 1.0
        withAnimation(.easeOut(duration: 0.58)) {
            pipelineFlowProgress = next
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
                        .background {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(palette.accent)
                                    .matchedGeometryEffect(id: "cube-puzzle-active-pill", in: puzzleTabNamespace)
                            } else {
                                Capsule(style: .continuous)
                                    .fill(palette.folio)
                            }
                        }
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

    private func puzzleHeaderSection(isMatched: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("\(puzzle.indexLabel) · \(puzzle.title)")
                            .font(EditorialFonts.scaledSubhead(fontScale))
                            .foregroundStyle(palette.ink)

                        if isMatched {
                            EditorialBadge("序列匹配", tone: .verified, systemImage: "checkmark.seal.fill")
                                .transition(.scale(scale: 0.84).combined(with: .opacity))
                        } else {
                            EditorialBadge("\(stages.count) 阶组合", tone: .neutral)
                                .transition(.opacity)
                        }
                    }
                    .animation(
                        EditorialMotion.resolve(Self.choreographySpring, reduceMotion: reduceMotion),
                        value: isMatched
                    )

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
                        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
                            stages.removeAll()
                        }
                        triggerPipelineFlow()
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

    private func pipelineFlowColumn(
        snapshots: [(stage: CubeStageItem, tokens: [CubeToken])],
        isMatched: Bool
    ) -> some View {
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("实时转换流水线")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                Spacer()
                Text("输入 → \(stages.count) 阶函数 → 输出")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .contentTransition(.numericText(value: Double(stages.count)))
                    .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: stages.count)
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
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.7)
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
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(snapshots.enumerated()), id: \.element.stage.id) { idx, entry in
                        let isLast = idx == snapshots.count - 1
                        CubeStageRowView(
                            index: idx,
                            totalStages: snapshots.count,
                            stage: entry.stage,
                            intermediateTokens: entry.tokens,
                            isLast: isLast,
                            isVerifiedEnd: isLast && isMatched,
                            flowProgress: pipelineFlowProgress,
                            onMoveUp: { moveStage(at: idx, delta: -1) },
                            onMoveDown: { moveStage(at: idx, delta: 1) },
                            onRemove: { removeStage(at: idx) }
                        )
                        .transition(
                            .asymmetric(
                                insertion: .opacity
                                    .combined(with: .scale(scale: 0.94, anchor: .top))
                                    .combined(with: .offset(y: -10)),
                                removal: .opacity
                                    .combined(with: .scale(scale: 0.92, anchor: .center))
                                    .combined(with: .offset(y: -6))
                            )
                        )
                    }
                }
                .animation(
                    EditorialMotion.resolve(Self.choreographySpring, reduceMotion: reduceMotion),
                    value: stages
                )
            }
        }
    }

    // MARK: Right Column Top — Target Comparison + Muted Sage Completion Bloom

    private func targetComparisonSection(
        finalTokens: [CubeToken],
        isMatched: Bool
    ) -> some View {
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
                        EditorialBadge("已通关", tone: .verified, systemImage: "checkmark.seal.fill")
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
                                verified: isMatched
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
        .animation(EditorialMotion.resolve(Self.choreographySpring, reduceMotion: reduceMotion), value: isMatched)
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

    private func haskellExpressionSection(
        finalOutput: [Int],
        isMatched: Bool
    ) -> some View {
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
                Text(HaskellSyntaxHighlighter.highlight(composedHaskellExpression))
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
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            puzzleIndex = idx
            stages = CubeComposerPuzzle.all[idx].initialOperations.map { CubeStageItem(operation: $0) }
            showHint = false
        }
        triggerPipelineFlow()
    }

    private func appendStage(_ op: CubeOperation) {
        guard stages.count < maxStages else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            stages.append(CubeStageItem(operation: op))
        }
        triggerPipelineFlow()
    }

    private func removeStage(at index: Int) {
        guard stages.indices.contains(index) else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            stages.remove(at: index)
        }
        triggerPipelineFlow()
    }

    private func moveStage(at index: Int, delta: Int) {
        let target = index + delta
        guard stages.indices.contains(index), stages.indices.contains(target) else { return }
        StudioHaptics.selection()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            stages.swapAt(index, target)
        }
        triggerPipelineFlow()
    }
}

/// Dedicated pipeline stage row with Canvas-drawn animated vertical flow connector + directional chevron pulse.
private struct CubeStageRowView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let index: Int
    let totalStages: Int
    let stage: CubeStageItem
    let intermediateTokens: [CubeToken]
    let isLast: Bool
    let isVerifiedEnd: Bool
    let flowProgress: CGFloat
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Animated vertical architectural stem + downward chevron cascade (one-shot, zero idle timers)
            HStack(alignment: .center, spacing: 6) {
                CubeFlowConnectorCanvas(
                    stageIndex: index,
                    totalStages: totalStages,
                    progress: flowProgress,
                    accentColor: isVerifiedEnd ? palette.verified : palette.accent,
                    hairlineColor: palette.structuralRule.opacity(0.45)
                )
                .frame(width: 28, height: 22)
                .padding(.leading, 8)
                .allowsHitTesting(false)

                Text("Step \(index + 1)")
                    .font(EditorialFonts.scaledCode(10.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isVerifiedEnd ? palette.verified : palette.mutedInk)

                Text("· \(stage.operation.categoryNote)")
                    .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk.opacity(0.85))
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

                    Text(HaskellSyntaxHighlighter.highlight(stage.operation.haskellCode))
                        .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)

                    Spacer(minLength: 4)

                    HStack(spacing: 2) {
                        Button(action: onMoveUp) {
                            Image(systemName: "arrow.up")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(index > 0 ? palette.secondaryInk : palette.mutedInk.opacity(0.3))
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .disabled(index == 0)
                        .accessibilityLabel("上移 \(stage.operation.shortLabel)")

                        Button(action: onMoveDown) {
                            Image(systemName: "arrow.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(!isLast ? palette.secondaryInk : palette.mutedInk.opacity(0.3))
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .disabled(isLast)
                        .accessibilityLabel("下移 \(stage.operation.shortLabel)")

                        Button(action: onRemove) {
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
                        .contentTransition(.numericText(value: Double(intermediateTokens.count)))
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
                        lineWidth: isVerifiedEnd ? 1.15 : 0.7
                    )
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: isVerifiedEnd
            )
        }
    }
}

/// One-shot Animatable vertical flow stem with cascading downward directional chevron pulse (zero idle timers).
private struct CubeFlowConnectorCanvas: View, Animatable {
    let stageIndex: Int
    let totalStages: Int
    var progress: CGFloat
    let accentColor: Color
    let hairlineColor: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let cx = size.width * 0.5
            let topY: CGFloat = 1.5
            let bottomY = size.height - 1.5
            let stemHeight = max(1, bottomY - topY)

            // Crisp architectural stem
            var stem = Path()
            stem.move(to: CGPoint(x: cx, y: topY))
            stem.addLine(to: CGPoint(x: cx, y: bottomY))
            context.stroke(
                stem,
                with: .color(hairlineColor),
                style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
            )

            // Resting subtle directional chevron at midpoint
            let restY = topY + stemHeight * 0.56
            var restChevron = Path()
            restChevron.move(to: CGPoint(x: cx - 3.6, y: restY - 2.6))
            restChevron.addLine(to: CGPoint(x: cx, y: restY + 1.4))
            restChevron.addLine(to: CGPoint(x: cx + 3.6, y: restY - 2.6))
            context.stroke(
                restChevron,
                with: .color(accentColor.opacity(0.52)),
                style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
            )

            // One-shot staggered downward flow pulse & gliding chevron
            let rawFrac = progress - floor(progress)
            guard rawFrac > 0.002 && rawFrac < 0.998 else { return }

            let count = max(1, totalStages)
            let span: CGFloat = max(0.36, 1.0 / CGFloat(count) + 0.16)
            let maxStart = max(0, 1.0 - span)
            let start = count > 1 ? (CGFloat(stageIndex) / CGFloat(count - 1)) * maxStart : 0
            let end = min(1.0, start + span)

            guard rawFrac >= start && rawFrac <= end else { return }
            let localT = (rawFrac - start) / max(0.001, end - start)
            let fade = Double(sin(min(max(localT, 0), 1) * .pi))

            let pulseY = topY + localT * stemHeight
            let tailStartY = max(topY, pulseY - stemHeight * 0.48)

            // Illuminated vertical light trail
            var trailPath = Path()
            trailPath.move(to: CGPoint(x: cx, y: tailStartY))
            trailPath.addLine(to: CGPoint(x: cx, y: pulseY))
            context.stroke(
                trailPath,
                with: .color(accentColor.opacity(0.85 * fade)),
                style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
            )

            // Gliding luminous directional chevron head
            var activeChevron = Path()
            activeChevron.move(to: CGPoint(x: cx - 4.4, y: pulseY - 3.2))
            activeChevron.addLine(to: CGPoint(x: cx, y: pulseY + 1.8))
            activeChevron.addLine(to: CGPoint(x: cx + 4.4, y: pulseY - 3.2))
            context.stroke(
                activeChevron,
                with: .color(accentColor.opacity(0.95 * max(0.25, fade))),
                style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

/// One-shot Muted Sage celebratory architectural bloom + precision corner ticks (strictly zero idle loop).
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

            // Primary expanding architectural bloom ring
            let inset = -15.0 * frac
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
            let fade = Double(1.0 - frac)
            let path = Path(roundedRect: rect, cornerRadius: 14 + 6 * frac)
            context.stroke(
                path,
                with: .color(color.opacity(0.46 * fade)),
                style: StrokeStyle(lineWidth: 2.2 * CGFloat(fade) + 0.5)
            )

            // Subtle delayed architectural echo ring
            if frac > 0.16 {
                let echoFrac = (frac - 0.16) / 0.84
                let echoInset = -9.5 * echoFrac
                let echoRect = CGRect(origin: .zero, size: size).insetBy(dx: echoInset, dy: echoInset)
                let echoFade = Double(1.0 - echoFrac)
                let echoPath = Path(roundedRect: echoRect, cornerRadius: 13 + 4 * echoFrac)
                context.stroke(
                    echoPath,
                    with: .color(color.opacity(0.24 * echoFade)),
                    style: StrokeStyle(lineWidth: 1.1 * CGFloat(echoFade) + 0.35)
                )
            }

            // Four subtle radial precision ticks blooming at card corners
            let tickDist = 4.0 + 11.0 * frac
            let tickLen: CGFloat = 5.5 * (1.0 - frac * 0.45)
            let corners: [(CGPoint, CGPoint)] = [
                (CGPoint(x: 4, y: 4), CGPoint(x: -1, y: -1)),
                (CGPoint(x: size.width - 4, y: 4), CGPoint(x: 1, y: -1)),
                (CGPoint(x: 4, y: size.height - 4), CGPoint(x: -1, y: 1)),
                (CGPoint(x: size.width - 4, y: size.height - 4), CGPoint(x: 1, y: 1))
            ]
            for (origin, dir) in corners {
                var tick = Path()
                let p0 = CGPoint(x: origin.x + dir.x * tickDist, y: origin.y + dir.y * tickDist)
                let p1 = CGPoint(x: p0.x + dir.x * tickLen, y: p0.y + dir.y * tickLen)
                tick.move(to: p0)
                tick.addLine(to: p1)
                context.stroke(
                    tick,
                    with: .color(color.opacity(0.55 * fade)),
                    style: StrokeStyle(lineWidth: 1.35, lineCap: .round)
                )
            }
        }
    }
}

// MARK: Cube Sculptural Geometric Tiles (2+1 Monochrome-to-Indigo, Semantic Token IDs)

private struct CubeTokenStripView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Local namespace guarantees strictly one source view per unique `token.id` inside each strip
    /// (zero duplicate `matchedGeometryEffect` warnings while powering smooth spring flight on reorder/reverse).
    @Namespace private var tokenSpace

    let tokens: [CubeToken]
    let verified: Bool

    private static let tokenFlightSpring: Animation = .spring(response: 0.38, dampingFraction: 0.82)

    var body: some View {
        EditorialFlowLayout(horizontalSpacing: 7, verticalSpacing: 7) {
            ForEach(tokens) { token in
                CubeGeometricTile(value: token.value, verified: verified)
                    .matchedGeometryEffect(id: token.id, in: tokenSpace)
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.72).combined(with: .opacity),
                            removal: .scale(scale: 0.64).combined(with: .opacity)
                        )
                    )
            }
        }
        .animation(
            EditorialMotion.resolve(Self.tokenFlightSpring, reduceMotion: reduceMotion),
            value: tokens
        )
    }
}

private struct CubeGeometricTile: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        return isIndigoTone ? palette.accentTint : palette.elevatedSurface
    }

    private var strokeColor: Color {
        if verified { return palette.verified.opacity(0.68) }
        return isIndigoTone ? palette.accent.opacity(0.58) : palette.structuralRule.opacity(0.62)
    }

    private var innerBevelColor: Color {
        if verified { return palette.verified.opacity(palette.isDark ? 0.28 : 0.20) }
        if isIndigoTone { return palette.accent.opacity(palette.isDark ? 0.26 : 0.18) }
        return palette.plateTopRim.opacity(palette.isDark ? 0.95 : 0.85)
    }

    private var textColor: Color {
        if verified { return palette.verified }
        return isIndigoTone ? palette.accent : palette.ink
    }

    var body: some View {
        let tileSize: CGFloat = fontScale == .large ? 42 : 37
        ZStack {
            tileShape(inset: 0)
                .fill(fillColor)

            // Crisp architectural inner hairline bevel
            tileShape(inset: 2.3)
                .stroke(innerBevelColor, lineWidth: 0.6)

            // Precision outer contour
            tileShape(inset: 0.5)
                .stroke(strokeColor, lineWidth: 1.05)

            Text("\(value)")
                .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                .foregroundStyle(textColor)
                .contentTransition(.numericText(value: Double(value)))
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: value
                )
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(width: tileSize, height: tileSize)
        .accessibilityLabel("数值 \(value)")
    }

    private func tileShape(inset: CGFloat) -> AnyShape {
        switch shapeKind {
        case 0:
            return AnyShape(StudioInsetRoundedSquareShape(cornerRadius: max(4.5, 8.5 - inset * 0.7), insetAmount: inset))
        case 1:
            return AnyShape(StudioDiamondShape(insetAmount: inset))
        case 2:
            return AnyShape(StudioInsetCircleShape(insetAmount: inset))
        default:
            return AnyShape(StudioHexagonShape(insetAmount: inset))
        }
    }
}

private struct StudioInsetRoundedSquareShape: Shape {
    let cornerRadius: CGFloat
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        return Path(roundedRect: r, cornerRadius: cornerRadius, style: .continuous)
    }
}

private struct StudioInsetCircleShape: Shape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount + 0.5, dy: insetAmount + 0.5)
        return Path(ellipseIn: r)
    }
}

private struct StudioDiamondShape: Shape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 1.2 + insetAmount, dy: 1.2 + insetAmount)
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
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let radius = max(2, min(rect.width, rect.height) * 0.48 - insetAmount)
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

private enum EnsoNodeVisualState: Equatable {
    case active
    case faultOrigin
    case shortCircuitSkipped
    case terminalSuccess
    case terminalFault

    var isFaultRelated: Bool {
        switch self {
        case .faultOrigin, .shortCircuitSkipped, .terminalFault:
            return true
        case .active, .terminalSuccess:
            return false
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

    /// Monotonic one-shot animation counter for living signal cascade along Bézier wires (ZERO idle loop).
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
                store.markPlaygroundSolved("enso-shortcircuit")
            }
        }
    }

    private func triggerSignalPulse() {
        guard !reduceMotion else { return }
        let next = floor(signalProgress) + 1.0
        withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.76)) {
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
            EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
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

    // MARK: Open 4-Node Visual Dataflow Stage (Zero Outer Nested Card, Zero GeometryReader)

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
                        .transition(.scale(scale: 0.88).combined(with: .opacity))
                } else {
                    EditorialBadge("短路传播", tone: .fault, systemImage: "exclamationmark.triangle.fill")
                        .transition(.scale(scale: 0.88).combined(with: .opacity))
                }
            }
            .animation(EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion), value: node3Value.isValid)

            if isWideLandscape {
                ensoFourColumnGraph
            } else {
                ensoTwoByTwoGraph
            }
        }
    }

    private var ensoNodeHeight: CGFloat {
        fontScale == .large ? 286 : 262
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
            EnsoWireCanvas(
                isFourColumn: true,
                nodeHeight: h,
                nodeGap: nodeGap,
                rowGap: 0,
                wire1Valid: node1Value.isValid,
                wire2Valid: node2Value.isValid,
                wire3Valid: node3Value.isValid,
                palette: palette,
                signalProgress: signalProgress
            )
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
            EnsoWireCanvas(
                isFourColumn: false,
                nodeHeight: h,
                nodeGap: nodeGap,
                rowGap: rowGap,
                wire1Valid: node1Value.isValid,
                wire2Valid: node2Value.isValid,
                wire3Valid: node3Value.isValid,
                palette: palette,
                signalProgress: signalProgress
            )
            .allowsHitTesting(false)
        }
    }

    private var ensoNode1: some View {
        let validTitle = mode == .maybe ? "Just" : "Right"
        let failTitle = mode == .maybe ? "Nothing" : "Left"
        let state: EnsoNodeVisualState = node1Value.isValid ? .active : .faultOrigin

        return ensoNodeShell(
            index: "01",
            title: "输入",
            visualState: state,
            statusPillText: node1Value.isValid ? nil : "空值源头",
            preview: node1Value.formatted(mode: mode),
            previewTone: node1Value.isValid ? .accent : .fault
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ensoMiniToggle(title: validTitle, active: inputIsPresent, tone: .accent) {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                            inputIsPresent = true
                        }
                        triggerSignalPulse()
                    }
                    ensoMiniToggle(title: failTitle, active: !inputIsPresent, tone: .fault) {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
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
        let state: EnsoNodeVisualState = shortCircuited ? .shortCircuitSkipped : .active

        return ensoNodeShell(
            index: "02",
            title: "纯映射 fmap",
            visualState: state,
            statusPillText: shortCircuited ? "短路跳过" : nil,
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
                    .accessibilityLabel("选择映射函数 \(fn.haskellCode)")
                }
            }
        }
    }

    private var ensoNode3: some View {
        let upstreamFailed = !node2Value.isValid
        let localFailed = !upstreamFailed && divisor == 0
        let state: EnsoNodeVisualState = {
            if upstreamFailed { return .shortCircuitSkipped }
            if localFailed { return .faultOrigin }
            return .active
        }()
        let pillText: String? = {
            if upstreamFailed { return "短路跳过" }
            if localFailed { return "除零短路" }
            return nil
        }()

        return ensoNodeShell(
            index: "03",
            title: "安全绑定 >>=",
            visualState: state,
            statusPillText: pillText,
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
        let state: EnsoNodeVisualState = isValid ? .terminalSuccess : .terminalFault

        return ensoNodeShell(
            index: "04",
            title: "输出",
            visualState: state,
            statusPillText: isValid ? nil : "短路终态",
            preview: mode.typeSignature,
            previewTone: .neutral
        ) {
            VStack(alignment: .leading, spacing: 8) {
                Text(node3Value.formatted(mode: mode))
                    .font(EditorialFonts.scaledCode(17, weight: .bold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isValid ? palette.verified : palette.fault)
                    .contentTransition(.numericText())
                    .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: node3Value)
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
        visualState: EnsoNodeVisualState,
        statusPillText: String?,
        preview: String,
        previewTone: EditorialBadgeTone,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isSkipped = visualState == .shortCircuitSkipped
        let isFault = visualState.isFaultRelated
        let isSuccess = visualState == .terminalSuccess

        let cardFill: Color = {
            if isSkipped { return palette.antiPatternSurface.opacity(palette.isDark ? 0.85 : 0.72) }
            if isFault { return palette.antiPatternSurface }
            if isSuccess { return palette.idiomaticSurface }
            return palette.folio
        }()

        let borderColor: Color = {
            if isSkipped { return palette.fault.opacity(0.46) }
            if isFault { return palette.fault.opacity(0.56) }
            if isSuccess { return palette.verified.opacity(0.56) }
            return palette.hairline
        }()

        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    Text(index)
                        .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isFault ? palette.fault : (isSuccess ? palette.verified : palette.accent))

                    Text(title)
                        .font(EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(isSkipped ? palette.secondaryInk : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)

                    Spacer(minLength: 2)

                    if let pill = statusPillText {
                        Text(pill)
                            .font(EditorialFonts.scaled(9.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.fault)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.faultTint)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.fault.opacity(0.36), lineWidth: 0.6)
                            )
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.84).combined(with: .opacity),
                                removal: .opacity
                            ))
                    }
                }

                content()
                    .opacity(isSkipped ? 0.42 : 1.0)

                Spacer(minLength: 0)
            }
            .padding(13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(cardFill)
            )
            .overlay {
                if isSkipped {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            borderColor,
                            style: StrokeStyle(lineWidth: 1.05, dash: [5, 3.5])
                        )
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: isFault || isSuccess ? 1.1 : 0.7)
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: visualState
            )

            // Signature Enso Live Data Preview Pill directly beneath every node
            HStack(spacing: 5) {
                Circle()
                    .fill(previewDotColor(for: previewTone))
                    .frame(width: 5.5, height: 5.5)

                Text(preview)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(previewTextColor(for: previewTone))
                    .contentTransition(.numericText())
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
            .animation(
                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                value: preview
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

            let highlightedMonadic = HaskellSyntaxHighlighter.highlight(monadicExpression)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text(highlightedMonadic)
                        .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: true, vertical: false)

                    Text("-- => \(node3Value.formatted(mode: mode))")
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(node3Value.isValid ? palette.verified : palette.fault)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(highlightedMonadic)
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

/// Animatable single-canvas cubic Bézier wire layer with sequential one-shot luminous signal cascade.
/// Computes node geometry directly from Canvas `size` (zero `GeometryReader`).
/// Strictly zero idle loop: renders travelling beads ONLY while `signalProgress` animates between integers.
private struct EnsoWireCanvas: View, Animatable {
    let isFourColumn: Bool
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
        Canvas { context, size in
            guard size.width.isFinite, size.width > 40 else { return }

            let portYOffset = (nodeHeight - 36) * 0.5
            let rawFrac = signalProgress - floor(signalProgress)
            let isPulsing = rawFrac > 0.002 && rawFrac < 0.998

            // Sequential staggered wave across Wire 1 -> Wire 2 -> Wire 3
            let wire1Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.00, end: 0.40) : nil
            let wire2Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.28, end: 0.70) : nil
            let wire3Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.58, end: 1.00) : nil

            if isFourColumn {
                let nodeWidth = max(100, (size.width - nodeGap * 3) / 4.0)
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
                    beadColor: wire3Valid ? palette.verified : palette.fault,
                    dashed: !wire3Valid,
                    pulseT: wire3Pulse
                )
            } else {
                let nodeWidth = max(120, (size.width - nodeGap) / 2.0)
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
                    beadColor: wire3Valid ? palette.verified : palette.fault,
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

        // Subtle energized rail wash while pulse traverses this segment
        if let t = pulseT {
            let energy = Double(sin(min(max(t, 0), 1) * .pi))
            context.stroke(
                path,
                with: .color(beadColor.opacity(0.20 * energy)),
                style: StrokeStyle(lineWidth: 6.0, lineCap: .round)
            )
        }

        let style = dashed
            ? StrokeStyle(lineWidth: 1.9, lineCap: .round, dash: [5.5, 4.5])
            : StrokeStyle(lineWidth: 2.15, lineCap: .round)
        context.stroke(path, with: .color(wireColor.opacity(dashed ? 0.78 : 0.88)), style: style)

        // Clean architectural socket dots
        let r: CGFloat = 3.1
        context.fill(Path(ellipseIn: CGRect(x: p0.x - r, y: p0.y - r, width: r * 2, height: r * 2)), with: .color(wireColor))
        context.fill(Path(ellipseIn: CGRect(x: p3.x - r, y: p3.y - r, width: r * 2, height: r * 2)), with: .color(wireColor))

        // Living luminous signal bead gliding along exact cubic Bézier trajectory
        if let t = pulseT {
            let clampedT = min(max(t, 0), 1)
            let edgeFade = Double(sin(clampedT * .pi))

            // Departure & arrival socket halo blooms
            if clampedT < 0.28 {
                let depFrac = clampedT / 0.28
                let ringR = 3.5 + 5.0 * depFrac
                context.stroke(
                    Path(ellipseIn: CGRect(x: p0.x - ringR, y: p0.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(beadColor.opacity(0.45 * Double(1.0 - depFrac))),
                    style: StrokeStyle(lineWidth: 1.2)
                )
            }
            if clampedT > 0.72 {
                let arrFrac = (clampedT - 0.72) / 0.28
                let ringR = 3.5 + 5.5 * arrFrac
                context.stroke(
                    Path(ellipseIn: CGRect(x: p3.x - ringR, y: p3.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(beadColor.opacity(0.50 * Double(1.0 - arrFrac))),
                    style: StrokeStyle(lineWidth: 1.25)
                )
            }

            // 10-step tapered luminous comet trail
            let trailSteps = 10
            let trailSpan: CGFloat = 0.40
            for i in 0..<trailSteps {
                let f0 = max(0, clampedT - trailSpan * CGFloat(trailSteps - i) / CGFloat(trailSteps))
                let f1 = max(0, clampedT - trailSpan * CGFloat(trailSteps - i - 1) / CGFloat(trailSteps))
                guard f1 > f0 else { continue }
                var seg = Path()
                seg.move(to: cubicBezierPoint(t: f0, p0: p0, c1: c1, c2: c2, p3: p3))
                seg.addLine(to: cubicBezierPoint(t: f1, p0: p0, c1: c1, c2: c2, p3: p3))
                let ratio = Double(i + 1) / Double(trailSteps)
                let easedRatio = ratio * ratio
                context.stroke(
                    seg,
                    with: .color(beadColor.opacity(0.78 * easedRatio * max(0.35, edgeFade))),
                    style: StrokeStyle(lineWidth: 2.2 + CGFloat(ratio) * 1.8, lineCap: .round)
                )
            }

            let head = cubicBezierPoint(t: clampedT, p0: p0, c1: c1, c2: c2, p3: p3)

            // Restrained luminous halo (zero harsh glare)
            let haloR: CGFloat = 7.6
            context.fill(
                Path(ellipseIn: CGRect(x: head.x - haloR, y: head.y - haloR, width: haloR * 2, height: haloR * 2)),
                with: .color(beadColor.opacity(0.22 * max(0.35, edgeFade)))
            )

            // Crisp solid signal bead
            let coreR: CGFloat = 3.9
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
// MARK: - INSTRUMENT 3: STRUDEL RHYTHM (Single Signature 16-Step Radial Wheel)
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

/// Single calibrated signature Haskell/Tidal groove (eliminates redundant preset style tabs).
private enum StrudelSignaturePattern {
    static let tidalPattern: String = "bd hh sn hh [bd,hh] hh sn hh"

    static let baseSteps: [Set<RhythmVoice>] = [
        [.kick], [], [.hat], [],
        [.snare], [], [.hat], [],
        [.kick, .hat], [], [.hat], [],
        [.snare], [], [.hat], []
    ]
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
        guard steps.count == 16 else { return steps }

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

/// Isolated 60/120fps playback & wheel pulse state observed ONLY by `StrudelCycleWheelStage`,
/// `StrudelCycleIndicatorPill`, and `StrudelPlayToggleButton` — guarantees ZERO parent view
/// invalidations across the scrolling workspace while playing or scrolling.
@MainActor
@Observable
private final class StrudelPlaybackState {
    var isPlaying: Bool = false
    var currentStep: Int = 0
    var currentCycle: Int = 0
    var sweepSteps: CGFloat = 0
    var beatPulseProgress: CGFloat = 0
    var tappedStepIndex: Int? = nil
    var tapPulseProgress: CGFloat = 0
    var previewCycleIndex: Int = 0

    @ObservationIgnored private var stepTask: Task<Void, Never>? = nil
    @ObservationIgnored private let audioEngine = StudioRhythmAudioEngine()
    @ObservationIgnored private var liveCycle1Steps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @ObservationIgnored private var liveCycle2Steps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @ObservationIgnored var bpm: Int = 116
    @ObservationIgnored var reduceMotion: Bool = false

    /// Active displayed cycle (`0` = C1, `1` = C2). Auto-switches during playback; user-selectable when paused.
    var activeCycleIndex: Int {
        isPlaying ? (currentCycle % 2) : previewCycleIndex
    }

    func syncPattern(cycle1: [Set<RhythmVoice>], cycle2: [Set<RhythmVoice>], bpm: Int, reduceMotion: Bool) {
        self.liveCycle1Steps = cycle1
        self.liveCycle2Steps = cycle2
        self.bpm = bpm
        self.reduceMotion = reduceMotion
    }

    func selectPreviewCycle(_ index: Int) {
        let clamped = index % 2 == 0 ? 0 : 1
        guard previewCycleIndex != clamped else { return }
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            previewCycleIndex = clamped
        }
    }

    func triggerTapPulse(stepIndex: Int) {
        tappedStepIndex = stepIndex
        guard !reduceMotion else { return }
        let nextPulse = floor(tapPulseProgress) + 1.0
        withAnimation(.easeOut(duration: 0.44)) {
            tapPulseProgress = nextPulse
        }
    }

    func start() {
        stop()
        audioEngine.prepareAndStartIfPossible()
        isPlaying = true
        currentStep = 0
        currentCycle = 0
        sweepSteps = 0

        stepTask = Task { @MainActor [weak self] in
            var totalSteps = 0
            while !Task.isCancelled {
                guard let self, self.isPlaying else { break }
                let step = totalSteps % 16
                let cycle = totalSteps / 16
                self.currentStep = step
                self.currentCycle = cycle

                let activeSteps = (cycle % 2 == 0) ? self.liveCycle1Steps : self.liveCycle2Steps
                let voices = activeSteps.indices.contains(step) ? activeSteps[step] : []
                self.audioEngine.trigger(voices)

                let stepSeconds = 60.0 / Double(max(self.bpm, 60)) / 4.0
                if !self.reduceMotion {
                    withAnimation(.linear(duration: stepSeconds)) {
                        self.sweepSteps = CGFloat(totalSteps + 1)
                    }
                    if !voices.isEmpty {
                        let nextBeat = floor(self.beatPulseProgress) + 1.0
                        withAnimation(.easeOut(duration: min(stepSeconds * 1.65, 0.26))) {
                            self.beatPulseProgress = nextBeat
                        }
                    }
                } else {
                    self.sweepSteps = CGFloat(totalSteps)
                }

                let sleepNanos = UInt64(stepSeconds * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepNanos)
                guard !Task.isCancelled else { break }

                totalSteps += 1
            }
        }
    }

    func stop() {
        stepTask?.cancel()
        stepTask = nil
        isPlaying = false

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            sweepSteps = CGFloat(currentStep)
            beatPulseProgress = floor(beatPulseProgress)
        }
        audioEngine.stopAndRelease()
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

    @State private var baseSteps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @State private var selectedBrushVoice: RhythmVoice = .kick
    @State private var activeTransforms: [StrudelTransform] = [.every2Rev, .euclid5]
    @State private var bpm: Int = 116

    /// Strictly isolated from parent `body` reads: only leaf wheel/cycle/play controls observe `playback`.
    @State private var playback = StrudelPlaybackState()

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900
    }

    private var isPatternCustomized: Bool {
        baseSteps != StrudelSignaturePattern.baseSteps
    }

    private var cycle1Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 0)
    }

    private var cycle2Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 1)
    }

    private var formattedBasePattern: String {
        guard isPatternCustomized else {
            return StrudelSignaturePattern.tidalPattern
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
        let c1 = cycle1Steps
        let c2 = cycle2Steps
        let hasEvery2Rev = activeTransforms.contains(.every2Rev)

        Group {
            if isWideLandscape {
                HStack(alignment: .top, spacing: 26) {
                    wheelInstrumentColumn(
                        wheelDiameter: 304,
                        cycle1: c1,
                        cycle2: c2,
                        hasEvery2Rev: hasEvery2Rev
                    )
                    .frame(width: 368, alignment: .top)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        transformCombinatorSection
                        HairlineDivider()
                        tidalExpressionSection(hasEvery2Rev: hasEvery2Rev)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    wheelInstrumentColumn(
                        wheelDiameter: 276,
                        cycle1: c1,
                        cycle2: c2,
                        hasEvery2Rev: hasEvery2Rev
                    )
                    HairlineDivider()
                    transformCombinatorSection
                    HairlineDivider()
                    tidalExpressionSection(hasEvery2Rev: hasEvery2Rev)
                }
            }
        }
        .onAppear {
            syncPlaybackConfig()
        }
        .onChange(of: baseSteps) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: activeTransforms) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: bpm) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: reduceMotion) { _, _ in
            syncPlaybackConfig()
        }
        .onDisappear {
            playback.stop()
        }
        .onChange(of: isWorkspaceActive) { _, active in
            if !active { playback.stop() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { playback.stop() }
        }
        .onChange(of: store.reductionSubmode) { _, mode in
            if mode != .playgrounds { playback.stop() }
        }
        .onChange(of: store.selectedPlayground) { _, kind in
            if kind != .strudelRhythm { playback.stop() }
        }
    }

    // MARK: Left Column — Single Signature 16-Step Radial Rhythm Wheel + Hardware Transport

    private func wheelInstrumentColumn(
        wheelDiameter: CGFloat,
        cycle1: [Set<RhythmVoice>],
        cycle2: [Set<RhythmVoice>],
        hasEvery2Rev: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Crisp single-line header with inline C1 / C2 cycle indicator pill + subtle reset when customized
            HStack(spacing: 8) {
                Text("16 步周期环")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                StrudelCycleIndicatorPill(
                    playback: playback,
                    hasCycleVariation: hasEvery2Rev
                )

                Spacer(minLength: 4)

                if isPatternCustomized {
                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            baseSteps = StrudelSignaturePattern.baseSteps
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.caption2.weight(.semibold))
                            Text("重置")
                                .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                        }
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                    .accessibilityLabel("重置为默认基础节拍")
                }
            }
            .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: isPatternCustomized)

            // Isolated 120fps leaf wheel stage
            StrudelCycleWheelStage(
                playback: playback,
                cycle1Steps: cycle1,
                cycle2Steps: cycle2,
                selectedBrushVoice: selectedBrushVoice,
                wheelDiameter: wheelDiameter,
                onTapStep: { stepIndex in
                    toggleStepOnWheel(stepIndex)
                }
            )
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
                StrudelPlayToggleButton(playback: playback)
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

    // MARK: Right Column — Open Composable Pure Transforms Dock

    private var transformCombinatorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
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

            // Concise single-line radial spoke voice legend (wraps gracefully at Large font; zero matrix overhead)
            EditorialFlowLayout(horizontalSpacing: 12, verticalSpacing: 6) {
                voiceLegendItem(color: palette.ink, code: "bd", label: "内环底鼓")
                voiceLegendItem(color: palette.accent, code: "sn", label: "中环军鼓")
                voiceLegendItem(color: palette.verified, code: "rm", label: "外环木鱼")
                voiceLegendItem(color: palette.secondaryInk, code: "hh", label: "环缘踩镲")
            }
            .padding(.top, 2)
        }
    }

    private func voiceLegendItem(color: Color, code: String, label: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 5.5, height: 5.5)
            Text(code)
                .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
            Text(label)
                .font(EditorialFonts.scaled(11, weight: .regular, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
        }
    }

    // MARK: Right Column — Live Tidal / Haskell Expression Well

    private func tidalExpressionSection(hasEvery2Rev: Bool) -> some View {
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

            VStack(alignment: .leading, spacing: 6) {
                Text(HaskellSyntaxHighlighter.highlight(tidalExpression))
                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)

                Text(
                    hasEvery2Rev
                        ? "-- C1 保持正向 · C2 由 every 2 rev 自动镜像倒放（点击 C1/C2 切换预览）"
                        : "-- 轻点周期环任意辐条编排重音 · 所有变换均为纯函数组合"
                )
                .font(EditorialFonts.scaled(11.5, weight: .regular, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
            }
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

    // MARK: Pure Evaluation & Actions

    private func evaluateCycle(index: Int) -> [Set<RhythmVoice>] {
        var steps = baseSteps
        for transform in activeTransforms {
            steps = transform.apply(to: steps, cycleIndex: index)
        }
        return steps
    }

    private func syncPlaybackConfig() {
        playback.syncPattern(
            cycle1: cycle1Steps,
            cycle2: cycle2Steps,
            bpm: bpm,
            reduceMotion: reduceMotion
        )
    }

    private func toggleStepOnWheel(_ stepIndex: Int) {
        guard baseSteps.indices.contains(stepIndex) else { return }
        StudioHaptics.tap()

        if baseSteps[stepIndex].contains(selectedBrushVoice) {
            baseSteps[stepIndex].remove(selectedBrushVoice)
        } else {
            baseSteps[stepIndex].insert(selectedBrushVoice)
        }

        playback.triggerTapPulse(stepIndex: stepIndex)
        store.markPlaygroundSolved("strudel-compose")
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
            store.markPlaygroundSolved("strudel-compose")
        }
    }
}

/// Tiny inline `C1 / C2` cycle indicator pill isolated to observe ONLY `StrudelPlaybackState`.
/// Auto-switches to C2 during playback (highlighting `every 2 rev`) and is tappable when paused to preview C2 on the same wheel.
private struct StrudelCycleIndicatorPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let playback: StrudelPlaybackState
    let hasCycleVariation: Bool

    var body: some View {
        let activeCycle = playback.activeCycleIndex
        let isPlaying = playback.isPlaying

        HStack(spacing: 2) {
            cycleChip(label: "C1", index: 0, isSelected: activeCycle == 0, isPlaying: isPlaying)
            cycleChip(label: "C2", index: 1, isSelected: activeCycle == 1, isPlaying: isPlaying)
        }
        .padding(2)
        .background(
            Capsule(style: .continuous)
                .fill(palette.linen)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    (activeCycle == 1 && hasCycleVariation) ? palette.accent.opacity(0.45) : palette.hairline,
                    lineWidth: 0.7
                )
        )
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: activeCycle)
    }

    private func cycleChip(label: String, index: Int, isSelected: Bool, isPlaying: Bool) -> some View {
        Button {
            guard !isPlaying else { return }
            StudioHaptics.selection()
            playback.selectPreviewCycle(index)
        } label: {
            HStack(spacing: 3) {
                if index == 1 && hasCycleVariation && isSelected {
                    Circle()
                        .fill(palette.accentForeground)
                        .frame(width: 4, height: 4)
                }
                Text(label)
                    .font(EditorialFonts.scaledCode(10.5, weight: isSelected ? .bold : .medium, scale: fontScale))
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 8)
            .frame(minHeight: 24)
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? palette.accent : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPlaying)
        .accessibilityLabel(index == 0 ? "预览周期 1" : "预览周期 2")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Isolated play/stop button leaf view observing ONLY `playback.isPlaying`.
private struct StrudelPlayToggleButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let playback: StrudelPlaybackState

    var body: some View {
        let isPlaying = playback.isPlaying
        Button {
            if isPlaying {
                StudioHaptics.tap()
                playback.stop()
            } else {
                StudioHaptics.impact()
                playback.start()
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
}

/// Shared geometric metrics for `StrudelCycleWheelCanvas` and `SpatialTapGesture` hit-testing.
/// Guarantees >=16pt outer margin so `01`, `05`, `09`, `13` cardinal numerals are never clipped.
private struct StrudelWheelMetrics {
    let center: CGPoint
    let half: CGFloat
    let labelRadius: CGFloat
    let compassRadius: CGFloat
    let outerSpokeRadius: CGFloat
    let innerSpokeRadius: CGFloat
    let hatDotRadius: CGFloat

    init(size: CGSize) {
        let half = min(size.width, size.height) * 0.5
        self.center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        self.half = half
        self.labelRadius = max(24, half - 16.0)
        self.compassRadius = max(20, self.labelRadius - 15.0)
        self.hatDotRadius = self.compassRadius - 4.0
        self.outerSpokeRadius = self.compassRadius - 9.0
        self.innerSpokeRadius = self.compassRadius * 0.52
    }

    func spokeRadius(t: CGFloat) -> CGFloat {
        innerSpokeRadius + (outerSpokeRadius - innerSpokeRadius) * t
    }
}

/// Isolated 120fps radial rhythm wheel leaf view observing `StrudelPlaybackState`.
private struct StrudelCycleWheelStage: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let playback: StrudelPlaybackState
    let cycle1Steps: [Set<RhythmVoice>]
    let cycle2Steps: [Set<RhythmVoice>]
    let selectedBrushVoice: RhythmVoice
    let wheelDiameter: CGFloat
    let onTapStep: (Int) -> Void

    var body: some View {
        let activeCycleIndex = playback.activeCycleIndex
        let displayedSteps = activeCycleIndex == 0 ? cycle1Steps : cycle2Steps
        let currentStep = playback.currentStep
        let isPlaying = playback.isPlaying

        ZStack {
            StrudelCycleWheelCanvas(
                steps: displayedSteps,
                activeStep: currentStep,
                sweepSteps: playback.sweepSteps,
                isPlaying: isPlaying,
                tappedStep: playback.tappedStepIndex,
                tapPulseProgress: playback.tapPulseProgress,
                beatPulseProgress: playback.beatPulseProgress,
                brushVoice: selectedBrushVoice,
                palette: palette
            )
            .frame(width: wheelDiameter, height: wheelDiameter)
            .contentShape(Circle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        handleWheelTap(at: value.location)
                    }
            )
            .accessibilityLabel("16 步周期环，轻点任意辐条切换节奏重音")

            // Clean open architectural center readout (ZERO concentric bullseyes)
            VStack(spacing: 2) {
                Text(String(format: "%02d", currentStep + 1))
                    .font(EditorialFonts.scaledCode(28, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isPlaying ? palette.accent : palette.ink)
                    .contentTransition(.numericText(value: Double(currentStep + 1)))
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: currentStep
                    )

                Text("CYCLE \(activeCycleIndex + 1)")
                    .font(EditorialFonts.scaledCode(10, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(activeCycleIndex == 1 ? palette.accent : palette.mutedInk)
                    .contentTransition(.numericText(value: Double(activeCycleIndex + 1)))
            }
            .allowsHitTesting(false)
        }
    }

    private func handleWheelTap(at location: CGPoint) {
        let metrics = StrudelWheelMetrics(size: CGSize(width: wheelDiameter, height: wheelDiameter))
        let dx = location.x - metrics.center.x
        let dy = location.y - metrics.center.y
        let distance = hypot(dx, dy)

        // Ignore accidental taps inside the open center readout or outside the dial
        guard distance >= metrics.innerSpokeRadius * 0.72 && distance <= metrics.half else {
            return
        }

        var theta = atan2(Double(dy), Double(dx)) + (.pi * 0.5)
        if theta < 0 {
            theta += 2.0 * .pi
        }
        let stepIndex = Int((theta / (2.0 * .pi) * 16.0).rounded()) % 16
        onTapStep(stepIndex)
    }
}

/// Museum-grade Braun / Teenage Engineering 16-step radial percussion canvas.
/// Features ONE precision outer hairline compass ring with unclipped `01`/`05`/`09`/`13` cardinal numerals,
/// multi-layer voice-coded radial capsules (`bd`, `sn`, `rm`, `hh` dots), smooth glowing sweep arm with
/// trailing angular comet arc while playing, and crisp spring ripple halos on tap & beat strike.
/// Strictly ZERO concentric bullseye rings and ZERO idle CPU when stopped.
private struct StrudelCycleWheelCanvas: View, Animatable {
    let steps: [Set<RhythmVoice>]
    let activeStep: Int
    var sweepSteps: CGFloat
    let isPlaying: Bool
    let tappedStep: Int?
    var tapPulseProgress: CGFloat
    var beatPulseProgress: CGFloat
    let brushVoice: RhythmVoice
    let palette: EditorialPalette

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(sweepSteps, AnimatablePair(tapPulseProgress, beatPulseProgress)) }
        set {
            sweepSteps = newValue.first
            tapPulseProgress = newValue.second.first
            beatPulseProgress = newValue.second.second
        }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 40, size.height > 40 else { return }

            let m = StrudelWheelMetrics(size: size)
            let center = m.center

            // Single delicate outer precision compass ring (ZERO concentric bullseye rings)
            let compassRect = CGRect(
                x: center.x - m.compassRadius,
                y: center.y - m.compassRadius,
                width: m.compassRadius * 2,
                height: m.compassRadius * 2
            )
            context.stroke(
                Path(ellipseIn: compassRect),
                with: .color(palette.hairline),
                style: StrokeStyle(lineWidth: 0.9)
            )

            // Smooth rotating glowing sweep comet arc + sweep arm (ONLY while playing; zero idle motion)
            let handAngle = (Double(isPlaying ? sweepSteps : CGFloat(activeStep)) / 16.0) * 2.0 * .pi - (.pi * 0.5)
            if isPlaying {
                let trailArcRadians = (2.0 * .pi) / 16.0 * 1.85
                let wedgeSegments = 18
                for s in 0..<wedgeSegments {
                    let f0 = Double(s) / Double(wedgeSegments)
                    let f1 = Double(s + 1) / Double(wedgeSegments)
                    let a0 = handAngle - trailArcRadians * (1.0 - f0)
                    let a1 = handAngle - trailArcRadians * (1.0 - f1)

                    var slice = Path()
                    let innerStart = m.innerSpokeRadius - 2
                    let outerEnd = m.compassRadius - 0.5
                    slice.move(to: CGPoint(x: center.x + CGFloat(cos(a0)) * innerStart, y: center.y + CGFloat(sin(a0)) * innerStart))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a0)) * outerEnd, y: center.y + CGFloat(sin(a0)) * outerEnd))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * outerEnd, y: center.y + CGFloat(sin(a1)) * outerEnd))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * innerStart, y: center.y + CGFloat(sin(a1)) * innerStart))
                    slice.closeSubpath()

                    let alpha = 0.16 * (f1 * f1)
                    context.fill(slice, with: .color(palette.accent.opacity(alpha)))
                }

                // Luminous trailing comet rim along the outer compass perimeter
                let rimSteps = 12
                for s in 0..<rimSteps {
                    let f0 = Double(s) / Double(rimSteps)
                    let f1 = Double(s + 1) / Double(rimSteps)
                    let a0 = handAngle - trailArcRadians * (1.0 - f0)
                    let a1 = handAngle - trailArcRadians * (1.0 - f1)
                    var arcSeg = Path()
                    arcSeg.move(to: CGPoint(x: center.x + CGFloat(cos(a0)) * m.compassRadius, y: center.y + CGFloat(sin(a0)) * m.compassRadius))
                    arcSeg.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * m.compassRadius, y: center.y + CGFloat(sin(a1)) * m.compassRadius))
                    context.stroke(
                        arcSeg,
                        with: .color(palette.accent.opacity(0.68 * f1 * f1)),
                        style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                    )
                }
            }

            let tapFrac = tapPulseProgress - floor(tapPulseProgress)
            let hasTapPulse = tapFrac > 0.002 && tapFrac < 0.998

            let beatFrac = beatPulseProgress - floor(beatPulseProgress)
            let hasBeatPulse = isPlaying && beatFrac > 0.002 && beatFrac < 0.998

            // 16 discrete interactive radial spokes + multi-layer voice capsules
            for i in 0..<16 {
                let angle = (Double(i) / 16.0) * 2.0 * .pi - (.pi * 0.5)
                let cosA = CGFloat(cos(angle))
                let sinA = CGFloat(sin(angle))
                let isQuarter = (i % 4 == 0)
                let isCurrent = isPlaying && (i == activeStep)
                let voices: Set<RhythmVoice> = steps.indices.contains(i) ? steps[i] : []

                // 1. Soft architectural guide hairline spoke
                let guideInner = m.innerSpokeRadius + (isQuarter ? -2.0 : 2.0)
                let guideOuter = m.outerSpokeRadius
                var guidePath = Path()
                guidePath.move(to: CGPoint(x: center.x + cosA * guideInner, y: center.y + sinA * guideInner))
                guidePath.addLine(to: CGPoint(x: center.x + cosA * guideOuter, y: center.y + sinA * guideOuter))
                context.stroke(
                    guidePath,
                    with: .color(
                        isCurrent
                            ? palette.accent.opacity(0.45)
                            : (isQuarter ? palette.structuralRule.opacity(0.42) : palette.hairline.opacity(0.85))
                    ),
                    style: StrokeStyle(lineWidth: isCurrent ? 1.4 : (isQuarter ? 1.05 : 0.7), lineCap: .round)
                )

                // 2. Precision outer compass tick notch
                let tickIn = m.compassRadius - (isQuarter ? 3.2 : 2.0)
                let tickOut = m.compassRadius + (isQuarter ? 4.2 : 2.2)
                var notch = Path()
                notch.move(to: CGPoint(x: center.x + cosA * tickIn, y: center.y + sinA * tickIn))
                notch.addLine(to: CGPoint(x: center.x + cosA * tickOut, y: center.y + sinA * tickOut))
                context.stroke(
                    notch,
                    with: .color(
                        isCurrent
                            ? palette.accent
                            : (!voices.isEmpty ? palette.structuralRule.opacity(0.75) : palette.hairline)
                    ),
                    style: StrokeStyle(lineWidth: isCurrent ? 2.0 : (isQuarter ? 1.35 : 0.85), lineCap: .round)
                )

                // 3. Sculpted voice-coded radial capsules (bd / sn / rm) + subtle hh perimeter accent dot
                let strikeExpand: CGFloat = (isCurrent && hasBeatPulse) ? (1.0 - beatFrac) * 1.4 : 0
                let hasKick = voices.contains(.kick)
                let hasSnare = voices.contains(.snare)
                let hasRim = voices.contains(.rim)
                let hasHat = voices.contains(.hat)

                if hasKick {
                    let r0 = m.spokeRadius(t: 0.04)
                    let r1 = m.spokeRadius(t: hasSnare ? 0.43 : 0.56)
                    drawRadialCapsule(
                        in: &context,
                        center: center,
                        cosA: cosA,
                        sinA: sinA,
                        r0: r0,
                        r1: r1,
                        width: (isCurrent ? 6.0 : 5.0) + strikeExpand,
                        color: isCurrent ? palette.accent : palette.ink
                    )
                }

                if hasSnare {
                    let r0 = m.spokeRadius(t: hasKick ? 0.53 : 0.28)
                    let r1 = m.spokeRadius(t: hasRim ? 0.77 : 0.86)
                    drawRadialCapsule(
                        in: &context,
                        center: center,
                        cosA: cosA,
                        sinA: sinA,
                        r0: r0,
                        r1: r1,
                        width: (isCurrent ? 5.2 : 4.2) + strikeExpand,
                        color: palette.accent
                    )
                }

                if hasRim {
                    let r0 = m.spokeRadius(t: hasSnare ? 0.84 : 0.68)
                    let r1 = m.spokeRadius(t: 0.99)
                    drawRadialCapsule(
                        in: &context,
                        center: center,
                        cosA: cosA,
                        sinA: sinA,
                        r0: r0,
                        r1: r1,
                        width: (isCurrent ? 4.6 : 3.7) + strikeExpand * 0.8,
                        color: palette.verified
                    )
                }

                if hasHat {
                    let dotPos = CGPoint(x: center.x + cosA * m.hatDotRadius, y: center.y + sinA * m.hatDotRadius)
                    let dotR: CGFloat = (isCurrent ? 3.0 : 2.15) + strikeExpand * 0.45
                    context.fill(
                        Path(ellipseIn: CGRect(x: dotPos.x - dotR, y: dotPos.y - dotR, width: dotR * 2, height: dotR * 2)),
                        with: .color(isCurrent ? palette.accent : palette.secondaryInk.opacity(0.82))
                    )
                }

                // 4. Beat-fire ripple halo on struck active spoke during playback
                if isCurrent && hasBeatPulse && !voices.isEmpty {
                    let anchorR = m.compassRadius
                    let anchor = CGPoint(x: center.x + cosA * anchorR, y: center.y + sinA * anchorR)
                    let rippleR = 4.0 + 10.5 * beatFrac
                    let fade = Double(1.0 - beatFrac)
                    let beatColor: Color = hasRim && !hasKick && !hasSnare ? palette.verified : palette.accent
                    context.stroke(
                        Path(ellipseIn: CGRect(x: anchor.x - rippleR, y: anchor.y - rippleR, width: rippleR * 2, height: rippleR * 2)),
                        with: .color(beatColor.opacity(0.55 * fade)),
                        style: StrokeStyle(lineWidth: 1.5 * CGFloat(fade) + 0.4)
                    )
                }

                // 5. Crisp one-shot spring ripple halo on tapped spoke
                if hasTapPulse, let tapped = tappedStep, tapped == i {
                    let pulseColor: Color = {
                        switch brushVoice {
                        case .kick: return palette.ink
                        case .snare: return palette.accent
                        case .rim: return palette.verified
                        case .hat: return palette.secondaryInk
                        }
                    }()
                    let midR = m.spokeRadius(t: 0.55)
                    let tapAnchor = CGPoint(x: center.x + cosA * midR, y: center.y + sinA * midR)
                    let eased = 1.0 - pow(1.0 - Double(tapFrac), 2.2)
                    let pulseR = 6.0 + 15.0 * CGFloat(eased)
                    let fade = Double(1.0 - tapFrac)
                    context.stroke(
                        Path(ellipseIn: CGRect(x: tapAnchor.x - pulseR, y: tapAnchor.y - pulseR, width: pulseR * 2, height: pulseR * 2)),
                        with: .color(pulseColor.opacity(0.58 * fade)),
                        style: StrokeStyle(lineWidth: 1.8 * CGFloat(fade) + 0.45)
                    )
                }

                // 6. Unclipped cardinal numerals (01, 05, 09, 13) with >=16pt outer margin
                if isQuarter {
                    let labelPos = CGPoint(x: center.x + cosA * m.labelRadius, y: center.y + sinA * m.labelRadius)
                    let labelText = Text(String(format: "%02d", i + 1))
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(isCurrent ? palette.accent : palette.mutedInk)
                    context.draw(labelText, at: labelPos, anchor: .center)
                }
            }

            // Crisp single Indigo sweep arm needle
            let handCos = CGFloat(cos(handAngle))
            let handSin = CGFloat(sin(handAngle))
            let needleStart = CGPoint(
                x: center.x + handCos * (m.innerSpokeRadius - 5.0),
                y: center.y + handSin * (m.innerSpokeRadius - 5.0)
            )
            let needleEnd = CGPoint(
                x: center.x + handCos * (isPlaying ? (m.compassRadius + 2.5) : (m.innerSpokeRadius + 10.0)),
                y: center.y + handSin * (isPlaying ? (m.compassRadius + 2.5) : (m.innerSpokeRadius + 10.0))
            )
            var needle = Path()
            needle.move(to: needleStart)
            needle.addLine(to: needleEnd)
            context.stroke(
                needle,
                with: .color(isPlaying ? palette.accent : palette.mutedInk.opacity(0.55)),
                style: StrokeStyle(lineWidth: isPlaying ? 2.25 : 1.75, lineCap: .round)
            )

            if isPlaying {
                let haloR: CGFloat = 6.4
                context.fill(
                    Path(ellipseIn: CGRect(x: needleEnd.x - haloR, y: needleEnd.y - haloR, width: haloR * 2, height: haloR * 2)),
                    with: .color(palette.accent.opacity(0.22))
                )

                let tipR: CGFloat = 3.2
                context.fill(
                    Path(ellipseIn: CGRect(x: needleEnd.x - tipR, y: needleEnd.y - tipR, width: tipR * 2, height: tipR * 2)),
                    with: .color(palette.accent)
                )

                let coreR: CGFloat = 1.25
                context.fill(
                    Path(ellipseIn: CGRect(x: needleEnd.x - coreR, y: needleEnd.y - coreR, width: coreR * 2, height: coreR * 2)),
                    with: .color(palette.accentForeground.opacity(0.92))
                )
            }
        }
    }

    private func drawRadialCapsule(
        in context: inout GraphicsContext,
        center: CGPoint,
        cosA: CGFloat,
        sinA: CGFloat,
        r0: CGFloat,
        r1: CGFloat,
        width: CGFloat,
        color: Color
    ) {
        var capsulePath = Path()
        capsulePath.move(to: CGPoint(x: center.x + cosA * r0, y: center.y + sinA * r0))
        capsulePath.addLine(to: CGPoint(x: center.x + cosA * r1, y: center.y + sinA * r1))
        context.stroke(
            capsulePath,
            with: .color(color),
            style: StrokeStyle(lineWidth: width, lineCap: .round)
        )
    }
}
