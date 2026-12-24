import SwiftUI
import UIKit

// MARK: - Native-Grade Pure-GPU Gliding Segmented Control (Converged to StudioLiquidSegmentedControl)

/// Layout style for `StudioSlidingSegmentedControl` and `StudioLiquidSegmentedControl`.
public enum StudioSegmentedControlStyle: Sendable, Equatable {
    /// Stretches segments evenly across available width (ideal for sidebars & stacked mode bars).
    case fullWidth
    /// Intrinsic-width compact pill capsule (ideal for inline headers & toolbars).
    case compact
}

/// Crisp Apple-studio sliding segmented control converged onto `StudioLiquidSegmentedControl`'s
/// pure-GPU liquid-stretch thumb, track, specular rim, typography, and interactive scrub physics
/// (zero `matchedGeometryEffect`, 100% backwards-compatible public API).
public struct StudioSlidingSegmentedControl<Option: Hashable & Identifiable>: View {
    public let options: [Option]
    @Binding public var selection: Option
    public var style: StudioSegmentedControlStyle
    public var accessibilityTitle: String?
    private let titleProvider: (Option) -> String
    private let systemImageProvider: ((Option) -> String?)?
    private let badgeProvider: ((Option) -> String?)?

    public init(
        options: [Option],
        selection: Binding<Option>,
        style: StudioSegmentedControlStyle = .fullWidth,
        accessibilityTitle: String? = nil,
        title: @escaping (Option) -> String,
        systemImage: ((Option) -> String?)? = nil,
        badge: ((Option) -> String?)? = nil
    ) {
        self.options = options
        self._selection = selection
        self.style = style
        self.accessibilityTitle = accessibilityTitle
        self.titleProvider = title
        self.systemImageProvider = systemImage
        self.badgeProvider = badge
    }

    public var body: some View {
        StudioLiquidSegmentedControl(
            options: options,
            selection: selection,
            style: style,
            accessibilityTitle: accessibilityTitle,
            title: titleProvider,
            systemImage: systemImageProvider,
            badge: badgeProvider
        ) { next in
            selection = next
        }
    }
}

private struct OptionalAccessibilityLabelModifier: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label, !label.isEmpty {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

// MARK: - 120fps Pure-GPU Liquid Sub-Tab Controls (Zero matchedGeometryEffect)

private struct StudioLiquidSegmentRectSnapshot: Equatable {
    let minX: CGFloat
    let width: CGFloat
}

/// Pure-GPU `Animatable` liquid-stretch sliding capsule thumb for `StudioLiquidSegmentedControl`.
/// Physically elongates along velocity (`scaleX` up to `1.14`, `scaleY` down to `0.94`) during
/// both tap-flight glides and interactive finger drag-scrubbing, settling crisply back to `1.0`.
private struct StudioLiquidSegmentedThumb: View, Animatable {
    var centerX: CGFloat
    var width: CGFloat
    var stretchFactor: CGFloat

    let height: CGFloat
    let travelFromX: CGFloat
    let travelToX: CGFloat
    let fillColor: Color
    let borderColor: Color
    let isDark: Bool
    let isHighContrast: Bool
    let reduceMotion: Bool

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get {
            AnimatablePair(AnimatablePair(centerX, width), stretchFactor)
        }
        set {
            centerX = newValue.first.first
            width = newValue.first.second
            stretchFactor = newValue.second
        }
    }

