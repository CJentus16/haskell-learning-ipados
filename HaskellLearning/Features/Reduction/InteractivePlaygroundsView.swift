import AVFoundation
import SwiftUI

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

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    playgroundMasthead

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
                .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
                .padding(.top, 18)
                .padding(.bottom, 44)
                .frame(maxWidth: .infinity, alignment: .center)
                .studioArchitecturalSettle(store.selectedPlayground)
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
                subtitle: kind.subtitle,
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

// MARK: - ====================================================================
// MARK: - INSTRUMENT 1: CUBE COMPOSER (Pure-Haskell Higher-Order Pipeline)
// MARK: - ====================================================================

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

    func apply(to input: [Int]) -> [Int] {
        switch self {
        case .mapAdd1:
            return input.map { $0 + 1 }
        case .mapMul2:
            return input.map { $0 * 2 }
        case .mapSub1:
            return input.map { $0 - 1 }
        case .filterEven:
            return input.filter { $0 % 2 == 0 }
        case .filterGt3:
            return input.filter { $0 > 3 }
        case .reverse:
            return Array(input.reversed())
        case .take3:
            return Array(input.prefix(3))
        case .drop1:
            return Array(input.dropFirst(1))
        case .concatStep:
            return input.flatMap { [$0, $0 + 1] }
        case .concatDup:
            return input.flatMap { [$0, $0] }
        case .zipWithAddIdx:
            return input.enumerated().map { $0.element + ($0.offset + 1) }
        case .zipWithMulIdx:
            return input.enumerated().map { $0.element * ($0.offset + 1) }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var puzzleIndex: Int = 0
    @State private var stages: [CubeStageItem] = CubeComposerPuzzle.all[0].initialOperations.map { CubeStageItem(operation: $0) }
    @State private var showHint: Bool = false

    private let maxStages = 6

    public init() {}

    private var puzzle: CubeComposerPuzzle {
        CubeComposerPuzzle.all[min(max(puzzleIndex, 0), CubeComposerPuzzle.all.count - 1)]
    }

    private var intermediateSnapshots: [(stage: CubeStageItem, output: [Int])] {
        var current = puzzle.input
        var result: [(CubeStageItem, [Int])] = []
        result.reserveCapacity(stages.count)
        for stage in stages {
            current = stage.operation.apply(to: current)
            result.append((stage, current))
        }
        return result
    }

    private var finalOutput: [Int] {
        intermediateSnapshots.last?.output ?? puzzle.input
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
        VStack(alignment: .leading, spacing: 16) {
            puzzleSelectorStrip
            pipelineStageCard
            functionDockCard
            haskellExpressionCard
        }
        .onChange(of: finalOutput) { _, newValue in
            if newValue == puzzle.target {
                StudioHaptics.success()
                store.markPlaygroundSolved(puzzle.id, xp: 25)
            }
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

    // MARK: Live Intermediate State Pipeline Plate

    private var pipelineStageCard: some View {
        let snapshots = intermediateSnapshots

        return VStack(alignment: .leading, spacing: 14) {
            // Header row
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
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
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
            }

            HairlineDivider()

            // Input sequence row
            sequenceRow(
                badge: "输入序列",
                badgeTone: .neutral,
                values: puzzle.input,
                highlightAsVerified: false
            )

            // User-composed intermediate stages
            if snapshots.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                    Text("轻点下方高阶函数积木，在此构建纯函数转换流水线")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(palette.hairline)
                )
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(snapshots.enumerated()), id: \.element.stage.id) { idx, entry in
                        let isLast = idx == snapshots.count - 1
                        cubeStageRow(
                            index: idx,
                            stage: entry.stage,
                            intermediateValues: entry.output,
                            isLast: isLast,
                            isVerifiedEnd: isLast && isMatched
                        )
                    }
                }
            }

            // Target comparison banner
            targetComparisonBlock
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    isMatched ? palette.verified.opacity(0.45) : palette.hairline,
                    lineWidth: isMatched ? 1.25 : (palette.isHighContrast ? 1.0 : 0.5)
                )
        )
    }

    private func cubeStageRow(
        index: Int,
        stage: CubeStageItem,
        intermediateValues: [Int],
        isLast: Bool,
        isVerifiedEnd: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Subtle vertical architectural stem
            HStack(spacing: 6) {
                Rectangle()
                    .fill(isVerifiedEnd ? palette.verified.opacity(0.6) : palette.accent.opacity(0.45))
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

                // Live intermediate geometric sequence rendered directly beneath stage
                HStack(alignment: .center, spacing: 10) {
                    Text("→")
                        .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(isVerifiedEnd ? palette.verified : palette.accent)

                    if intermediateValues.isEmpty {
                        Text("[]  (空序列)")
                            .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                    } else {
                        CubeTokenStripView(
                            values: intermediateValues,
                            verified: isVerifiedEnd
                        )
                    }

                    Spacer(minLength: 4)

                    Text("\(intermediateValues.count) 项")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isVerifiedEnd ? palette.idiomaticSurface : palette.codeWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isVerifiedEnd ? palette.verified.opacity(0.45) : palette.hairline,
                        lineWidth: isVerifiedEnd ? 1.0 : 0.6
                    )
            )
        }
    }

    private var targetComparisonBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HairlineDivider()

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        EditorialBadge(
                            "目标序列",
                            tone: isMatched ? .verified : .accent,
                            systemImage: isMatched ? "checkmark.circle.fill" : "flag.checkered"
                        )

                        Text(isMatched ? "输出完全一致，纯函数组合验证通过" : "调整上方函数组合以匹配目标序列")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(isMatched ? palette.verified : palette.secondaryInk)
                    }

                    CubeTokenStripView(values: puzzle.target, verified: isMatched)
                }

                Spacer(minLength: 8)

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
                }
            }
        }
    }

    private func sequenceRow(
        badge: String,
        badgeTone: EditorialBadgeTone,
        values: [Int],
        highlightAsVerified: Bool
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            EditorialBadge(badge, tone: badgeTone)
            CubeTokenStripView(values: values, verified: highlightAsVerified)
            Spacer(minLength: 4)
            Text("[\(values.map(String.init).joined(separator: ", "))]")
                .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
        }
    }

    // MARK: Function Palette Dock

    private var functionDockCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("高阶函数积木")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                Text("轻点追加至流水线 · 最多 \(maxStages) 阶")
                    .font(EditorialFonts.scaledFootnote(fontScale))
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
                                .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.ink)

                            Text(op.categoryNote)
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                        }
                        .padding(.horizontal, 12)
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
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.linen.opacity(palette.isDark ? 0.48 : 0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    // MARK: Live Composed Haskell Expression

    private var haskellExpressionCard: some View {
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

                Text("右向左组合 (f . g) x = f (g x)")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text(HaskellSyntaxHighlighter.highlight(composedHaskellExpression, onDarkWell: palette.isDark))
                        .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: true, vertical: false)

                    Text("-- => [\(finalOutput.map(String.init).joined(separator: ", "))]")
                        .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isMatched ? palette.verified : palette.mutedInk)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(HaskellSyntaxHighlighter.highlight(composedHaskellExpression, onDarkWell: palette.isDark))
                        .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("-- => [\(finalOutput.map(String.init).joined(separator: ", "))]")
                        .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isMatched ? palette.verified : palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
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
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            stages.append(CubeStageItem(operation: op))
        }
    }

    private func removeStage(at index: Int) {
        guard stages.indices.contains(index) else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            stages.remove(at: index)
        }
    }

    private func moveStage(at index: Int, delta: Int) {
        let target = index + delta
        guard stages.indices.contains(index), stages.indices.contains(target) else { return }
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            stages.swapAt(index, target)
        }
    }
}

