import SwiftUI

// MARK: - Calibrated Reduction Tactile Choreography Constants (120fps Pure-GPU)

internal enum ReductionChoreography {
    /// Beat 1: Immediate tactile press-down compression & luminous accent ring pulse.
    static let redexPress: Animation = .spring(response: 0.16, dampingFraction: 0.78)
    /// Beat 3: Fluid expression metamorphosis & synchronized scrubber/rail/ledger glide.
    static let stepMorph: Animation = .spring(response: 0.30, dampingFraction: 0.82)
    /// Soft luminous settle wash dissolve after a newly reduced expression lands.
    static let settleGlowFade: Animation = .easeOut(duration: 0.34)
    /// Coordinate space anchoring the one-shot Lottie β-reduction spark directly over the tapped redex.
    static let stageCoordinateSpace = "reductionHeroStageArea"
}

// MARK: - Tier 1: Hero Equational Stage (Clean Architectural Recessed Tonal Plate + Reduct Fading)

internal struct ReductionHeroStage: View, Equatable {
    let variantId: String
    let step: PreparedReductionStep
    let previousStep: PreparedReductionStep?
    let stepDirection: Int
    let redexTapSparkNonce: Int
    let compact: Bool
    let hideContractumSpoiler: Bool
    let isPredictMode: Bool
    let fadingLevel: ReductFadingLevel
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onSelectFadingLevel: ((ReductFadingLevel) -> Void)?
    let onTapRedex: (() -> Void)?

    // Beat 2 (Lottie β-reduction spark) & Beat 3 (pure-GPU expression settle) local compositor state
    @State private var redexAnchorCenter: CGPoint? = nil
    @State private var stageBoundsSize: CGSize = CGSize(width: 320, height: 120)
    @State private var sparkOrigin: CGPoint = CGPoint(x: 128, y: 64)
    @State private var activeSparkId: Int = 0
    @State private var showSparkOverlay: Bool = false
    @State private var sparkDismissTask: Task<Void, Never>? = nil
    @State private var visualSettleScale: CGFloat = 1.0
    @State private var visualSettleOffsetY: CGFloat = 0.0
    @State private var stageSettleGlow: Double = 0.0

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.step == rhs.step
            && lhs.previousStep?.index == rhs.previousStep?.index
            && lhs.stepDirection == rhs.stepDirection
            && lhs.redexTapSparkNonce == rhs.redexTapSparkNonce
            && lhs.compact == rhs.compact
            && lhs.hideContractumSpoiler == rhs.hideContractumSpoiler
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.fadingLevel == rhs.fadingLevel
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

    private var showTopBar: Bool {
        previousStep != nil || (!compact && onSelectFadingLevel != nil)
    }

    var body: some View {
        let style = step.presentation
        let redexAccent = style.redexColor(in: palette)
        let ruleAccent = style.accentColor(in: palette)
        let stageRailColor = resolvedStageRailColor(style: style)
        let cornerRadius = StudioRadius.lg
        let canTapRedex = onTapRedex != nil && !isPredictMode && !step.isFinalStep && !step.redex.isEmpty

        VStack(alignment: .leading, spacing: 0) {
            if showTopBar {
                stageTopBar(redexAccent: redexAccent, canTapRedex: canTapRedex)
            }

            heroExpressionCanvas(redexAccent: redexAccent, canTapRedex: canTapRedex)

            HairlineDivider()

            transformationFooterBar(
                style: style,
                redexAccent: redexAccent,
                ruleAccent: ruleAccent
            )
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            stageLeftRailOverlay(stageRailColor: stageRailColor)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    stageRailColor.opacity(stageSettleGlow * (palette.isDark ? 0.52 : 0.36)),
                    lineWidth: 1.25
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        )
        .studioTopHighlight(cornerRadius: cornerRadius, palette: palette)
        .draggable(step.fullExpression)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }

    private func resolvedStageRailColor(style: RuleKindPresentation) -> Color {
        if step.isFinalStep { return palette.jade }
        if style.badgeTone == .warn { return palette.vermilion }
        return palette.accent.opacity(palette.isDark ? 0.68 : 0.56)
    }