    private var effectiveStretch: CGFloat {
        guard !reduceMotion else { return 0 }
        let travelSpan = abs(travelToX - travelFromX)
        let glideStretch: CGFloat
        if travelSpan > 2.0 {
            let rawProgress = (centerX - travelFromX) / (travelToX - travelFromX)
            let clamped = min(max(rawProgress, 0.0), 1.0)
            let bell = CGFloat(sin(Double.pi * Double(clamped)))
            let distanceWeight = min(max(travelSpan / 130.0, 0.54), 1.0)
            glideStretch = bell * distanceWeight
        } else {
            glideStretch = 0
        }
        return min(max(glideStretch, stretchFactor), 1.0)
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.14 * stretch
        let scaleY = 1.0 - 0.06 * stretch
        let safeWidth = max(width, 28)

        Capsule(style: .continuous)
            .fill(fillColor)
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: isHighContrast
                                ? [borderColor, borderColor]
                                : [
                                    isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.85),
                                    borderColor,
                                    borderColor.opacity(0.75)
                                ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: isHighContrast ? 1.0 : 0.6
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.30 : 0.08),
                radius: 3.5,
                x: 0,
                y: 1.0
            )
            .frame(width: safeWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: centerX - safeWidth * 0.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 120fps pure-GPU liquid-stretch segmented sub-tab control matching `StudioModeSwitcherCapsule`.
/// Supports instant tap-flight glide AND 1:1 interactive finger drag-scrubbing with rubber-band
/// edge resistance, boundary haptic ticks (`UISelectionFeedbackGenerator`), and decoupled
/// non-animated downstream `onSelect` dispatch so heavy `List`/detail mutations never hitch the pill.
public struct StudioLiquidSegmentedControl<Option: Hashable & Identifiable>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let options: [Option]
    public let selection: Option
    public let style: StudioSegmentedControlStyle
    public let accessibilityTitle: String?
    private let titleProvider: (Option) -> String
    private let systemImageProvider: ((Option) -> String?)?
    private let badgeProvider: ((Option) -> String?)?
    private let accessibilityIdProvider: ((Option) -> String)?
    private let onSelect: (Option) -> Void

    private static var trackPadding: CGFloat { 3 }
    private static var segmentSpacing: CGFloat { 2 }
    private var pillHeight: CGFloat { style == .fullWidth ? 34 : 30 }
    private var segmentHorizontalPadding: CGFloat { style == .fullWidth ? 10 : 12 }
    private var segmentFontBaseSize: CGFloat { style == .fullWidth ? 13 : 12.5 }
    private static var liquidSpring: Animation { .interactiveSpring(response: 0.30, dampingFraction: 0.80) }
    private static var scrubSpring: Animation { .interactiveSpring(response: 0.12, dampingFraction: 0.85) }

    private struct ThumbAnimKey: Equatable {
        let selectionId: Option.ID
        let isScrubbing: Bool
        let dragCenterX: CGFloat
        let dragWidth: CGFloat
        let dragStretch: CGFloat
    }

    @State private var visualSelection: Option
    @State private var trackSpaceId: String = "studioSegTrack_\(UUID().uuidString)"
    @State private var segmentRects: [Option.ID: CGRect] = [:]
    @State private var measuredTrackWidth: CGFloat = 0

    // Interactive drag-scrub & tap-flight physics state
    @State private var isScrubbing: Bool = false
    @State private var scrubbingOption: Option? = nil
    @State private var pressedOption: Option? = nil
    @State private var dragStartLocation: CGPoint? = nil
    @State private var dragCancelledByVerticalScroll: Bool = false
    @State private var dragCenterX: CGFloat = 0
    @State private var dragWidth: CGFloat = 64
    @State private var dragStretch: CGFloat = 0
    @State private var lastDragSampleX: CGFloat = 0
    @State private var lastDragSampleTime: TimeInterval = 0
    @State private var travelFromX: CGFloat = 0
    @State private var travelToX: CGFloat = 0

    public init(
        options: [Option],
        selection: Option,
        title: @escaping (Option) -> String,
        accessibilityId: ((Option) -> String)? = nil,
        onSelect: @escaping (Option) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.style = .fullWidth
        self.accessibilityTitle = nil
        self.titleProvider = title
        self.systemImageProvider = nil
        self.badgeProvider = nil
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    public init(
        options: [Option],
        selection: Option,
        style: StudioSegmentedControlStyle = .fullWidth,
        accessibilityTitle: String? = nil,
        title: @escaping (Option) -> String,
        systemImage: ((Option) -> String?)? = nil,
        badge: ((Option) -> String?)? = nil,
        accessibilityId: ((Option) -> String)? = nil,
        onSelect: @escaping (Option) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.style = style
        self.accessibilityTitle = accessibilityTitle
        self.titleProvider = title
        self.systemImageProvider = systemImage
        self.badgeProvider = badge
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    private var highlightedOption: Option {
        isScrubbing ? (scrubbingOption ?? visualSelection) : visualSelection
    }

    private var trackFill: Color {
        palette.segmentedTrack
    }

    private var thumbFill: Color {
        palette.segmentedThumb
    }

    private var thumbBorder: Color {
        palette.segmentedThumbBorder
    }

    public var body: some View {
        let thumbAnimKey = ThumbAnimKey(
            selectionId: visualSelection.id,
            isScrubbing: isScrubbing,
            dragCenterX: dragCenterX,
            dragWidth: dragWidth,
            dragStretch: dragStretch
        )

        HStack(spacing: Self.segmentSpacing) {
            ForEach(options) { option in
                segmentLabel(for: option)
            }
        }
        .padding(Self.trackPadding)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            updateTrackWidthIfNeeded(newWidth)
        }
        .background(alignment: .leading) {
            GeometryReader { proxy in
                let trackWidth = proxy.size.width
                let restingRect = resolvedRect(for: visualSelection, trackWidth: trackWidth)
                let thumbCenterX = isScrubbing ? dragCenterX : restingRect.midX
                let thumbWidth = isScrubbing ? dragWidth : restingRect.width
                let thumbStretch = isScrubbing ? dragStretch : 0

                if !options.isEmpty && thumbWidth > 1 {
                    StudioLiquidSegmentedThumb(
                        centerX: thumbCenterX,
                        width: thumbWidth,
                        stretchFactor: thumbStretch,
                        height: pillHeight,
                        travelFromX: isScrubbing ? 0 : travelFromX,
                        travelToX: isScrubbing ? 0 : travelToX,
                        fillColor: thumbFill,
                        borderColor: thumbBorder,
                        isDark: palette.isDark,
                        isHighContrast: palette.isHighContrast,
                        reduceMotion: reduceMotion
                    )
                    .frame(maxHeight: .infinity, alignment: .center)
                    .transaction(value: thumbAnimKey) { tx in
                        if reduceMotion {
                            tx.animation = nil
                        } else {
                            tx.disablesAnimations = false
                            tx.animation = isScrubbing ? Self.scrubSpring : Self.liquidSpring
                        }
                    }
                }
            }
        }
        .background(
            Capsule(style: .continuous)
                .fill(trackFill)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                )
                .allowsHitTesting(false)
        )
        .frame(maxWidth: style == .fullWidth ? .infinity : nil, minHeight: EditorialMetrics.minTapTarget)
        .fixedSize(horizontal: style == .compact, vertical: false)
        .contentShape(Capsule(style: .continuous))
        .highPriorityGesture(liquidScrubGesture)
        .coordinateSpace(.named(trackSpaceId))
        .accessibilityElement(children: .contain)
        .modifier(OptionalAccessibilityLabelModifier(label: accessibilityTitle))
        .onAppear {
            if visualSelection != selection {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) {
                    visualSelection = selection
                }
            }
        }
        .onChange(of: selection) { _, newSelection in
            guard !isScrubbing, visualSelection != newSelection else { return }
            let fromRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
            let toRect = resolvedRect(for: newSelection, trackWidth: measuredTrackWidth)
            travelFromX = fromRect.midX
            travelToX = toRect.midX
            if reduceMotion {
                visualSelection = newSelection
            } else {
                withAnimation(Self.liquidSpring) {
                    visualSelection = newSelection
                }
            }
        }
        .onDisappear {
            isScrubbing = false
            scrubbingOption = nil
            pressedOption = nil
            dragStartLocation = nil
            dragCancelledByVerticalScroll = false
        }
    }

    private func segmentLabel(for option: Option) -> some View {
        let isHighlighted = highlightedOption == option
        let isPressed = !isScrubbing && pressedOption == option && !isHighlighted
        let labelText = titleProvider(option)
        let iconName = systemImageProvider?(option)
        let badgeText = badgeProvider?(option)
        let resolvedId = accessibilityIdProvider?(option)

        return HStack(spacing: 5) {
            if let iconName, !iconName.isEmpty {
                Image(systemName: iconName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isHighlighted ? palette.accent : palette.mutedInk)
                    .symbolEffect(.bounce.up.byLayer, value: isHighlighted)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)
            }

            ZStack {
                // Invisible semibold reference locks horizontal width so selection swaps cause 0.0pt jitter.
                Text(labelText)
                    .font(
                        EditorialFonts.scaled(
                            segmentFontBaseSize,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
                    .opacity(0)
                    .accessibilityHidden(true)

                Text(labelText)
                    .font(
                        EditorialFonts.scaled(
                            segmentFontBaseSize,
                            weight: EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: isHighlighted ? .semibold : .medium,
                                bold: .bold
                            ),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(isHighlighted ? palette.ink : palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
            }

            if let badgeText, !badgeText.isEmpty {
                Text(badgeText)
                    .font(EditorialFonts.monoBadge.monospacedDigit())
                    .foregroundStyle(isHighlighted ? palette.accent : palette.mutedInk)
                    .contentTransition(.numericText())
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                        value: badgeText
                    )
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHighlighted)
        .padding(.horizontal, segmentHorizontalPadding)
        .frame(
            maxWidth: style == .fullWidth ? .infinity : nil,
            minHeight: pillHeight
        )
        .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 0.97 : 1.0))
        .animation(
            EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
            value: isPressed
        )
        .onGeometryChange(for: StudioLiquidSegmentRectSnapshot.self) { proxy in
            let frame = proxy.frame(in: .named(trackSpaceId))
            return StudioLiquidSegmentRectSnapshot(minX: frame.minX, width: frame.width)
        } action: { snapshot in
            updateMeasuredRectIfNeeded(id: option.id, snapshot: snapshot)
        }
        .contentShape(Capsule(style: .continuous))
        .hoverEffect(.highlight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badgeText.map { "\(labelText)，\($0)" } ?? labelText)
        .modifier(OptionalAccessibilityIdentifierModifier(identifier: resolvedId))
        .accessibilityAddTraits(visualSelection == option ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction {
            commitSelection(option, fromScrub: false)
        }
    }

    // MARK: - Unified Tap + 1:1 Interactive Finger Drag-Scrub Gesture

    private var liquidScrubGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                guard !options.isEmpty else { return }
                let x = value.location.x
                let now = value.time.timeIntervalSinceReferenceDate

                if dragStartLocation == nil {
                    dragStartLocation = value.startLocation
                    dragCancelledByVerticalScroll = false
                    lastDragSampleX = x
                    lastDragSampleTime = now
                    pressedOption = option(atX: value.startLocation.x)
                }

                guard !dragCancelledByVerticalScroll else { return }

                let startLocation = dragStartLocation ?? value.startLocation
                let dx = abs(x - startLocation.x)
                let dy = abs(value.location.y - startLocation.y)

                if !isScrubbing && dy > 16.0 && dy > dx * 1.35 {
                    dragCancelledByVerticalScroll = true
                    pressedOption = nil
                    return
                }

                let startOption = option(atX: startLocation.x)
                let currentOption = option(atX: x)

                if !isScrubbing && (dx > 6.5 || currentOption != startOption) {
                    let initialRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
                    dragCenterX = initialRect.midX
                    dragWidth = initialRect.width
                    scrubbingOption = visualSelection
                    pressedOption = nil
                    isScrubbing = true
                }

                guard isScrubbing else { return }

                let dt = max(now - lastDragSampleTime, 1.0 / 240.0)
                let instantSpeed = abs(x - lastDragSampleX) / CGFloat(dt)
                lastDragSampleX = x
                lastDragSampleTime = now

                let clamped = clampedThumbPosition(forFingerX: x)
                let velocityStretch = min(instantSpeed / 780.0, 1.0)
                let edgeStretch = clamped.overshootRatio * 0.65
                let nextStretch = reduceMotion ? 0 : min(max(0.24, max(velocityStretch, edgeStretch)), 1.0)

                if currentOption != scrubbingOption {
                    scrubbingOption = currentOption
                    StudioHaptics.selection()
                }

                if reduceMotion {
                    dragCenterX = clamped.centerX
                    dragWidth = interpolatedWidth(atX: clamped.centerX)
                    dragStretch = 0
                } else {
                    withAnimation(Self.scrubSpring) {
                        dragCenterX = clamped.centerX
                        dragWidth = interpolatedWidth(atX: clamped.centerX)
                        dragStretch = nextStretch
                    }
                }
            }
            .onEnded { value in
                let wasScrubbing = isScrubbing
                let wasCancelled = dragCancelledByVerticalScroll
                let finalOption = wasScrubbing
                    ? (scrubbingOption ?? option(atX: value.location.x))
                    : option(atX: value.location.x)

                dragStartLocation = nil
                dragCancelledByVerticalScroll = false
                pressedOption = nil
                scrubbingOption = nil

                guard !wasCancelled, !options.isEmpty else { return }
                commitSelection(finalOption, fromScrub: wasScrubbing)
            }
    }

    private func commitSelection(_ targetOption: Option, fromScrub: Bool) {
        let targetRect = resolvedRect(for: targetOption, trackWidth: measuredTrackWidth)

        if fromScrub {
            travelFromX = dragCenterX
            travelToX = targetRect.midX

            if reduceMotion {
                isScrubbing = false
                dragStretch = 0
                visualSelection = targetOption
            } else {
                withAnimation(Self.liquidSpring) {
                    isScrubbing = false
                    dragStretch = 0
                    visualSelection = targetOption
                }
            }
            dispatchSelectIfNeeded(targetOption)
            return
        }

        if visualSelection != targetOption {
            StudioHaptics.selection()
            let fromRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
            travelFromX = fromRect.midX
            travelToX = targetRect.midX

            if reduceMotion {
                visualSelection = targetOption
            } else {
                withAnimation(Self.liquidSpring) {
                    visualSelection = targetOption
                }
            }
        }
        dispatchSelectIfNeeded(targetOption)
    }

    private func dispatchSelectIfNeeded(_ targetOption: Option) {
        guard selection != targetOption else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            onSelect(targetOption)
        }
    }

    // MARK: - Geometry & Rubber-Band Helpers

    private func fallbackRect(for option: Option, trackWidth: CGFloat) -> CGRect {
        let count = max(options.count, 1)
        let effectiveTrack = max(trackWidth, CGFloat(count) * 56.0)
        let usableWidth = max(
            effectiveTrack - Self.trackPadding * 2 - Self.segmentSpacing * CGFloat(count - 1),
            1
        )
        let segmentWidth = usableWidth / CGFloat(count)
        let idx = options.firstIndex(of: option) ?? 0
        let minX = Self.trackPadding + CGFloat(idx) * (segmentWidth + Self.segmentSpacing)
        return CGRect(x: minX, y: 0, width: segmentWidth, height: pillHeight)
    }

    private func resolvedRect(for option: Option, trackWidth: CGFloat) -> CGRect {
        if let measured = segmentRects[option.id], measured.width > 1 {
            return measured
        }
        return fallbackRect(for: option, trackWidth: trackWidth)
    }

    private func updateTrackWidthIfNeeded(_ width: CGFloat) {
        guard width >= 1, !isScrubbing else { return }
        guard abs(measuredTrackWidth - width) >= 0.5 else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            measuredTrackWidth = width
        }
    }

    private func updateMeasuredRectIfNeeded(id: Option.ID, snapshot: StudioLiquidSegmentRectSnapshot) {
        guard !isScrubbing, snapshot.width >= 1 else { return }
        guard snapshot.minX >= -2.0, snapshot.minX < 2000.0 else { return }
        if measuredTrackWidth > 1, snapshot.minX + snapshot.width > measuredTrackWidth + 6.0 {
            return
        }
        let measured = CGRect(x: snapshot.minX, y: 0, width: snapshot.width, height: pillHeight)
        if let existing = segmentRects[id],
           abs(existing.minX - measured.minX) < 0.5 && abs(existing.width - measured.width) < 0.5 {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            segmentRects[id] = measured
        }
    }

    private func option(atX x: CGFloat) -> Option {
        guard let first = options.first, let last = options.last else { return visualSelection }
        if x <= resolvedRect(for: first, trackWidth: measuredTrackWidth).maxX { return first }
        if x >= resolvedRect(for: last, trackWidth: measuredTrackWidth).minX { return last }

        var nearest = visualSelection
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for candidate in options {
            let rect = resolvedRect(for: candidate, trackWidth: measuredTrackWidth)
            if x >= rect.minX && x <= rect.maxX {
                return candidate
            }
            let distance = abs(x - rect.midX)
            if distance < bestDistance {
                bestDistance = distance
                nearest = candidate
            }
        }
        return nearest
    }

    private func clampedThumbPosition(forFingerX x: CGFloat) -> (centerX: CGFloat, overshootRatio: CGFloat) {
        guard let first = options.first, let last = options.last else {
            return (x, 0)
        }
        let minCenter = resolvedRect(for: first, trackWidth: measuredTrackWidth).midX
        let maxCenter = resolvedRect(for: last, trackWidth: measuredTrackWidth).midX
        let maxRubber: CGFloat = 8.0

        if x < minCenter {
            let excess = minCenter - x
            let damped = maxRubber * (1.0 - exp(-excess / 26.0))
            return (minCenter - damped, min(damped / maxRubber, 1.0))
        } else if x > maxCenter {
            let excess = x - maxCenter
            let damped = maxRubber * (1.0 - exp(-excess / 26.0))
            return (maxCenter + damped, min(damped / maxRubber, 1.0))
        }
        return (x, 0)
    }

    private func interpolatedWidth(atX x: CGFloat) -> CGFloat {
        guard let first = options.first else { return 64 }
        var prevRect = resolvedRect(for: first, trackWidth: measuredTrackWidth)
        if x <= prevRect.midX { return prevRect.width }

        for idx in 1..<options.count {
            let nextRect = resolvedRect(for: options[idx], trackWidth: measuredTrackWidth)
            if x <= nextRect.midX {
                let span = max(nextRect.midX - prevRect.midX, 1.0)
                let t = (x - prevRect.midX) / span
                return prevRect.width + (nextRect.width - prevRect.width) * t
            }
            prevRect = nextRect
        }
        return prevRect.width
    }
}

