import SwiftUI

// MARK: - Tier 1.5: Brilliant.org Active Prediction Deck ("Play First, Predict, Then Explain")

internal struct ReductionPredictionDeck: View, Equatable {
    let variantId: String
    let step: PreparedReductionStep
    let totalPredictableSteps: Int
    let wrongOptionIds: Set<String>
    let shakeTriggerByOptionId: [String: Int]
    let activeMisconceptionHint: String?
    let isSolved: Bool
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
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            deckHeader

            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(step.predictionOptions.enumerated()), id: \.element.id) { idx, option in
                    candidateOptionCard(index: idx, option: option)
                }
            }
            .studioArchitecturalSettle("\(variantId)-predict-\(step.index)", offsetY: 6, animation: EditorialMotion.heroMorph)

            socraticHintBanner
            solvedCelebrationBanner
        }
        .padding(.top, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var deckHeader: some View {
        HStack(alignment: .center, spacing: 8) {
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

            Spacer(minLength: 0)
        }
    }

    private func candidateOptionCard(index idx: Int, option: PreparedPredictionOption) -> some View {
        let isWrong = wrongOptionIds.contains(option.id)
        let isCorrectRevealed = isSolved && option.isCorrect
        let shakeTrigger = shakeTriggerByOptionId[option.id] ?? 0
        let badgeText = Self.optionLabels[safe: idx] ?? "\(idx + 1)"

        let fillSurface: Color = isCorrectRevealed ? palette.jadeTint : (isWrong ? palette.vermilionTint : palette.folio)
        let borderColor: Color = isCorrectRevealed
            ? palette.jade.opacity(0.70)
            : (isWrong ? palette.vermilion.opacity(0.60) : (palette.isHighContrast ? palette.structuralRule : palette.hairline))
        let badgeBg: Color = isCorrectRevealed ? palette.jade : (isWrong ? palette.vermilion : palette.linen)
        let badgeFg: Color = (isCorrectRevealed || isWrong) ? palette.accentForeground : palette.secondaryInk

        return Button {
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
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(badgeBg)
                )
                .accessibilityHidden(true)

                Text(option.attributed())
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
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(fillSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        borderColor,
                        lineWidth: (isCorrectRevealed || isWrong || palette.isHighContrast) ? 1.25 : 0.6
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .animation(
                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                value: isCorrectRevealed
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                value: isWrong
            )
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.978, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .disabled(isSolved)
        .opacity(isSolved && !isCorrectRevealed ? 0.52 : 1.0)
        .editorialShake(trigger: shakeTrigger, amplitude: 7)
        .accessibilityLabel("候选项 \(badgeText)：\(option.expression)")
        .accessibilityValue(isCorrectRevealed ? "预测正确" : (isWrong ? "暂不匹配，可重新选择" : "轻点预测"))
    }

    private var socraticHintBanner: some View {
        EditorialFluidReveal(isExpanded: !wrongOptionIds.isEmpty && !isSolved) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: "lightbulb.max.fill")
                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                    Text(step.rule)
                        .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                }

                if let cue = activeMisconceptionHint, !cue.isEmpty {
                    Text(cue)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(4 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.leading, 17)
            .padding(.trailing, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(palette.accent)
                    .frame(width: 3)
                    .accessibilityHidden(true)
            }
            .background(palette.accentTint)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        }
    }

    private var solvedCelebrationBanner: some View {
        EditorialFluidReveal(isExpanded: isSolved) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(EditorialFonts.scaled(18, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)

                Text("预测准确 · \(step.rule)")
                    .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.jade)
                    .lineLimit(2)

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
            .padding(.leading, 17)
            .padding(.trailing, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(palette.jade)
                    .frame(width: 3)
                    .accessibilityHidden(true)
            }
            .background(palette.jadeTint.opacity(0.75))
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
    }
}