    private func stageTopBar(redexAccent: Color, canTapRedex: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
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
                }
                .accessibilityLabel("上一步表达式：\(prev.fullExpression)")
            } else if !compact && canTapRedex && fadingLevel == .code {
                HStack(spacing: 3.5) {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 9.5, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("轻点归约")
                        .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(redexAccent)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(redexAccent.opacity(palette.isDark ? 0.16 : 0.09)))
                .fixedSize()
            }

            Spacer(minLength: 8)

            if !compact, let onSelectFadingLevel {
                ReductFadingMicroPill(
                    selection: fadingLevel,
                    fontScale: fontScale,
                    onSelect: onSelectFadingLevel
                )
                .equatable()
            }
        }
        .padding(.horizontal, compact ? 16 : 22)
        .padding(.top, compact ? 12 : 14)
        .padding(.bottom, previousStep == nil && fadingLevel != .code ? 4 : 2)
    }

    private func heroExpressionCanvas(redexAccent: Color, canTapRedex: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                Group {
                    if !compact && fadingLevel != .code {
                        ReductVisualExpressionView(
                            rootNode: step.reductTree,
                            fadingLevel: fadingLevel,
                            isFinalStep: step.isFinalStep,
                            canTapRedex: canTapRedex,
                            redexText: step.redex,
                            palette: palette,
                            fontScale: fontScale,
                            reduceMotion: reduceMotion,
                            onTapRedex: onTapRedex,
                            onReportRedexCenter: { pt in
                                updateRedexAnchorCenter(pt)
                            }
                        )
                        .equatable()
                        .transaction { $0.animation = nil }
                        .scaleEffect(reduceMotion ? 1.0 : visualSettleScale, anchor: .leading)
                        .offset(y: reduceMotion ? 0 : visualSettleOffsetY)
                    } else {
                        pureCodeExpressionRow(
                            redexAccent: redexAccent,
                            canTapRedex: canTapRedex
                        )
                        .modifier(
                            RedexMetamorphosisModifier(
                                key: "\(variantId)-step-\(step.index)",
                                direction: stepDirection,
                                reduceMotion: reduceMotion
                            )
                        )
                    }
                }
                .padding(.horizontal, compact ? 16 : 24)
                .padding(.top, showTopBar ? (compact ? 14 : 20) : (compact ? 24 : 32))
                .padding(.bottom, compact ? 24 : 28)
            }
            .coordinateSpace(name: ReductionChoreography.stageCoordinateSpace)
            .frame(maxWidth: .infinity, minHeight: compact ? 76 : 120, alignment: .leading)
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                guard newSize.width > 0, newSize.height > 0 else { return }
                stageBoundsSize = newSize
            }
            .overlay {
                if showSparkOverlay && !reduceMotion {
                    LottieAnimationView(
                        name: "redex_tap_spark",
                        loopMode: .playOnce,
                        speed: 1.0,
                        isPlaying: true,
                        isDarkTheme: palette.isDark,
                        targetFPS: 60.0
                    )
                    .id(activeSparkId)
                    .frame(width: compact ? 74 : 96, height: compact ? 74 : 96)
                    .position(sparkOrigin)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onChange(of: step.index) { _, _ in
                triggerExpressionMetamorphosisSettle()
                guard !step.redex.isEmpty else { return }
                if reduceMotion {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        proxy.scrollTo("activeRedexAnchor", anchor: .center)
                    }
                } else {
                    withAnimation(ReductionChoreography.stepMorph) {
                        proxy.scrollTo("activeRedexAnchor", anchor: .center)
                    }
                }
            }
            .onChange(of: redexTapSparkNonce) { _, newNonce in
                guard newNonce > 0 else { return }
                triggerRedexTapSpark()
            }
            .onChange(of: variantId) { _, _ in
                sparkDismissTask?.cancel()
                sparkDismissTask = nil
                showSparkOverlay = false
                redexAnchorCenter = nil
            }
            .onDisappear {
                sparkDismissTask?.cancel()
                sparkDismissTask = nil
                showSparkOverlay = false
            }
        }
    }

    private func transformationFooterBar(
        style: RuleKindPresentation,
        redexAccent: Color,
        ruleAccent: Color
    ) -> some View {
        HStack(alignment: .center, spacing: 14) {
            transformationDiffContent(redexAccent: redexAccent)
                .studioArchitecturalSettle(
                    "\(variantId)-diff-\(step.index)-\(hideContractumSpoiler)",
                    offsetY: 3.5,
                    animation: ReductionChoreography.stepMorph
                )

            if !hideContractumSpoiler && !step.isFinalStep {
                HStack(spacing: 5) {
                    Circle()
                        .fill(ruleAccent)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                    Text(style.semanticBadgeTitle)
                        .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(ruleAccent)
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(style.tintColor(in: palette))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
                .animation(
                    EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
                    value: step.index
                )
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, compact ? 16 : 22)
        .padding(.vertical, compact ? 11 : 13)
        .background(palette.codeHeader.opacity(palette.isDark ? 0.34 : 0.42))
    }

    @ViewBuilder
    private func transformationDiffContent(redexAccent: Color) -> some View {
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
                Text("已达范式")
                    .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.jade)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func stageLeftRailOverlay(stageRailColor: Color) -> some View {
        ZStack(alignment: .leading) {
            LinearGradient(
                colors: [
                    stageRailColor.opacity(stageSettleGlow * (palette.isDark ? 0.14 : 0.09)),
                    Color.clear
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 110)
            .allowsHitTesting(false)

            Rectangle()
                .fill(stageRailColor)
                .frame(width: 2.5)
                .animation(
                    EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
                    value: step.index
                )
        }
        .accessibilityHidden(true)
    }

    private func updateRedexAnchorCenter(_ point: CGPoint) {
        guard point.x.isFinite, point.y.isFinite, point.x > 0, point.y > 0 else { return }
        let rounded = CGPoint(x: point.x.rounded(), y: point.y.rounded())
        if let prev = redexAnchorCenter, abs(prev.x - rounded.x) < 1.5, abs(prev.y - rounded.y) < 1.5 {
            return
        }
        redexAnchorCenter = rounded
    }

    private func triggerRedexTapSpark() {
        guard !reduceMotion else { return }
        let safeW = max(stageBoundsSize.width, 120)
        let safeH = max(stageBoundsSize.height, 76)
        let rawOrigin = redexAnchorCenter ?? CGPoint(x: min(safeW * 0.36, 150), y: safeH * 0.5)
        let clampedX = min(max(rawOrigin.x, 42), max(safeW - 42, 42))
        let clampedY = min(max(rawOrigin.y, 34), max(safeH - 34, 34))

        sparkOrigin = CGPoint(x: clampedX, y: clampedY)
        activeSparkId &+= 1
        showSparkOverlay = true

        sparkDismissTask?.cancel()
        sparkDismissTask = Task { @MainActor in
            // Slightly past the 22-frame (367ms) one-shot animation so final transparent frame settles cleanly
            try? await Task.sleep(nanoseconds: 390_000_000)
            guard !Task.isCancelled else { return }
            showSparkOverlay = false
            sparkDismissTask = nil
        }
    }

    private func triggerExpressionMetamorphosisSettle() {
        guard !reduceMotion else {
            visualSettleScale = 1.0
            visualSettleOffsetY = 0.0
            stageSettleGlow = 0.0
            return
        }
        var snapTx = Transaction()
        snapTx.disablesAnimations = true
        withTransaction(snapTx) {
            if !compact && fadingLevel != .code {
                visualSettleScale = 0.97
                visualSettleOffsetY = stepDirection >= 0 ? 5.0 : -5.0
            }
            stageSettleGlow = 1.0
        }
        if !compact && fadingLevel != .code {
            withAnimation(ReductionChoreography.stepMorph) {
                visualSettleScale = 1.0
                visualSettleOffsetY = 0.0
            }
        }
        withAnimation(ReductionChoreography.settleGlowFade) {
            stageSettleGlow = 0.0
        }
    }

    @ViewBuilder
    private func pureCodeExpressionRow(redexAccent: Color, canTapRedex: Bool) -> some View {
        HStack(alignment: .center, spacing: 0) {
            if !step.before.isEmpty {
                Text(step.beforeAttributed())
                    .font(expressionFont)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if !step.redex.isEmpty {
                let redexPill = Text(step.redex)
                    .font(redexFont)
                    .foregroundStyle(palette.isDark ? Color.white : palette.ink)
                    .padding(.horizontal, compact ? 7 : 9)
                    .padding(.vertical, compact ? 3.5 : 5)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(redexAccent.opacity(palette.isDark ? 0.19 : 0.11))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(
                                redexAccent.opacity(canTapRedex ? (palette.isDark ? 0.38 : 0.26) : 0.0),
                                lineWidth: 0.75
                            )
                    )
                    .overlay(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(redexAccent)
                            .frame(height: 2.25)
                            .padding(.horizontal, 4)
                    }
                    .fixedSize(horizontal: true, vertical: false)

                if canTapRedex, let onTapRedex {
                    Button(action: onTapRedex) {
                        redexPill
                    }
                    .buttonStyle(
                        RedexTactileButtonStyle(
                            accentColor: redexAccent,
                            cornerRadius: StudioRadius.xs,
                            pressedScale: 0.96
                        )
                    )
                    .hoverEffect(.highlight)
                    .onGeometryChange(for: CGPoint.self) { proxy in
                        let frame = proxy.frame(in: .named(ReductionChoreography.stageCoordinateSpace))
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { center in
                        updateRedexAnchorCenter(center)
                    }
                    .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 2)
                    .id("activeRedexAnchor")
                    .accessibilityLabel("轻点直接归约：\(step.redex)")
                } else {
                    redexPill
                        .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 2)
                        .id("activeRedexAnchor")
                }
            }

            if !step.after.isEmpty {
                Text(step.afterAttributed())
                    .font(expressionFont)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .textSelection(.enabled)
        .fixedSize()
    }
}

/// Beat 3 pure-GPU expression metamorphosis transition for `纯代码` mode:
/// Gentle outgoing micro-lift/dissolve paired with a crisp spring-in (`scale 0.97 -> 1.0`, `opacity`, subtle vertical glide).
private struct RedexMetamorphosisTransition: Transition {
    let direction: Int
    let reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        let yOffset: CGFloat = {
            guard !reduceMotion else { return 0 }
            switch phase {
            case .willAppear:
                return sign * 5.5
            case .identity:
                return 0
            case .didDisappear:
                return -sign * 4.0
            }
        }()
        let scale: CGFloat = {
            guard !reduceMotion else { return 1.0 }
            switch phase {
            case .willAppear:
                return 0.97
            case .identity:
                return 1.0
            case .didDisappear:
                return 0.985
            }
        }()

        content
            .scaleEffect(scale, anchor: .leading)
            .offset(y: yOffset)
            .opacity(phase.isIdentity ? 1.0 : 0.0)
    }
}

private struct RedexMetamorphosisModifier<Key: Hashable>: ViewModifier {
    let key: Key
    let direction: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    RedexMetamorphosisTransition(
                        direction: direction,
                        reduceMotion: reduceMotion
                    )
                )
        }
        .animation(
            EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
            value: key
        )
    }
}