/// Pure-GPU `Animatable` sliding capsule pill behind horizontal filter chips (`AnimatablePair<CGFloat, CGFloat>`
/// for `minX` & `width`) with subtle organic velocity stretch along its spring glide arc.
private struct StudioLiquidChipThumb: View, Animatable {
    var minX: CGFloat
    var width: CGFloat

    let height: CGFloat
    let travelFromMinX: CGFloat
    let travelToMinX: CGFloat
    let accentColor: Color
    let isDark: Bool
    let reduceMotion: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(minX, width) }
        set {
            minX = newValue.first
            width = newValue.second
        }
    }

    private var effectiveStretch: CGFloat {
        guard !reduceMotion else { return 0 }
        let travelSpan = abs(travelToMinX - travelFromMinX)
        guard travelSpan > 2.0 else { return 0 }
        let rawProgress = (minX - travelFromMinX) / (travelToMinX - travelFromMinX)
        let clamped = min(max(rawProgress, 0.0), 1.0)
        let bell = CGFloat(sin(Double.pi * Double(clamped)))
        let distanceWeight = min(max(travelSpan / 130.0, 0.48), 1.0)
        return bell * distanceWeight
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.13 * stretch
        let scaleY = 1.0 - 0.06 * stretch
        let safeWidth = max(width, 24)

        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        accentColor.opacity(isDark ? 1.0 : 0.96),
                        accentColor
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.30 : 0.40),
                                Color.white.opacity(0.05),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.26 : 0.10),
                radius: 3.5,
                x: 0,
                y: 1.0
            )
            .frame(width: safeWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: minX)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 120fps pure-GPU liquid-glide horizontal filter chip bar (`0` `matchedGeometryEffect`, `0` `.numericText()` churn).