// MARK: Cube Sculptural Geometric Tiles (2+1 Monochrome-to-Indigo)

private struct CubeTokenStripView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let values: [Int]
    let verified: Bool

    var body: some View {
        EditorialFlowLayout(horizontalSpacing: 7, verticalSpacing: 7) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                CubeGeometricTile(value: value, verified: verified)
            }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var mode: EnsoPipelineMode = .maybe
    @State private var inputIsPresent: Bool = true
    @State private var inputInt: Int = 12
    @State private var selectedMap: EnsoPureMap = .times2
    @State private var divisor: Int = 2

    public init() {}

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
        VStack(alignment: .leading, spacing: 16) {
            modeHeaderBar
            dataflowStageCard
            monadicCodeCard
        }
        .onChange(of: node3Value) { _, newValue in
            if !newValue.isValid {
                store.markPlaygroundSolved("enso-shortcircuit", xp: 25)
            }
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

    // MARK: 4-Node Visual Dataflow Stage with Single-Canvas Cubic Bézier Wires

    private var dataflowStageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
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

            ViewThatFits(in: .horizontal) {
                ensoFourColumnGraph
                    .frame(minWidth: 740)

                ensoTwoByTwoGraph
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
    }

    private var ensoNodeHeight: CGFloat {
        fontScale == .large ? 252 : 236
    }

    private var ensoFourColumnGraph: some View {
        let nodeGap: CGFloat = 22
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
                    palette: palette
                )
            }
            .allowsHitTesting(false)
        }
    }

    private var ensoTwoByTwoGraph: some View {
        let nodeGap: CGFloat = 20
        let rowGap: CGFloat = 40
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
                    palette: palette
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
            title: "输入值",
            isShortCircuited: !node1Value.isValid,
            isTerminalSuccess: false,
            preview: node1Value.formatted(mode: mode),
            previewTone: node1Value.isValid ? .accent : .fault
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    ensoMiniToggle(title: validTitle, active: inputIsPresent, tone: .accent) {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            inputIsPresent = true
                        }
                    }
                    ensoMiniToggle(title: failTitle, active: !inputIsPresent, tone: .fault) {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            inputIsPresent = false
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Int")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                        Spacer()
                        Text("\(inputInt)")
                            .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(inputIsPresent ? palette.ink : palette.mutedInk)
                    }

                    Slider(
                        value: Binding(
                            get: { Double(inputInt) },
                            set: { newVal in
                                let rounded = Int(newVal.rounded())
                                if rounded != inputInt {
                                    inputInt = rounded
                                    StudioHaptics.selection()
                                }
                            }
                        ),
                        in: -6...18,
                        step: 1
                    )
                    .tint(palette.accent)
                    .disabled(!inputIsPresent)
                    .opacity(inputIsPresent ? 1.0 : 0.38)
                    .accessibilityLabel("输入整数值")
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
                    } label: {
                        Text(fn.haskellCode)
                            .font(EditorialFonts.scaledCode(12, weight: selected ? .bold : .medium, scale: fontScale))
                            .foregroundStyle(selected ? palette.accentForeground : palette.ink)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(selected ? palette.accent : palette.folio)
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
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("safeDiv")
                        .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                    Spacer()
                    Text(divisor == 0 ? "d = 0 !" : "d = \(divisor)")
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(divisor == 0 ? palette.fault : palette.ink)
                }

                Slider(
                    value: Binding(
                        get: { Double(divisor) },
                        set: { newVal in
                            let rounded = Int(newVal.rounded())
                            if rounded != divisor {
                                divisor = rounded
                                StudioHaptics.selection()
                            }
                        }
                    ),
                    in: 0...6,
                    step: 1
                )
                .tint(divisor == 0 ? palette.fault : palette.accent)
                .opacity(upstreamFailed ? 0.42 : 1.0)
                .accessibilityLabel("除数参数")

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
            title: "终态输出",
            isShortCircuited: !isValid,
            isTerminalSuccess: isValid,
            preview: mode.typeSignature,
            previewTone: .neutral
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text(node3Value.formatted(mode: mode))
                    .font(EditorialFonts.scaledCode(16.5, weight: .bold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isValid ? palette.verified : palette.fault)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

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
            if isShortCircuited { return palette.fault.opacity(0.45) }
            if isTerminalSuccess { return palette.verified.opacity(0.50) }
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
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isShortCircuited ? palette.antiPatternSurface : (isTerminalSuccess ? palette.idiomaticSurface : palette.codeWell))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isShortCircuited || isTerminalSuccess ? 1.0 : 0.65)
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
                    .minimumScaleFactor(0.78)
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
                    .strokeBorder(previewBorderColor(for: previewTone), lineWidth: 0.6)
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
                        .fill(active ? activeColor : palette.folio)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(active ? activeColor : palette.hairline, lineWidth: 0.7)
                )
        }
        .buttonStyle(StudioTactileButtonStyle())
    }

    private var monadicCodeCard: some View {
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
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
    }
}