internal struct ReductionPredictCompletionBanner: View {
    let variant: PreparedReductionVariant
    let totalVariants: Int
    let currentVariantIndex: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onReplay: () -> Void
    let onNextVariant: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(EditorialFonts.scaled(20, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)

                Text("已推演至最终范式")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)
            }

            HStack(spacing: 10) {
                Button {
                    onReplay()
                } label: {
                    Label("重新推演", systemImage: "arrow.counterclockwise")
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
        .padding(.leading, 19)
        .padding(.trailing, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.jade)
                .frame(width: 3)
                .accessibilityHidden(true)
        }
        .background(palette.jadeTint.opacity(0.65), in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
    }
}

// MARK: - Tier 2A: GPU-Scaled Progress Scrubber (Zero GeometryReader)

internal struct ReductionProgressScrubber: View, Equatable {
    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let hideRuleSpoiler: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onJump: (Int) -> Void
    let onScrub: (Int) -> Void

    @State private var trackWidth: CGFloat = 1
    @State private var lastScrubbedIndex: Int = -1

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.currentIndex == rhs.currentIndex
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
                    let barColor: Color = {
                        if isCurrent {
                            return step.isFinalStep ? palette.jade : palette.accent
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

                        Capsule()
                            .strokeBorder(barColor.opacity(0.35), lineWidth: 1.5)
                            .frame(maxWidth: .infinity)
                            .frame(height: 11)
                            .scaleEffect(
                                x: (reduceMotion || isCurrent) ? 1.0 : 0.94,
                                y: (reduceMotion || isCurrent) ? 1.0 : 0.72,
                                anchor: .center
                            )
                            .opacity(isCurrent ? 1.0 : 0.0)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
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
            .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: currentIndex)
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
                Text("\(currentIndex + 1) / \(count)")
                    .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isAtLastStep ? palette.verified : palette.mutedInk)
                    .contentTransition(.numericText())
                    .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: currentIndex)
                    .accessibilityLabel("当前第 \(currentIndex + 1) 步，共 \(count) 步")

                Spacer(minLength: 8)
            }
        }
    }
}

// MARK: - Tier 2B: Single-Row Native Transport Bar (NEVER Wraps Text!)

internal struct ReductionTransportBar: View, Equatable {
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
            StudioResetButton(
                isDisabled: isAtFirstStep && !isAutoPlaying,
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置到第 1 步",
                action: onReset
            )
            .fixedSize()

            previousStepButton

            if !isPredictMode {
                autoPlayToggleButton
            }

            nextStepButton

            Spacer(minLength: 8)