/// Features a 22pt trailing alpha fade mask, `28pt` compact editorial chips, optional icon & count badge,
/// lightweight `.onGeometryChange` frame tracking, `ScrollViewReader` active-chip centering, and decoupled
/// non-animated `onSelect` dispatch so filtering never stutters the gliding pill.
public struct StudioLiquidFilterChipBar<Item: Hashable & Identifiable>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let items: [Item]
    public let selection: Item.ID
    private let titleProvider: (Item) -> String
    private let badgeCountProvider: ((Item) -> Int?)?
    private let iconProvider: ((Item) -> String?)?
    private let accessibilityIdProvider: ((Item) -> String)?
    private let onSelect: (Item) -> Void

    private static var chipHeight: CGFloat { 28 }
    private static var chipSpacing: CGFloat { 6 }
    private static var chipSpring: Animation { .interactiveSpring(response: 0.28, dampingFraction: 0.82) }

    @State private var visualSelection: Item.ID
    @State private var chipSpaceId: String = "studioChipBar_\(UUID().uuidString)"
    @State private var chipFrames: [Item.ID: CGRect] = [:]
    @State private var travelFromMinX: CGFloat = 0
    @State private var travelToMinX: CGFloat = 0

    public init(
        items: [Item],
        selection: Item.ID,
        title: @escaping (Item) -> String,
        badgeCount: ((Item) -> Int?)? = nil,
        icon: ((Item) -> String?)? = nil,
        accessibilityId: ((Item) -> String)? = nil,
        onSelect: @escaping (Item) -> Void
    ) {
        self.items = items
        self.selection = selection
        self.titleProvider = title
        self.badgeCountProvider = badgeCount
        self.iconProvider = icon
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    private var itemIds: [Item.ID] {
        items.map(\.id)
    }

    public var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal) {
                ZStack(alignment: .leading) {
                    // Layer 1: Resting chip capsules behind the gliding liquid pill so the active pill
                    // always slides cleanly OVER inactive tracks and UNDER foreground labels.
                    ForEach(items) { item in
                        if let frame = chipFrames[item.id], frame.width > 1 {
                            Capsule(style: .continuous)
                                .fill(palette.linen)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                        )
                                )
                                .frame(width: frame.width, height: Self.chipHeight)
                                .offset(x: frame.minX)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }

                    // Layer 2: Single pure-GPU Animatable liquid-stretch sliding accent capsule.
                    if let activeFrame = chipFrames[visualSelection], activeFrame.width > 1 {
                        StudioLiquidChipThumb(
                            minX: activeFrame.minX,
                            width: activeFrame.width,
                            height: Self.chipHeight,
                            travelFromMinX: travelFromMinX,
                            travelToMinX: travelToMinX,
                            accentColor: palette.accent,
                            isDark: palette.isDark,
                            reduceMotion: reduceMotion
                        )
                        .transaction(value: visualSelection) { tx in
                            if reduceMotion {
                                tx.animation = nil
                            } else {
                                tx.disablesAnimations = false
                                tx.animation = Self.chipSpring
                            }
                        }
                    }

                    // Layer 3: Foreground interactive chips.
                    HStack(spacing: Self.chipSpacing) {
                        ForEach(items) { item in
                            chipButton(for: item, scrollProxy: scrollProxy)
                                .id(item.id)
                        }
                    }
                    .padding(.trailing, 20)
                }
                .padding(.vertical, 3)
                .coordinateSpace(.named(chipSpaceId))
            }
            .scrollIndicators(.hidden)
            .mask(
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 22)
                }
            )
            .onAppear {
                if visualSelection != selection {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        visualSelection = selection
                    }
                }
            }
            .onChange(of: selection) { _, newSelection in
                guard visualSelection != newSelection else { return }
                let fromX = chipFrames[visualSelection]?.minX ?? chipFrames[newSelection]?.minX ?? 0
                let toX = chipFrames[newSelection]?.minX ?? fromX
                travelFromMinX = fromX
                travelToMinX = toX
                if reduceMotion {
                    visualSelection = newSelection
                } else {
                    withAnimation(Self.chipSpring) {
                        visualSelection = newSelection
                    }
                }
                scrollToActiveChip(newSelection, proxy: scrollProxy)
            }
            .onChange(of: itemIds) { _, newIds in
                let valid = Set(newIds)
                let pruned = chipFrames.filter { valid.contains($0.key) }
                if pruned.count != chipFrames.count {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        chipFrames = pruned
                    }
                }
            }
        }
    }

    private func chipButton(for item: Item, scrollProxy: ScrollViewProxy) -> some View {
        let isSelected = visualSelection == item.id
        let labelText = titleProvider(item)
        let iconName = iconProvider?(item)
        let count = badgeCountProvider?(item)
        let resolvedId = accessibilityIdProvider?(item)
        let hasMeasuredFrame = (chipFrames[item.id]?.width ?? 0) > 1

        return Button {
            selectChip(item, scrollProxy: scrollProxy)
        } label: {
            HStack(spacing: 4) {
                if let iconName, !iconName.isEmpty {
                    Image(systemName: iconName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .accessibilityHidden(true)
                }

                ZStack {
                    // Invisible semibold reference prevents horizontal width jitter when toggled.
                    Text(labelText)
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                        .opacity(0)
                        .accessibilityHidden(true)

                    Text(labelText)
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                }

                if let count {
                    Text("\(count)")
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                        .opacity(isSelected ? 0.90 : 0.72)
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isSelected)
            .padding(.horizontal, 10.5)
            .frame(height: Self.chipHeight)
            .background {
                // Frame-0 fallback strictly before initial `.onGeometryChange` resolves.
                if !hasMeasuredFrame {
                    Capsule(style: .continuous)
                        .fill(isSelected ? palette.accent : palette.linen)
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected
                                        ? Color.clear
                                        : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                )
                        )
                }
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(chipSpaceId))
            } action: { newFrame in
                updateChipFrameIfNeeded(id: item.id, newFrame: newFrame)
            }
            .frame(minHeight: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.92))
        .hoverEffect(.highlight)
        .accessibilityLabel(count.map { "\(labelText)，\($0) 项" } ?? labelText)
        .modifier(OptionalAccessibilityIdentifierModifier(identifier: resolvedId))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectChip(_ item: Item, scrollProxy: ScrollViewProxy) {
        if visualSelection != item.id {
            StudioHaptics.selection()
            let fromX = chipFrames[visualSelection]?.minX ?? chipFrames[item.id]?.minX ?? 0
            let toX = chipFrames[item.id]?.minX ?? fromX
            travelFromMinX = fromX
            travelToMinX = toX

            if reduceMotion {
                visualSelection = item.id
            } else {
                withAnimation(Self.chipSpring) {
                    visualSelection = item.id
                }
            }
            scrollToActiveChip(item.id, proxy: scrollProxy)
        }

        guard selection != item.id else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            onSelect(item)
        }
    }

    private func scrollToActiveChip(_ id: Item.ID, proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(id, anchor: .center)
        } else {
            withAnimation(.easeOut(duration: 0.22)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }

    private func updateChipFrameIfNeeded(id: Item.ID, newFrame: CGRect) {
        guard newFrame.width > 1, newFrame.minX >= -4.0, newFrame.minX < 8000.0 else { return }
        if let existing = chipFrames[id],
           abs(existing.minX - newFrame.minX) < 0.5 && abs(existing.width - newFrame.width) < 0.5 {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            chipFrames[id] = newFrame
            if id == visualSelection && abs(travelToMinX - travelFromMinX) < 0.5 {
                travelFromMinX = newFrame.minX
                travelToMinX = newFrame.minX
            }
        }
    }
}
