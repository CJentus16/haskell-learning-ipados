import SwiftUI
import UIKit

// MARK: - Equational Reduction Stepper View

/// Interactive step-by-step equational reduction player for Haskell Call-by-Need,
/// fold comparison, Monad desugaring, and lazy stream evaluation.
///
/// Supports variant switching, `matchedGeometryEffect` active-redex transitions,
/// rule kind semantic badges, heap/thunk annotations, auto-play timer respecting
/// `accessibilityReduceMotion`, drag-and-drop expression export, and direct GHCi verification.
public struct ReductionStepperView: View {
    public let scenario: ReductionScenario
    public var compact: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @Namespace private var redexNamespace
    @Namespace private var variantNamespace

    @State private var selectedVariantIndex: Int = 0
    @State private var currentStepIndex: Int = 0
    @State private var isAutoPlaying: Bool = false
    @State private var showAllSteps: Bool = false
    @State private var didCopyExpression: Bool = false
    @State private var autoPlayTask: Task<Void, Never>? = nil

    public init(scenario: ReductionScenario, compact: Bool = false) {
        self.scenario = scenario
        self.compact = compact
    }

    // MARK: - Derived Safe State

    private var activeVariant: ReductionVariant? {
        guard !scenario.variants.isEmpty else { return nil }
        let safeIndex = min(max(selectedVariantIndex, 0), scenario.variants.count - 1)
        return scenario.variants[safeIndex]
    }

    private var steps: [ReductionStep] {
        activeVariant?.steps ?? []
    }

    private var safeStepIndex: Int {
        guard !steps.isEmpty else { return 0 }
        return min(max(currentStepIndex, 0), steps.count - 1)
    }

    private var activeStep: ReductionStep? {
        guard !steps.isEmpty else { return nil }
        return steps[safeStepIndex]
    }

    private var previousStep: ReductionStep? {
        guard safeStepIndex > 0, safeStepIndex - 1 < steps.count else { return nil }
        return steps[safeStepIndex - 1]
    }

    private var isAtFirstStep: Bool {
        safeStepIndex == 0
    }

    private var isAtLastStep: Bool {
        steps.isEmpty || safeStepIndex >= steps.count - 1
    }

