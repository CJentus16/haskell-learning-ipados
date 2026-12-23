import SwiftUI

// MARK: - Playground Viewport Width Environment

private struct StudioPlaygroundWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

internal extension EnvironmentValues {
    var studioPlaygroundWidth: CGFloat {
        get { self[StudioPlaygroundWidthKey.self] }
        set { self[StudioPlaygroundWidthKey.self] = newValue }
    }
}

// MARK: - Interactive Playgrounds Entry & Sidebar Components

/// Spacious iPadOS detail workspace hosting the 5 tactile FP Instruments:
///   1. Cube Composer (Pure-Haskell Higher-Order Pipeline + Free Sandbox)
///   2. Enso Dataflow (Type-Adaptive Maybe / Either Short-Circuit Graph)
///   3. Optics / Lens (Immutable Nested Record Lens / Prism / Traversal Focal Inspector)
///   4. Strudel Rhythm (Single Signature 16-Step Radial Wheel + Safe Native Percussion Synth)
///   5. Strudel Studio (Multi-Instrument 4-Bar Pure-Functional Song Composer + Polyphonic DSP Synth + WAV Export)
public struct InteractivePlaygroundsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// Pre-seeded viewport width passed from `ReductionDetailView` so Frame 0 immediately renders
    /// at the real column width with zero `quantizedWidth == 0` narrow->wide teardown storm.
    private let containerWidth: CGFloat

    /// Fallback width measurement used only when hosted standalone with `containerWidth == 0`.
    @State private var measuredQuantizedWidth: CGFloat = 0

    /// Lazy per-lab keep-alive set: mounts strictly 1 lab on initial entry and retains visited labs
    /// for <1ms pure-GPU `.opacity` switching (zero `.id()` teardown, zero dual-tree spring).
    @State private var mountedLabs: Set<InteractivePlaygroundKind> = []

    public init(containerWidth: CGFloat = 0) {
        self.containerWidth = containerWidth
    }

    private static func quantizeWidth(_ raw: CGFloat) -> CGFloat {
        guard raw.isFinite, raw > 0 else { return 0 }
        return (raw / 24.0).rounded() * 24.0
    }

    private var effectivePlaygroundWidth: CGFloat {
        let seeded = Self.quantizeWidth(containerWidth)
        return seeded > 0 ? seeded : measuredQuantizedWidth
    }

    public var body: some View {
        let horizontalInset: CGFloat = horizontalSizeClass == .regular ? 28 : 16
        let activeKind = store.selectedPlayground
        let effectiveMounted = mountedLabs.union([activeKind])

        ZStack {
            ForEach(InteractivePlaygroundKind.allCases) { kind in
                if effectiveMounted.contains(kind) {
                    InteractivePlaygroundKeepAliveSlot(
                        kind: kind,
                        isSelected: activeKind == kind,
                        horizontalInset: horizontalInset
                    )
                }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { proxy in
            Self.quantizeWidth(proxy.size.width)
        } action: { newWidth in
            guard containerWidth <= 0, newWidth > 0, measuredQuantizedWidth != newWidth else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                measuredQuantizedWidth = newWidth
            }
        }
        .environment(\.studioPlaygroundWidth, effectivePlaygroundWidth)
        .onAppear {
            if !mountedLabs.contains(activeKind) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedLabs.insert(activeKind)
                }
            }
        }
        .onChange(of: store.selectedPlayground) { _, nextKind in
            if !mountedLabs.contains(nextKind) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedLabs.insert(nextKind)
                }
            }
        }
    }
}

/// Structurally constant per-lab keep-alive slot with its own `ScrollView` and pure-GPU `.opacity`
/// visibility transition (`0.14s .easeOut`). Isolates each lab's natural scroll height & position
/// while eliminating `.id()` teardown and dual-tree spring layout churn.
private struct InteractivePlaygroundKeepAliveSlot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let kind: InteractivePlaygroundKind
    let isSelected: Bool
    let horizontalInset: CGFloat

    @State private var visualSelected: Bool

    init(kind: InteractivePlaygroundKind, isSelected: Bool, horizontalInset: CGFloat) {
        self.kind = kind
        self.isSelected = isSelected
        self.horizontalInset = horizontalInset
        self._visualSelected = State(initialValue: isSelected)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                InteractivePlaygroundMasthead(kind: kind)
                HairlineDivider()
                labContent
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, horizontalInset)
            .padding(.top, 18)
            .padding(.bottom, 48)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .opacity(visualSelected ? 1.0 : 0.0)
        .allowsHitTesting(isSelected)
        .accessibilityHidden(!isSelected)
        .zIndex(isSelected ? 1 : 0)
        .onChange(of: isSelected) { _, active in
            guard visualSelected != active else { return }
            if reduceMotion {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    visualSelected = active
                }
            } else {
                withAnimation(.easeOut(duration: 0.14)) {
                    visualSelected = active
                }
            }
        }
    }

    @ViewBuilder
    private var labContent: some View {
        switch kind {
        case .cubeComposer:
            CubeComposerLabView()
        case .ensoDataflow:
            EnsoDataflowLabView()
        case .opticsLens:
            OpticsLensLabView()
        case .strudelRhythm:
            StrudelRhythmLabView()
        case .songStudio:
            StrudelSongStudioView()
        }
    }
}