            if !isPredictMode {
                playbackSpeedMenu
            }
        }
    }

    private var previousStepButton: some View {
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
    }

    private var autoPlayToggleButton: some View {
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

    private var nextStepButton: some View {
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
    }

    private var playbackSpeedMenu: some View {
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

// MARK: - Tier 3A: Open Hairline-Ruled Step Insight Section (Zero Boxed Carditis)

internal struct ReductionStepInsightPanel: View, Equatable {
    let step: PreparedReductionStep
    let variantSummary: String
    let compact: Bool
    let hideSpoiler: Bool
    let showTopDivider: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.variantSummary == rhs.variantSummary
            && lhs.compact == rhs.compact
            && lhs.hideSpoiler == rhs.hideSpoiler
            && lhs.showTopDivider == rhs.showTopDivider
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        let style = step.presentation

        VStack(alignment: .leading, spacing: 14) {
            if showTopDivider {
                HairlineDivider()
            }

            if hideSpoiler {
                spoilerFreePlaceholder
            } else {
                activeStepInsightContent(style: style)
            }

            if !compact && !variantSummary.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HairlineDivider()

                    EditorialInlineText(
                        variantSummary,
                        font: EditorialFonts.captionProse,
                        color: palette.secondaryInk,
                        codePointSize: 13.5,
                        lineSpacing: 5
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var spoilerFreePlaceholder: some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.slash")
                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
            Text("预测后揭晓解析")
                .font(EditorialFonts.scaled(
                    15,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func activeStepInsightContent(style: RuleKindPresentation) -> some View {
        VStack(alignment: .leading, spacing: 12) {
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

                Spacer(minLength: 0)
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
                heapNoteCallout(heapNote, style: style)
            }
        }
        .studioArchitecturalSettle("\(step.index)-\(hideSpoiler)", offsetY: 5, animation: ReductionChoreography.stepMorph)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heapNoteCallout(_ heapNote: String, style: RuleKindPresentation) -> some View {
        let accent = style.accentColor(in: palette)
        let tint = style.tintColor(in: palette)

        return HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "memorychip")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(accent)
                .accessibilityHidden(true)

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
        .padding(.leading, 14.5)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(accent)
                .frame(width: 2.5)
                .padding(.vertical, 2)
                .accessibilityHidden(true)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                .fill(tint.opacity(palette.isDark ? 0.36 : 0.45))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("堆与求值状态：\(heapNote)")
    }
}

// MARK: - Tier 3B: Open Hairline-Ruled Interactive Equational Proof Ledger (Zero Boxed Carditis)

internal struct ReductionProofLedger: View, Equatable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let isPredictMode: Bool
    let revealedMaxIndex: Int
    let showTopDivider: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelectStep: (Int) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.steps.count == rhs.steps.count
            && lhs.currentIndex == rhs.currentIndex
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.revealedMaxIndex == rhs.revealedMaxIndex
            && lhs.showTopDivider == rhs.showTopDivider
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showTopDivider {
                HairlineDivider()
            }

            Text("等式推导记录")
                .font(EditorialFonts.scaled(
                    15.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ))
                .foregroundStyle(palette.ink)

            // Small deterministic step list (5–15 rows): plain `VStack` + `.fixedSize(horizontal: false, vertical: true)`
            // avoids iPadOS 17 `LazyVStack`-inside-`HStack`-inside-`ScrollView` repeated size re-probing.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                    let isMasked = isPredictMode && step.index > revealedMaxIndex

                    ReductionLedgerRow(
                        step: step,
                        isCurrent: step.index == currentIndex,
                        isVisited: step.index < currentIndex,
                        isMasked: isMasked,
                        palette: palette,
                        fontScale: fontScale,
                        reduceMotion: reduceMotion,
                        onSelect: { onSelectStep(step.index) }
                    )
                    .equatable()

                    if idx < steps.count - 1 {
                        HairlineDivider()
                            .opacity(0.45)
                    }
                }
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.1 : 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

internal struct ReductionLedgerRow: View, Equatable {
    let step: PreparedReductionStep
    let isCurrent: Bool
    let isVisited: Bool
    let isMasked: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onSelect: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.isCurrent == rhs.isCurrent
            && lhs.isVisited == rhs.isVisited
            && lhs.isMasked == rhs.isMasked
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        let indicatorColor = step.isFinalStep ? palette.verified : palette.accent

        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                // Crisp 3pt pure-GPU active indicator rail synced with step metamorphosis spring
                Capsule()
                    .fill(indicatorColor)
                    .scaleEffect(y: (!reduceMotion && !isCurrent) ? 0.26 : 1.0, anchor: .center)
                    .opacity(isCurrent ? 1.0 : 0.0)
                    .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: isCurrent)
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
                        Text("待预测")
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

                        Text(step.rule)
                            .font(EditorialFonts.scaled(11.5, scale: fontScale))
                            .foregroundStyle(isCurrent ? palette.secondaryInk : palette.mutedInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 4)))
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
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.tintedSelectionFill)
                    .scaleEffect(x: (!reduceMotion && !isCurrent) ? 0.985 : 1.0, y: 1.0, anchor: .leading)
                    .opacity(isCurrent ? 1.0 : 0.0)
                    .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: isCurrent)
            }
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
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

internal struct RuleKindPresentation: Equatable, Sendable {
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