/// Adaptive width-aware container wrapper so EnsoDataflow switches smoothly between 4-column and 2×2 without clipping.
private struct EnsoWireCanvas: View {
    let isFourColumn: Bool
    let nodeWidth: CGFloat
    let nodeHeight: CGFloat
    let nodeGap: CGFloat
    let rowGap: CGFloat
    let wire1Valid: Bool
    let wire2Valid: Bool
    let wire3Valid: Bool
    let palette: EditorialPalette

    var body: some View {
        Canvas { context, _ in
            let portYOffset = (nodeHeight - 34) * 0.5

            if isFourColumn {
                let y = portYOffset
                drawWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: y),
                    to: CGPoint(x: nodeWidth + nodeGap, y: y),
                    color: wire1Valid ? palette.accent : palette.fault,
                    dashed: !wire1Valid
                )
                let x2Start = nodeWidth * 2 + nodeGap
                drawWire(
                    in: &context,
                    from: CGPoint(x: x2Start, y: y),
                    to: CGPoint(x: x2Start + nodeGap, y: y),
                    color: wire2Valid ? palette.accent : palette.fault,
                    dashed: !wire2Valid
                )
                let x3Start = nodeWidth * 3 + nodeGap * 2
                drawWire(
                    in: &context,
                    from: CGPoint(x: x3Start, y: y),
                    to: CGPoint(x: x3Start + nodeGap, y: y),
                    color: wire3Valid ? palette.verified : palette.fault,
                    dashed: !wire3Valid
                )
            } else {
                let yRow1 = portYOffset
                let yRow2 = nodeHeight + rowGap + portYOffset

                // Node 1 -> Node 2
                drawWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: yRow1),
                    to: CGPoint(x: nodeWidth + nodeGap, y: yRow1),
                    color: wire1Valid ? palette.accent : palette.fault,
                    dashed: !wire1Valid
                )

                // S-Curve: Node 2 bottom-center -> Node 3 top-center (clear air gap outside pill & card border)
                let sStart = CGPoint(x: nodeWidth * 1.5 + nodeGap, y: nodeHeight + 6)
                let sEnd = CGPoint(x: nodeWidth * 0.5, y: nodeHeight + rowGap - 6)
                drawSCurveWire(
                    in: &context,
                    from: sStart,
                    to: sEnd,
                    color: wire2Valid ? palette.accent : palette.fault,
                    dashed: !wire2Valid
                )

                // Node 3 -> Node 4
                drawWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: yRow2),
                    to: CGPoint(x: nodeWidth + nodeGap, y: yRow2),
                    color: wire3Valid ? palette.verified : palette.fault,
                    dashed: !wire3Valid
                )
            }
        }
    }

    private func drawWire(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color,
        dashed: Bool
    ) {
        let midX = (start.x + end.x) * 0.5
        var path = Path()
        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: midX, y: start.y),
            control2: CGPoint(x: midX, y: end.y)
        )

        let style = dashed
            ? StrokeStyle(lineWidth: 2.0, lineCap: .round, dash: [5, 4])
            : StrokeStyle(lineWidth: 2.25, lineCap: .round)
        context.stroke(path, with: .color(color), style: style)

        // Clean socket dots
        let r: CGFloat = 3.2
        context.fill(Path(ellipseIn: CGRect(x: start.x - r, y: start.y - r, width: r * 2, height: r * 2)), with: .color(color))
        context.fill(Path(ellipseIn: CGRect(x: end.x - r, y: end.y - r, width: r * 2, height: r * 2)), with: .color(color))
    }

    private func drawSCurveWire(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color,
        dashed: Bool
    ) {
        let midY = (start.y + end.y) * 0.5
        var path = Path()
        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: start.x, y: midY),
            control2: CGPoint(x: end.x, y: midY)
        )

        let style = dashed
            ? StrokeStyle(lineWidth: 2.0, lineCap: .round, dash: [5, 4])
            : StrokeStyle(lineWidth: 2.25, lineCap: .round)
        context.stroke(path, with: .color(color), style: style)

        let r: CGFloat = 3.0
        context.fill(Path(ellipseIn: CGRect(x: start.x - r, y: start.y - r, width: r * 2, height: r * 2)), with: .color(color))
        context.fill(Path(ellipseIn: CGRect(x: end.x - r, y: end.y - r, width: r * 2, height: r * 2)), with: .color(color))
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
        case .classic: return "bd ~ sn ~ hh ~ sn ~"
        case .syncopated: return "bd hh sn hh"
        case .minimal: return "bd ~ ~ sn ~ bd hh ~"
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
    @Environment(\.isWorkspaceActive) private var isWorkspaceActive
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var preset: StrudelPreset = .classic
    @State private var activeTransforms: [StrudelTransform] = [.every2Rev, .euclid5]
    @State private var bpm: Int = 116
    @State private var isPlaying: Bool = false
    @State private var currentStep: Int = 0
    @State private var currentCycle: Int = 0
    @State private var stepTask: Task<Void, Never>? = nil
    @State private var audioEngine = StudioRhythmAudioEngine()

    public init() {}

    private var cycle1Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 0)
    }

    private var cycle2Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 1)
    }

    private var activeDisplaySteps: [Set<RhythmVoice>] {
        currentCycle % 2 == 0 ? cycle1Steps : cycle2Steps
    }

    private var tidalExpression: String {
        let base = "sound \"\(preset.tidalPattern)\""
        guard !activeTransforms.isEmpty else { return base }
        let chain = activeTransforms.reversed().map(\.haskellCode).joined(separator: " . ")
        return "\(chain) $ \(base)"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            transportAndPresetBar
            sequencerInstrumentsGrid
            transformCombinatorCard
            tidalExpressionCard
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

    // MARK: Transport & Preset Strip

    private var transportAndPresetBar: some View {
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

                tempoStepper
                playToggleButton
            }

            VStack(alignment: .leading, spacing: 10) {
                StudioSlidingSegmentedControl(
                    options: StrudelPreset.allCases,
                    selection: $preset,
                    style: .fullWidth,
                    accessibilityTitle: "选择基础节奏型",
                    title: \.title
                )
                HStack(spacing: 10) {
                    tempoStepper
                    Spacer()
                    playToggleButton
                }
            }
        }
    }

    private var tempoStepper: some View {
        HStack(spacing: 2) {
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
                .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 8)
        }
        .background(Capsule(style: .continuous).fill(palette.folio))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.6))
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
                Text(isPlaying ? "停止试听" : "试听节拍")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
        .accessibilityLabel(isPlaying ? "停止节拍试听" : "开始试听节拍")
    }

    // MARK: Dual OP-1 Sequencer Surface (Circular Cycle Wheel + Linear 2-Cycle Matrix)

    private var sequencerInstrumentsGrid: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                circularCycleWheelCard
                    .frame(width: 264)
                linearStepMatrixCard
                    .frame(maxWidth: .infinity)
            }

            VStack(alignment: .leading, spacing: 16) {
                circularCycleWheelCard
                linearStepMatrixCard
            }
        }
    }

    private var circularCycleWheelCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("16 步周期环")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                Spacer()
                EditorialBadge(isPlaying ? "C\((currentCycle % 2) + 1) · 播放中" : "已就绪", tone: isPlaying ? .accent : .neutral)
            }

            ZStack {
                StrudelCycleWheelCanvas(
                    steps: activeDisplaySteps,
                    activeStep: currentStep,
                    isPlaying: isPlaying,
                    palette: palette
                )
                .frame(height: 214)

                // Clean open architectural center readout (ZERO concentric bullseyes)
                VStack(spacing: 2) {
                    Text(String(format: "%02d", currentStep + 1))
                        .font(EditorialFonts.scaledCode(24, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isPlaying ? palette.accent : palette.ink)
                    Text("CYCLE \((currentCycle % 2) + 1)")
                        .font(EditorialFonts.scaledCode(10, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.6)
        )
    }

    private var linearStepMatrixCard: some View {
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
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.6)
        )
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

    // MARK: Composable Pure Transforms Dock

    private var transformCombinatorCard: some View {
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
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.linen.opacity(palette.isDark ? 0.48 : 0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    // MARK: Live Tidal / Haskell Expression Well

    private var tidalExpressionCard: some View {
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
                .padding(.vertical, 2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
    }

    // MARK: Pure Evaluation & Playback Lifecycle

    private func evaluateCycle(index: Int) -> [Set<RhythmVoice>] {
        var steps = preset.baseSteps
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

        stepTask = Task { @MainActor in
            var step = 0
            var cycle = 0
            while !Task.isCancelled && isPlaying {
                currentStep = step
                currentCycle = cycle
                let steps = evaluateCycle(index: cycle)
                audioEngine.trigger(steps[step])

                let stepSeconds = 60.0 / Double(max(bpm, 60)) / 4.0
                let sleepNanos = UInt64(stepSeconds * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepNanos)
                guard !Task.isCancelled else { break }

                step = (step + 1) % 16
                if step == 0 {
                    cycle += 1
                }
            }
        }
    }

    private func stopPlayback() {
        stepTask?.cancel()
        stepTask = nil
        isPlaying = false
        audioEngine.stopAndRelease()
    }
}

/// Minimalist OP-1 inspired 16-step radial sequencer canvas (single crisp perimeter track, ZERO concentric bullseyes).
private struct StrudelCycleWheelCanvas: View {
    let steps: [Set<RhythmVoice>]
    let activeStep: Int
    let isPlaying: Bool
    let palette: EditorialPalette

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let radius = min(size.width, size.height) * 0.42

            // Single delicate outer architectural 16-gon rail (not concentric bullseye rings)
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
            context.stroke(rail, with: .color(palette.hairline), lineWidth: 1.0)

            // 16 discrete radial step ticks & voice blocks
            for i in 0..<16 {
                let angle = (Double(i) / 16.0) * 2.0 * .pi - (.pi * 0.5)
                let cosA = CGFloat(cos(angle))
                let sinA = CGFloat(sin(angle))
                let isQuarter = (i % 4 == 0)
                let isCurrent = isPlaying && (i == activeStep)
                let voices = steps[i]

                let innerR = radius - (isQuarter ? 11 : 6)
                let outerR = radius + (voices.isEmpty ? 3 : 11)
                let p0 = CGPoint(x: center.x + cosA * innerR, y: center.y + sinA * innerR)
                let p1 = CGPoint(x: center.x + cosA * outerR, y: center.y + sinA * outerR)

                var tick = Path()
                tick.move(to: p0)
                tick.addLine(to: p1)

                let strokeColor: Color = {
                    if isCurrent { return palette.accent }
                    if voices.contains(.kick) { return palette.ink }
                    if voices.contains(.snare) { return palette.accent.opacity(0.82) }
                    if voices.contains(.rim) { return palette.verified }
                    if voices.contains(.hat) { return palette.secondaryInk }
                    return isQuarter ? palette.structuralRule.opacity(0.6) : palette.hairline
                }()

                let lineWidth: CGFloat = isCurrent ? 3.5 : (voices.isEmpty ? (isQuarter ? 1.4 : 0.9) : 2.8)
                context.stroke(tick, with: .color(strokeColor), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                // Active step node indicator on perimeter
                if !voices.isEmpty || isCurrent {
                    let nodeCenter = CGPoint(x: center.x + cosA * radius, y: center.y + sinA * radius)
                    let nodeR: CGFloat = isCurrent ? 4.5 : 3.0
                    let rect = CGRect(x: nodeCenter.x - nodeR, y: nodeCenter.y - nodeR, width: nodeR * 2, height: nodeR * 2)
                    context.fill(Path(roundedRect: rect, cornerRadius: 2.0), with: .color(strokeColor))
                }
            }

            // Crisp single Indigo playhead needle pointing to active step
            let playAngle = (Double(activeStep) / 16.0) * 2.0 * .pi - (.pi * 0.5)
            let needleStart = CGPoint(
                x: center.x + CGFloat(cos(playAngle)) * (radius * 0.54),
                y: center.y + CGFloat(sin(playAngle)) * (radius * 0.54)
            )
            let needleEnd = CGPoint(
                x: center.x + CGFloat(cos(playAngle)) * (radius - 13),
                y: center.y + CGFloat(sin(playAngle)) * (radius - 13)
            )
            var needle = Path()
            needle.move(to: needleStart)
            needle.addLine(to: needleEnd)
            context.stroke(
                needle,
                with: .color(isPlaying ? palette.accent : palette.mutedInk.opacity(0.55)),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
            )
        }
    }
}