private struct InteractivePlaygroundMasthead: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let kind: InteractivePlaygroundKind

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: kind.iconName)
                .font(EditorialFonts.scaled(17, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.accent)
                .frame(width: 38, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.accentTint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(palette.accent.opacity(0.24), lineWidth: 0.75)
                )
                .accessibilityHidden(true)

            Text(kind.title)
                .font(EditorialFonts.scaledHeading(fontScale, design: .serif))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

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

/// Reusable sidebar rows for the 4 Interactive FP Instruments, ready to embed inside `ReductionSidebarView`.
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
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        store.reductionSubmode = .playgrounds
                        store.selectedPlayground = kind
                    }
                },
                leading: {
                    StudioSidebarIndexBadge(kind.indexNumber, isSelected: isSelected)
                },
                trailing: {
                    EmptyView()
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
        case .opticsLens:
            return "不可变数据焦点镜"
        case .strudelRhythm:
            return "纯函数循环节拍"
        case .songStudio:
            return "多乐器编曲工作台"
        }
    }
}

// MARK: - Shared Hardware-Grade Tactile Ruler Scrubber

/// Braun / Teenage Engineering inspired precision hardware ruler scrubber.
/// Uses directional-intent `DragGesture(minimumDistance: 4)` so vertical `ScrollView` swipes
/// are never hijacked, paired with direct `SpatialTapGesture` tick snapping, crisp spring thumb
/// expansion, numeric detent bounce, >=44pt touch target, and full VoiceOver support.
internal struct StudioPrecisionScrubber: View {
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

        VStack(alignment: .leading, spacing: 4) {
            scrubberHeaderRow

            ZStack(alignment: .leading) {
                rulerCanvas(thumbHalfWidth: thumbHalfWidth)
                hardwareThumb(thumbX: thumbX, centerY: centerY)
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
                        handleDragChanged(gesture, safeWidth: safeWidth)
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

    private var scrubberHeaderRow: some View {
        let isReduceMotionEnabled = reduceMotion
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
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
    }

    private func rulerCanvas(thumbHalfWidth: CGFloat) -> some View {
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
                    if isSelectedTick { return accentColor.opacity(0.85) }
                    if isZeroDatum { return palette.ink.opacity(isDisabled ? 0.25 : 0.65) }
                    if isCovered { return accentColor.opacity(isMajor ? 0.55 : 0.30) }
                    return isMajor ? palette.structuralRule.opacity(0.65) : palette.hairline.opacity(0.85)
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

            let railH: CGFloat = 4.0
            let railRect = CGRect(x: localTrackLeft, y: midY - railH * 0.5, width: localTrackWidth, height: railH)
            context.fill(
                Path(roundedRect: railRect, cornerRadius: railH * 0.5),
                with: .color(palette.linen)
            )

            let activeW = max(railH, normalizedFraction * localTrackWidth)
            let activeRect = CGRect(x: localTrackLeft, y: midY - railH * 0.5, width: activeW, height: railH)
            context.fill(
                Path(roundedRect: activeRect, cornerRadius: railH * 0.5),
                with: .color(isDisabled ? palette.mutedInk.opacity(0.35) : accentColor)
            )
        }
        .allowsHitTesting(false)
    }

    private func hardwareThumb(thumbX: CGFloat, centerY: CGFloat) -> some View {
        let thumbW: CGFloat = isDragging ? 22 : 18
        let thumbH: CGFloat = isDragging ? 28 : 24
        return ZStack {
            if isDragging && !isDisabled {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(accentColor.opacity(0.16))
                    .frame(width: thumbW + 8, height: thumbH + 8)
                    .transition(.scale(scale: 0.78).combined(with: .opacity))
            }

            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                .fill(palette.elevatedSurface)
                .frame(width: thumbW, height: thumbH)

            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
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

    private func handleDragChanged(_ gesture: DragGesture.Value, safeWidth: CGFloat) {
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
}


// MARK: - Isolated Active-Mode Audio Guard (Zero Playground Body Re-Evaluation on Tab Switch)

/// Stops `AVAudioEngine` playback immediately when switching away from `.reduction`
/// without forcing `StrudelRhythmLabView.body` or `StrudelSongStudioView.body` to observe `store.activeMode`.
internal struct ReductionActiveModeAudioGuard: View {
    @Environment(AppStateStore.self) private var store
    let onDeactivate: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.activeMode) { _, newMode in
                if newMode != .reduction {
                    onDeactivate()
                }
            }
    }
}