    private var springAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.84)
    }

    // MARK: - Body

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 12 : 16) {
            if let variant = activeVariant, let step = activeStep {
                headerAndVariantStrip(variant: variant)
                progressSection
                expressionWell(step: step, variant: variant)
                ruleDetailCard(step: step)
                controlsBar(variant: variant)

                if !compact {
                    allStepsDisclosure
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
        .onChange(of: scenario.id) { _, _ in
            stopAutoPlay()
            selectedVariantIndex = 0
            currentStepIndex = 0
            showAllSteps = false
        }
        .onDisappear {
            stopAutoPlay()
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Header & Variant Selector

    private func headerAndVariantStrip(variant: ReductionVariant) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                HStack(spacing: 8) {
                    Text(scenario.num)
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(palette.accentTint)
                        )

                    Text(compact ? scenario.shortTitle : scenario.title)
                        .font(compact ? EditorialFonts.cardTitle : EditorialFonts.subheading)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                        .foregroundStyle(palette.ink)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                Text("Step \(safeStepIndex + 1) / \(max(steps.count, 1))")
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(palette.accentTint, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.accent.opacity(palette.isHighContrast ? 0.65 : 0.30), lineWidth: 1)
                    )
                    .accessibilityLabel("当前第 \(safeStepIndex + 1) 步，共 \(steps.count) 步")
            }

            if scenario.variants.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(scenario.variants.enumerated()), id: \.element.id) { idx, item in
                            let isSelected = idx == min(max(selectedVariantIndex, 0), scenario.variants.count - 1)
                            Button {
                                selectVariant(idx)
                            } label: {
                                ZStack {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                            .fill(palette.accent)
                                            .matchedGeometryEffect(id: "activeVariantPill", in: variantNamespace)
                                    } else {
                                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                            .fill(palette.linen)
                                    }

                                    Text(compact ? item.shortLabel : item.label)
                                        .font(EditorialFonts.codeCaption)
                                        .fontWeight(isSelected ? .semibold : .medium)
                                        .foregroundStyle(
                                            isSelected
                                                ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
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

            if !variant.summary.isEmpty {
                Text(variant.summary)
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Segmented Step Progress Bar

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                    let isCurrent = idx == safeStepIndex
                    let isCompleted = idx < safeStepIndex
                    let barColor: Color = {
                        if isCurrent { return palette.warn }
                        if isCompleted { return palette.accent }
                        return palette.hairline
                    }()

                    Button {
                        jumpToStep(idx)
                    } label: {
                        Capsule()
                            .fill(barColor)
                            .frame(height: isCurrent ? 7 : 5)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("跳转至第 \(idx + 1) 步：\(step.rule)")
                    .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
                }
            }
            .animation(springAnimation, value: safeStepIndex)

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
                    Text("轻点进度段可直达任意步骤")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
    }

    // MARK: - Active Expression Well

    private func expressionWell(step: ReductionStep, variant: ReductionVariant) -> some View {
        let style = RuleKindPresentation(kind: step.ruleKind, isFinalStep: isAtLastStep)
        let redexAccent = style.redexHighlightColor(in: palette)

        return VStack(alignment: .leading, spacing: 0) {
            // Top bar inside obsidian well
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(redexAccent)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)

                    Text(isAtLastStep ? "NORMAL FORM" : "ACTIVE REDEX")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(redexAccent)
                }

                Spacer(minLength: 8)

                Button {
                    copyExpression(step.fullExpression)
                } label: {
                    Label(didCopyExpression ? "已复制" : "复制当前式", systemImage: didCopyExpression ? "checkmark" : "doc.on.doc")
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(didCopyExpression ? palette.codeAccent : palette.codeMuted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(didCopyExpression ? "已复制当前表达式" : "复制当前归约表达式")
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
                    Text("前一步")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.codeMuted)

                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(prev.fullExpression)
                            .font(EditorialFonts.codeCaption)
                            .foregroundStyle(palette.codeMuted.opacity(0.85))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 2)
                .accessibilityLabel("前一步表达式：\(prev.fullExpression)")
            }

            // Main Active Expression with matchedGeometryEffect on the active redex
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .center, spacing: 0) {
                    if !step.before.isEmpty {
                        Text(step.before)
                            .font(compact ? EditorialFonts.codeInline : .system(.title3, design: .monospaced))
                            .foregroundStyle(palette.codeInk.opacity(0.90))
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    if !step.redex.isEmpty {
                        Text(step.redex)
                            .font(compact ? EditorialFonts.codeInline.weight(.semibold) : .system(.title3, design: .monospaced).weight(.semibold))
                            .foregroundStyle(Color(hex: "#FCFBF8"))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(redexAccent.opacity(0.26))
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(redexAccent, lineWidth: palette.isHighContrast ? 2.0 : 1.5)
                                }
                                .matchedGeometryEffect(id: "activeRedexPlate", in: redexNamespace)
                            )
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 2)
                    }

                    if !step.after.isEmpty {
                        Text(step.after)
                            .font(compact ? EditorialFonts.codeInline : .system(.title3, design: .monospaced))
                            .foregroundStyle(palette.codeInk.opacity(0.90))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, compact ? 14 : 20)
                .animation(springAnimation, value: safeStepIndex)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    palette.isDark ? palette.structuralRule : Color(hex: "#1A1B1E").opacity(0.20),
                    lineWidth: palette.isHighContrast ? 1.5 : 1
                )
        )
        .draggable(step.fullExpression)
        .contextMenu {
            Button("复制当前表达式", systemImage: "doc.on.doc") {
                copyExpression(step.fullExpression)
            }
            Button("复制原始表达式", systemImage: "text.alignleft") {
                copyExpression(variant.expression)
            }
            Button("在 GHCi 中验证", systemImage: "play.fill") {
                store.openInGhci(code: variant.ghciCode)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("当前归约表达式：\(step.fullExpression)，活跃归约子项：\(step.redex)")
        .accessibilityHint("可拖放此表达式至其他工作区或长按复制")
    }

    // MARK: - Rule Explanation & Heap Note Card

    private func ruleDetailCard(step: ReductionStep) -> some View {
        let style = RuleKindPresentation(kind: step.ruleKind, isFinalStep: isAtLastStep)

        return VStack(alignment: .leading, spacing: 10) {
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

            if let heapNote = step.heapNote, !heapNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "memorychip")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(style.heapTintColor(in: palette))
                        .padding(.top, 2)
                        .accessibilityHidden(true)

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

    // MARK: - Playback & GHCi Controls

    private func controlsBar(variant: ReductionVariant) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                stepNavigationButtons
                Spacer(minLength: 8)
                ghciVerifyButton(variant: variant)
            }

            VStack(alignment: .leading, spacing: 10) {
                stepNavigationButtons
                ghciVerifyButton(variant: variant)
            }
        }
    }

    private var stepNavigationButtons: some View {
        HStack(spacing: 8) {
            Button {
                resetSteps()
            } label: {
                Label("重置", systemImage: "arrow.counterclockwise")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 22)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .disabled(isAtFirstStep && !isAutoPlaying)
            .opacity((isAtFirstStep && !isAutoPlaying) ? 0.45 : 1.0)
            .accessibilityLabel("重置归约到第 1 步")

            Button {
                stepBackward()
            } label: {
                Label("上一步", systemImage: "chevron.backward")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .disabled(isAtFirstStep)
            .opacity(isAtFirstStep ? 0.45 : 1.0)
            .accessibilityLabel("上一步归约")

            Button {
                toggleAutoPlay()
            } label: {
                Label(
                    isAutoPlaying ? "暂停" : (reduceMotion ? "慢速步进" : "自动播放"),
                    systemImage: isAutoPlaying ? "pause.fill" : "play.fill"
                )
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: compact))
            .accessibilityLabel(isAutoPlaying ? "暂停自动归约步进" : "开始自动归约步进")
            .accessibilityHint(
                reduceMotion
                    ? "已开启减弱动态效果，将以较慢间隔静默切换步骤"
                    : "每 1.4 秒自动推进一步归约"
            )

            Button {
                stepForward()
            } label: {
                Label("下一步", systemImage: "chevron.forward")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .disabled(isAtLastStep)
            .opacity(isAtLastStep ? 0.45 : 1.0)
            .accessibilityLabel("下一步归约")
        }
    }

    private func ghciVerifyButton(variant: ReductionVariant) -> some View {
        Button {
            store.openInGhci(code: variant.ghciCode, command: .eval, autoRun: true)
        } label: {
            Label("在 GHCi 验证", systemImage: "terminal")
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: compact, tint: palette.accent))
        .accessibilityLabel("在 GHCi 中验证表达式 \(variant.ghciCode)")
        .accessibilityHint("打开 GHCi 面板并自动求值当前变体")
    }

    // MARK: - Expandable All Steps Timeline

    private var allStepsDisclosure: some View {
        VStack(alignment: .leading, spacing: 10) {
            HairlineDivider()

            Button {
                if reduceMotion {
                    showAllSteps.toggle()
                } else {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        showAllSteps.toggle()
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: showAllSteps ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 14)

                    Text("全部步骤一览")
                        .font(EditorialFonts.captionProse)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                        .foregroundStyle(palette.ink)

                    Text("共 \(steps.count) 步")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.mutedInk)

                    Spacer()

                    Text(showAllSteps ? "收起" : "展开")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(showAllSteps ? "收起全部归约步骤一览" : "展开全部 \(steps.count) 步归约一览")

            if showAllSteps {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                        let isCurrent = idx == safeStepIndex
                        let style = RuleKindPresentation(kind: step.ruleKind, isFinalStep: idx == steps.count - 1)

                        Button {
                            jumpToStep(idx)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Text(String(format: "%02d", idx + 1))
                                    .font(EditorialFonts.monoNumeral)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(isCurrent ? palette.accent : palette.mutedInk)
                                    .frame(width: 24, alignment: .leading)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 4) {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        Text(step.fullExpression)
                                            .font(EditorialFonts.codeCaption)
                                            .foregroundStyle(palette.ink)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }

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
                        .accessibilityLabel("第 \(idx + 1) 步，\(step.rule)，表达式 \(step.fullExpression)")
                        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
                    }
                }
            }
        }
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
        stopAutoPlay()
        if reduceMotion {
            selectedVariantIndex = index
            currentStepIndex = 0
        } else {
            withAnimation(springAnimation) {
                selectedVariantIndex = index
                currentStepIndex = 0
            }
        }
    }

    private func jumpToStep(_ index: Int) {
        stopAutoPlay()
        let clamped = min(max(index, 0), max(steps.count - 1, 0))
        if reduceMotion {
            currentStepIndex = clamped
        } else {
            withAnimation(springAnimation) {
                currentStepIndex = clamped
            }
        }
    }

    private func resetSteps() {
        stopAutoPlay()
        if reduceMotion {
            currentStepIndex = 0
        } else {
            withAnimation(springAnimation) {
                currentStepIndex = 0
            }
        }
    }

    private func stepBackward() {
        stopAutoPlay()
        guard safeStepIndex > 0 else { return }
        if reduceMotion {
            currentStepIndex = safeStepIndex - 1
        } else {
            withAnimation(springAnimation) {
                currentStepIndex = safeStepIndex - 1
            }
        }
    }

    private func stepForward() {
        stopAutoPlay()
        guard safeStepIndex < steps.count - 1 else { return }
        if reduceMotion {
            currentStepIndex = safeStepIndex + 1
        } else {
            withAnimation(springAnimation) {
                currentStepIndex = safeStepIndex + 1
            }
        }
    }

    private func toggleAutoPlay() {
        if isAutoPlaying {
            stopAutoPlay()
            return
        }

        if isAtLastStep {
            currentStepIndex = 0
        }

        isAutoPlaying = true
        let stepIntervalNanos: UInt64 = reduceMotion ? 2_400_000_000 : 1_400_000_000

        autoPlayTask?.cancel()
        autoPlayTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: stepIntervalNanos)
                guard !Task.isCancelled else { break }

                let shouldContinue = await MainActor.run { () -> Bool in
                    guard isAutoPlaying else { return false }
                    if currentStepIndex < steps.count - 1 {
                        if reduceMotion {
                            currentStepIndex += 1
                        } else {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                                currentStepIndex += 1
                            }
                        }
                        return currentStepIndex < steps.count - 1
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
        isAutoPlaying = false
    }

    private func copyExpression(_ text: String) {
        UIPasteboard.general.string = text
        didCopyExpression = true
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            await MainActor.run {
                didCopyExpression = false
            }
        }
    }
}

// MARK: - Rule Kind Semantic Presentation

private struct RuleKindPresentation {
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
        case "thunk":
            self.badgeTitle = "Thunk 悬置"
            self.badgeTone = .warn
            self.systemImage = "clock.arrow.2.circlepath"
        case "whnf":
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
        default:
            self.badgeTitle = kind.uppercased()
            self.badgeTone = .neutral
            self.systemImage = "arrow.right.circle"
        }
    }

    func redexHighlightColor(in palette: EditorialPalette) -> Color {
        if isFinalStep || normalizedKind == "share" || normalizedKind == "shortcircuit" {
            return palette.codeAccent
        }
        switch normalizedKind {
        case "thunk", "whnf":
            return Color(hex: "#DF8A5D")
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