/// Beat 1 tactile button style for tappable redex pills & capsules (`纯代码` / `图形块` / `混合`):
/// Immediate `0.96` spring press compression + expanding soft luminous accent ring pulse (0% idle CPU, zero layout shift).
internal struct RedexTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accentColor: Color
    let cornerRadius: CGFloat
    var pressedScale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(accentColor.opacity(isPressed ? 0.12 : 0.0))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius + 2.5, style: .continuous)
                    .strokeBorder(
                        accentColor.opacity(isPressed ? 0.68 : 0.0),
                        lineWidth: isPressed ? 2.0 : 0.75
                    )
                    .padding(-3.5)
                    .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 1.045 : 0.96))
                    .opacity(isPressed ? 1.0 : 0.0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .scaleEffect(reduceMotion ? 1.0 : (isPressed ? pressedScale : 1.0))
            .opacity(isPressed ? 0.94 : 1.0)
            .animation(
                EditorialMotion.resolve(ReductionChoreography.redexPress, reduceMotion: reduceMotion),
                value: isPressed
            )
    }
}

/// Pure-GPU 120fps liquid Reduct fading selector (`图形块 | 混合 | 纯代码`)
/// tucked cleanly into the top-trailing corner of the Hero Stage, sharing the exact same
/// rubber-band liquid pill physics as every sub-tab across the Reduction workspace.
internal struct ReductFadingMicroPill: View, Equatable {
    let selection: ReductFadingLevel
    let fontScale: ReaderFontScale
    let onSelect: (ReductFadingLevel) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selection == rhs.selection
            && lhs.fontScale == rhs.fontScale
    }

    private var controlWidth: CGFloat {
        switch fontScale {
        case .compact: return 194
        case .standard: return 208
        case .large: return 228
        }
    }

    var body: some View {
        StudioLiquidSegmentedControl(
            options: ReductFadingLevel.allCases,
            selection: selection,
            title: \.title,
            accessibilityId: { level in
                switch level {
                case .visual: return "reduction_fading_visual"
                case .hybrid: return "reduction_fading_hybrid"
                case .code: return "reduction_fading_code"
                }
            },
            onSelect: onSelect
        )
        .frame(width: controlWidth)
        .accessibilityLabel("切换表达式视图")
    }
}

