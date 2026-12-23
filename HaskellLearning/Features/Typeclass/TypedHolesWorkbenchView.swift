import SwiftUI
import UIKit

// MARK: - Zero-Lag Pre-Warmed Typed Holes Workbench (`TypedHolesWorkbenchView`)

/// Non-observable holder for the enclosing `UIScrollView` backing `TypedHolesWorkbenchView`,
/// enabling reliable post-layout auto-follow scroll checks & `#if DEBUG` benchmark telemetry
/// with strictly zero SwiftUI body invalidations.
@MainActor
private final class TypedHoleScrollViewBox {
    weak var scrollView: UIScrollView?
    var pendingAutoFollowTask: Task<Void, Never>?

    func cancelPendingScroll() {
        pendingAutoFollowTask?.cancel()
        pendingAutoFollowTask = nil
    }
}

/// Zero-overhead `UIViewRepresentable` probe that walks `superview` once on `didMoveToWindow`
/// to resolve the enclosing `UIScrollView` backing SwiftUI's `ScrollView`.
private struct TypedHoleScrollViewFinder: UIViewRepresentable {
    let onResolve: @MainActor (UIScrollView) -> Void

    final class ProbeView: UIView {
        var onResolve: (@MainActor (UIScrollView) -> Void)?
        private weak var lastResolved: UIScrollView?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            resolveIfPossible()
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            resolveIfPossible()
        }

        func resolveIfPossible() {
            var cursor: UIView? = superview
            while let current = cursor {
                if let sv = current as? UIScrollView {
                    if lastResolved !== sv {
                        lastResolved = sv
                        onResolve?(sv)
                    }
                    return
                }
                cursor = current.superview
            }
        }
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onResolve = onResolve
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.onResolve = onResolve
        uiView.resolveIfPossible()
    }
}

/// Isolated keep-alive workbench consuming off-main-thread `PreparedTypedHole` instances.
/// Zero synchronous `HaskellSyntaxHighlighter` or `EditorialInlineMarkdown` calls on tab switch;
/// persistent `ScrollView` chrome with smooth step-by-step unification auto-follow and pure-GPU 0.14s content fade.
struct TypedHolesWorkbenchView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var scrollViewBox = TypedHoleScrollViewBox()

    let hole: TypedHoleChallenge?
    let allHoles: [TypedHoleChallenge]
    let preparedHole: PreparedTypedHole?
    let isHolesActive: Bool
    let selectedCandidateId: String?
    let relatedTypeclassNode: TypeclassNode?
    let stageWidth: CGFloat
    let isTwoColumnLayout: Bool
    let onSelectCandidate: (TypedHoleCandidate, TypedHoleChallenge) -> Void
    let onResetHole: (TypedHoleChallenge) -> Void
    let onAdvanceToNextHole: () -> Void

    private func resolvedRevealedStepCount(for hole: TypedHoleChallenge) -> Int {
        let total = max(hole.unificationSteps.count, 1)
        let stored = studio.revealedStepsCountByHole[hole.id] ?? 1
        return min(max(stored, 1), total)
    }

    private func scheduleAutoFollowScroll(
        proxy: ScrollViewProxy,
        targetId: String,
        anchor: UnitPoint = .bottom,
        ensureScrollDownBottomMargin: Bool = false
    ) {
        scrollViewBox.cancelPendingScroll()
        scrollViewBox.pendingAutoFollowTask = Task { @MainActor in
            // Allow SwiftUI 2-3 frames (~36ms) to measure newly revealed derivation step height before scrolling.
            try? await Task.sleep(nanoseconds: 36_000_000)
            guard !Task.isCancelled else { return }

            if reduceMotion {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    proxy.scrollTo(targetId, anchor: anchor)
                }
            } else {
                withAnimation(.easeOut(duration: 0.28)) {
                    proxy.scrollTo(targetId, anchor: anchor)
                }
            }

            if ensureScrollDownBottomMargin, let sv = scrollViewBox.scrollView {
                // Verify post-scroll that in single-column (or bottom-of-page) derivations, the bottom
                // breathing room is smoothly revealed without leaving the active card clipped below the fold.
                try? await Task.sleep(nanoseconds: 60_000_000)
                guard !Task.isCancelled else { return }
                let maxOffsetY = max(
                    -sv.adjustedContentInset.top,
                    sv.contentSize.height + sv.adjustedContentInset.bottom - sv.bounds.height
                )
                if maxOffsetY > sv.contentOffset.y + 8 && !isTwoColumnLayout {
                    let targetY = min(maxOffsetY, max(sv.contentOffset.y, maxOffsetY - 4))
                    if targetY > sv.contentOffset.y + 4 {
                        sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: targetY), animated: !reduceMotion)
                    }
                }
            }
        }
    }

    var body: some View {
        if let hole {
            if let prepared = preparedHole {
                preparedWorkbenchScrollView(hole: hole, prepared: prepared)
            } else if isHolesActive {
                // Cold-entry calm Lottie loader while `prewarmTypedHoles` builds off-main-thread (0ms main-thread stall)
                EditorialLottieLoadingView(title: "正在准备类型空洞推导…")
            } else {
                // Never spin an offscreen Lottie animation while pre-mounted behind the graph sub-tab
                Color.clear
            }
        } else {
            ContentUnavailableView(
                "暂无 Typed Holes 挑战",
                systemImage: "questionmark.square.dashed",
                description: Text("请从左侧目录选择一道类型推导题。")
            )
        }
    }

    // MARK: - Workbench Scroll Container & Responsive Columns

    private func preparedWorkbenchScrollView(
        hole: TypedHoleChallenge,
        prepared: PreparedTypedHole
    ) -> some View {
        let selectedPreparedCandidate = selectedCandidateId.flatMap { prepared.candidatesById[$0] }
        let currentRevealedCount = resolvedRevealedStepCount(for: hole)

        return ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Color.clear
                        .frame(height: 0)
                        .id("typed-hole-top")

                    // Open editorial challenge header directly on canvas
                    typedHoleHeader(prepared: prepared)

                    HairlineDivider()

                    if isTwoColumnLayout {
                        twoColumnWorkbenchLayout(
                            hole: hole,
                            prepared: prepared,
                            selectedCandidate: selectedPreparedCandidate,
                            revealedCount: currentRevealedCount,
                            scrollProxy: scrollProxy
                        )
                    } else {
                        singleColumnWorkbenchLayout(
                            hole: hole,
                            prepared: prepared,
                            selectedCandidate: selectedPreparedCandidate,
                            revealedCount: currentRevealedCount,
                            scrollProxy: scrollProxy
                        )
                    }
                }
                .frame(maxWidth: isTwoColumnLayout ? 1220 : 840, alignment: .leading)
                .padding(.horizontal, isTwoColumnLayout ? 36 : 22)
                .padding(.top, 20)
                .padding(.bottom, 44)
                .frame(maxWidth: .infinity, alignment: .center)
                .background(
                    TypedHoleScrollViewFinder { resolvedScrollView in
                        resolvedScrollView.accessibilityIdentifier = "typeclass.holes.scrollview"
                        scrollViewBox.scrollView = resolvedScrollView
                        #if DEBUG
                        studio.debugTypedHolesScrollView = resolvedScrollView
                        #endif
                    }
                )
            }
            .accessibilityIdentifier("typeclass.holes.scrollview")
            .onChange(of: hole.id) { _, _ in
                scrollViewBox.cancelPendingScroll()
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    scrollProxy.scrollTo("typed-hole-top", anchor: .top)
                }
                if let sv = scrollViewBox.scrollView {
                    sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: -sv.adjustedContentInset.top), animated: false)
                }
            }
            .onChange(of: currentRevealedCount) { oldCount, newCount in
                guard isHolesActive else { return }
                if newCount > oldCount {
                    scheduleAutoFollowScroll(
                        proxy: scrollProxy,
                        targetId: "unification-follow-anchor",
                        anchor: .bottom,
                        ensureScrollDownBottomMargin: true
                    )
                } else if newCount == 1 && oldCount > 1 {
                    scheduleAutoFollowScroll(
                        proxy: scrollProxy,
                        targetId: "unification-section-top",
                        anchor: .top
                    )
                }
            }
            .onChange(of: selectedCandidateId) { oldId, newId in
                guard isHolesActive, newId != nil, newId != oldId else { return }
                scheduleAutoFollowScroll(
                    proxy: scrollProxy,
                    targetId: "candidate-verification-anchor",
                    anchor: .bottom
                )
            }
            .onDisappear {
                scrollViewBox.cancelPendingScroll()
            }
        }
    }

    /// True iPad Landscape 2-Column Layout (>= 940pt) with crisp architectural center hairline rule:
    /// Left: Expression Plate + GeckoGraph 类型结构图谱 + Candidate Choices (+ Verification Feedback)
    /// Right: GHC 9.10 Diagnostic + Step-by-step Unification Derivation
    private func twoColumnWorkbenchLayout(
        hole: TypedHoleChallenge,
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?,
        revealedCount: Int,
        scrollProxy: ScrollViewProxy
    ) -> some View {
        HStack(alignment: .top, spacing: 56) {
            VStack(alignment: .leading, spacing: 22) {
                workbenchPrimaryContent(
                    hole: hole,
                    prepared: prepared,
                    selectedCandidate: selectedCandidate,
                    scrollProxy: scrollProxy
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 24) {
                ghcHintDisclosurePanel(prepared: prepared)

                HairlineDivider()

                unificationDerivationSection(
                    prepared: prepared,
                    revealedCount: revealedCount
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(alignment: .center) {
            Rectangle()
                .fill(palette.hairline)
                .frame(width: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)
        }
    }

    /// Clean single-column vertical flow (< 940pt) with crisp hairline architectural rhythm.
    private func singleColumnWorkbenchLayout(
        hole: TypedHoleChallenge,
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?,
        revealedCount: Int,
        scrollProxy: ScrollViewProxy
    ) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            workbenchPrimaryContent(
                hole: hole,
                prepared: prepared,
                selectedCandidate: selectedCandidate,
                scrollProxy: scrollProxy
            )

            HairlineDivider()
                .padding(.top, 2)

            ghcHintDisclosurePanel(prepared: prepared)

            HairlineDivider()

            unificationDerivationSection(
                prepared: prepared,
                revealedCount: revealedCount
            )
        }
    }

    @ViewBuilder
    private func workbenchPrimaryContent(
        hole: TypedHoleChallenge,
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?,
        scrollProxy: ScrollViewProxy
    ) -> some View {
        typedHoleExpressionPlate(
            prepared: prepared,
            selectedCandidate: selectedCandidate,
            onResetWithScroll: { targetHole in
                onResetHole(targetHole)
                scheduleAutoFollowScroll(proxy: scrollProxy, targetId: "typed-hole-top", anchor: .top)
            }
        )

        GeckoTypeSignatureDiagram(
            title: "类型结构图谱",
            methodName: nil,
            signature: hole.inferredHoleType,
            holeState: geckoHoleState(
                for: hole,
                selectedCandidate: selectedCandidate
            ),
            candidateComparison: geckoCandidateComparison(
                for: selectedCandidate
            ),
            contextBlueprint: geckoContextBlueprint(for: relatedTypeclassNode),
            surfaceStyle: .workbench
        )

        HairlineDivider()
            .padding(.top, 2)

        candidateListSection(
            prepared: prepared,
            selectedCandidate: selectedCandidate
        )

        EditorialFluidReveal(isExpanded: selectedCandidate != nil) {
            if let candidate = selectedCandidate {
                candidateVerificationPanel(
                    preparedCandidate: candidate,
                    hole: hole
                )
            }
        }

        Color.clear
            .frame(height: 1)
            .id("candidate-verification-anchor")
    }

    // MARK: - Gecko Diagram Mapping

    private func geckoHoleState(
        for hole: TypedHoleChallenge,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> GeckoHoleSocketState {
        guard let candidate = selectedCandidate?.candidate else {
            return .open(placeholder: hole.holeDisplay)
        }
        if candidate.isValid {
            return .unified(code: candidate.code)
        }
        return .mismatch(placeholder: hole.holeDisplay, attemptedCode: candidate.code)
    }

    private func geckoCandidateComparison(
        for selectedCandidate: PreparedTypedHoleCandidate?
    ) -> GeckoCandidateComparison? {
        guard let candidate = selectedCandidate?.candidate else { return nil }
        return GeckoCandidateComparison(
            code: candidate.code,
            typeSignature: candidate.typeSignature,
            isValid: candidate.isValid
        )
    }

    private func geckoContextBlueprint(
        for node: TypeclassNode?
    ) -> GeckoContextBlueprint? {
        guard let node,
              let primary = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) else {
            return nil
        }
        return GeckoContextBlueprint(
            typeclassName: node.id,
            methodName: primary.methodName,
            typeSignature: primary.typeSignature
        )
    }

    // MARK: - Header & Expression Plate

    private func typedHoleHeader(prepared: PreparedTypedHole) -> some View {
        let hole = prepared.hole
        return VStack(alignment: .leading, spacing: 10) {
            TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "questionmark.square.dashed")
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                        .accessibilityHidden(true)
                    Text(hole.conceptTag)
                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.tintedSelectionInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.tintedSelectionFill))
                .overlay(Capsule().strokeBorder(palette.tintedSelectionBorder, lineWidth: 0.5))

                EditorialBadge("_ :: \(hole.inferredHoleType)", tone: .neutral)
            }

            Text(prepared.renderedTitle)
                .font(EditorialFonts.scaledTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(3 * fontScale.scaleMultiplier)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func typedHoleExpressionPlate(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?,
        onResetWithScroll: @escaping (TypedHoleChallenge) -> Void
    ) -> some View {
        let hole = prepared.hole
        let candidate = selectedCandidate?.candidate
        let holeText = candidate?.code ?? hole.holeDisplay
        let holeAccent: Color = {
            guard let candidate else { return palette.tintedSelectionInk }
            return candidate.isValid ? palette.jade : palette.vermilion
        }()
        let holeFillTint: Color = {
            guard let candidate else { return palette.tintedSelectionFill }
            return candidate.isValid ? palette.jadeTint : palette.vermilionTint
        }()
        let holeBorderColor: Color = {
            guard let candidate else { return palette.tintedSelectionBorder }
            return (candidate.isValid ? palette.jade : palette.vermilion).opacity(0.75)
        }()
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"

        let outerHorizontalPadding: CGFloat = isTwoColumnLayout ? 36 : 22
        let containerMaxWidth: CGFloat = isTwoColumnLayout ? 1220 : 840
        let contentWidth = min(max(stageWidth - outerHorizontalPadding * 2, 260), containerMaxWidth)
        let columnWidth = isTwoColumnLayout ? max((contentWidth - 56) * 0.5, 240) : contentWidth
        let availableExprWidth = max(columnWidth - 36 - (candidate != nil ? 86 : 0), 160)
        let scale = fontScale.scaleMultiplier
        let charCount = CGFloat(filledExpression.count)
        let largeSingleLineWidth = charCount * (19.5 * scale * 0.62) + 34
        let mediumSingleLineWidth = charCount * (16.0 * scale * 0.62) + 30

        return HStack(alignment: .center, spacing: 12) {
            Group {
                if largeSingleLineWidth <= availableExprWidth {
                    typedHoleSingleLineExpression(
                        prepared: prepared,
                        holeText: holeText,
                        holeAccent: holeAccent,
                        holeFillTint: holeFillTint,
                        holeBorderColor: holeBorderColor,
                        pointSize: 19.5
                    )
                } else if mediumSingleLineWidth <= availableExprWidth {
                    typedHoleSingleLineExpression(
                        prepared: prepared,
                        holeText: holeText,
                        holeAccent: holeAccent,
                        holeFillTint: holeFillTint,
                        holeBorderColor: holeBorderColor,
                        pointSize: 16.0
                    )
                } else {
                    typedHoleWrappingExpression(
                        prepared: prepared,
                        holeText: holeText,
                        holeAccent: holeAccent,
                        holeFillTint: holeFillTint,
                        holeBorderColor: holeBorderColor,
                        pointSize: 15.0
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)

            if candidate != nil {
                StudioResetButton(
                    title: "重置",
                    reduceMotion: reduceMotion,
                    accessibilityLabel: "重置表达式为空洞占位符"
                ) {
                    onResetWithScroll(hole)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, candidate != nil ? 12 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    candidate != nil ? holeAccent.opacity(0.45) : palette.hairline,
                    lineWidth: candidate != nil ? 1.25 : 0.5
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(filledExpression)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
    }

    private func typedHolePillView(
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat
    ) -> some View {
        Text(holeText)
            .font(EditorialFonts.scaledCode(pointSize, weight: .bold, scale: fontScale))
            .foregroundStyle(holeAccent)
            .padding(.horizontal, pointSize >= 18 ? 10 : 8)
            .padding(.vertical, pointSize >= 18 ? 4 : 3)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(holeFillTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(holeBorderColor, lineWidth: 1.25)
            )
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 4)
            .contentTransition(.opacity)
    }

    private func typedHoleSingleLineExpression(
        prepared: PreparedTypedHole,
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat
    ) -> some View {
        let hole = prepared.hole
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return HStack(alignment: .center, spacing: 0) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            typedHolePillView(
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: pointSize
            )

            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func typedHoleWrappingExpression(
        prepared: PreparedTypedHole,
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat
    ) -> some View {
        let hole = prepared.hole
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return GeckoCenteredFlowLayout(horizontalSpacing: 0, verticalSpacing: 8) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            typedHolePillView(
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: pointSize
            )

            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Candidates & Verification Panel

    private func candidateListSection(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> some View {
        let hole = prepared.hole

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(title: "候选表达式")

            VStack(alignment: .leading, spacing: 8) {
                ForEach(prepared.candidates) { item in
                    let candidate = item.candidate
                    let isChosen = selectedCandidate?.id == candidate.id
                    let surfaceColor: Color = {
                        guard isChosen else { return palette.folio }
                        return candidate.isValid ? palette.jadeTint : palette.vermilionTint
                    }()
                    let statusColor: Color = candidate.isValid ? palette.jade : palette.vermilion

                    let shakeTrigger = studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)"] ?? 0

                    Button {
                        onSelectCandidate(candidate, hole)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(
                                systemName: isChosen
                                    ? (candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    : "circle"
                            )
                            .font(EditorialFonts.scaled(19, scale: fontScale))
                            .foregroundStyle(isChosen ? statusColor : palette.mutedInk)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce.byLayer, value: isChosen && candidate.isValid)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.highlightedCode)
                                    .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                    .multilineTextAlignment(.leading)

                                Text(":: \(item.highlightedTypeSignature)")
                                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(surfaceColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isChosen ? statusColor.opacity(0.55) : palette.hairline,
                                    lineWidth: isChosen ? 1.25 : 0.5
                                )
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.88))
                    .editorialShake(trigger: shakeTrigger, amplitude: 7)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("候选表达式 \(candidate.code)，类型 \(candidate.typeSignature)")
                    .accessibilityValue(isChosen ? (candidate.isValid ? "类型匹配" : "类型冲突") : "未检验")
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : [.isButton])
                }
            }
        }
    }

    private func candidateVerificationPanel(
        preparedCandidate: PreparedTypedHoleCandidate,
        hole: TypedHoleChallenge
    ) -> some View {
        let candidate = preparedCandidate.candidate
        let accent = candidate.isValid ? palette.jade : palette.vermilion

        return VStack(alignment: .leading, spacing: 14) {
            HairlineDivider()

            // Open architectural left-ruled editorial feedback directly on canvas (zero nested rounded boxes)
            HStack(alignment: .top, spacing: 14) {
                Capsule()
                    .fill(accent)
                    .frame(width: 3)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                            .foregroundStyle(accent)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)

                        Text(candidate.isValid ? "类型匹配" : "类型冲突")
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(accent)

                        Spacer(minLength: 8)
                    }

                    if candidate.isValid, let evalResult = candidate.evalResult, !evalResult.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("求值结果")
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.jade)

                            Text(evalResult)
                                .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .top) { HairlineDivider() }
                        .overlay(alignment: .bottom) { HairlineDivider() }
                    }

                    if !candidate.isValid, let ghcError = candidate.ghcError, !ghcError.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Rectangle()
                                .fill(palette.vermilion.opacity(0.55))
                                .frame(width: 2)
                                .accessibilityHidden(true)

                            Text(ghcError)
                                .font(EditorialFonts.scaledCodeCaption(fontScale))
                                .foregroundStyle(palette.vermilion)
                                .multilineTextAlignment(.leading)
                                .lineSpacing(3.5 * fontScale.scaleMultiplier)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 4)
                    }

                    Text(preparedCandidate.renderedExplanation)
                        .font(EditorialFonts.scaledBody(fontScale))
                        .foregroundStyle(palette.ink)
                        .lineSpacing(5 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)

                    if candidate.isValid && allHoles.count > 1 {
                        HStack(spacing: 10) {
                            Button {
                                onAdvanceToNextHole()
                            } label: {
                                HStack(spacing: 6) {
                                    Text("下一道空洞")
                                    Image(systemName: "arrow.right")
                                        .accessibilityHidden(true)
                                }
                            }
                            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

                            Spacer(minLength: 0)
                        }
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - GHC Diagnostic & Step-by-Step Unification Timeline

    private func ghcHintDisclosurePanel(prepared: PreparedTypedHole) -> some View {
        let holeId = prepared.hole.id
        let isRevealedBinding = Binding<Bool>(
            get: { studio.showGhcHintByHole[holeId] ?? true },
            set: { studio.showGhcHintByHole[holeId] = $0 }
        )

        // Open architectural disclosure directly on canvas (zero outer card chrome)
        return EditorialFluidDisclosure(
            isExpanded: isRevealedBinding,
            showChevron: true,
            chevronTint: palette.mutedInk,
            headerPadding: EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0),
            contentSpacing: 10,
            showDividerWhenExpanded: false,
            accessibilityExpandLabel: "展开 GHC 编译器提示",
            accessibilityCollapseLabel: "收起 GHC 编译器提示"
        ) {
            HStack(spacing: 8) {
                Image(systemName: "terminal")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.codeAccent)
                    .accessibilityHidden(true)

                Text("GHC 9.10 诊断")
                    .font(
                        EditorialFonts.scaledCode(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
            }
        } content: {
            HStack(alignment: .top, spacing: 14) {
                Rectangle()
                    .fill(palette.structuralRule)
                    .frame(width: 2)
                    .accessibilityHidden(true)

                Text(prepared.diagnosticText)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        }
    }

    private func unificationDerivationSection(
        prepared: PreparedTypedHole,
        revealedCount: Int
    ) -> some View {
        let hole = prepared.hole
        let total = max(prepared.unificationSteps.count, 1)
        let clampedRevealed = min(max(revealedCount, 1), total)
        let isComplete = clampedRevealed >= total
        let progressRatio = CGFloat(clampedRevealed) / CGFloat(total)
        let badgeDiameter = max(26, ceil(26 * fontScale.scaleMultiplier))
        let activeColor: Color = isComplete ? palette.jade : palette.accent
        let activeInk: Color = isComplete ? palette.jade : palette.tintedSelectionInk
        let activeCardFill: Color = isComplete
            ? palette.jadeTint.opacity(palette.isDark ? 0.22 : 0.36)
            : palette.tintedSelectionFill.opacity(palette.isDark ? 0.72 : 0.65)
        let activeCardBorder: Color = isComplete
            ? palette.jade.opacity(palette.isDark ? 0.44 : 0.34)
            : palette.tintedSelectionBorder

        return VStack(alignment: .leading, spacing: 14) {
            Color.clear
                .frame(height: 0)
                .id("unification-section-top")

            EditorialSectionHeader(
                title: "类型统一推导（\(clampedRevealed)/\(total)）"
            ) {
                HStack(spacing: 6) {
                    if total > 1 {
                        Button {
                            StudioHaptics.selection()
                            let nextCount = isComplete ? 1 : total
                            withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                                studio.revealedStepsCountByHole[hole.id] = nextCount
                            }
                        } label: {
                            Label(
                                isComplete ? "单步演练" : "显示全部",
                                systemImage: isComplete ? "arrow.counterclockwise" : "list.bullet.indent"
                            )
                        }
                        .buttonStyle(EditorialGhostButtonStyle(tint: activeInk))
                    }
                }
            }

            unificationProgressBar(
                progressRatio: progressRatio,
                activeColor: activeColor,
                revealedCount: clampedRevealed
            )

            // Vertical Derivation Timeline Spine connecting Step 1 -> Step 2 -> ... -> Final Unified Type
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(prepared.unificationSteps.prefix(clampedRevealed).enumerated()), id: \.element.id) { idx, item in
                    let isLatestStep = idx == clampedRevealed - 1
                    unificationStepRow(
                        hole: hole,
                        item: item,
                        isLatestStep: isLatestStep,
                        isComplete: isComplete,
                        badgeDiameter: badgeDiameter,
                        activeColor: activeColor,
                        activeInk: activeInk,
                        activeCardFill: activeCardFill,
                        activeCardBorder: activeCardBorder
                    )
                }

                unificationTimelineFooter(
                    hole: hole,
                    clampedRevealed: clampedRevealed,
                    total: total,
                    isComplete: isComplete,
                    badgeDiameter: badgeDiameter
                )
            }

            // Auto-follow bottom sentinel with breathing room so the newest step + action bar are never clipped
            Color.clear
                .frame(height: 24)
                .id("unification-follow-anchor")
        }
    }

    private func unificationProgressBar(
        progressRatio: CGFloat,
        activeColor: Color,
        revealedCount: Int
    ) -> some View {
        GeometryReader { barProxy in
            let trackW = max(barProxy.size.width, 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(palette.linen)
                    .frame(height: 3.5)

                Capsule()
                    .fill(activeColor)
                    .frame(width: max(12, trackW * progressRatio), height: 3.5)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion),
                        value: revealedCount
                    )
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }

    private func unificationStepRow(
        hole: TypedHoleChallenge,
        item: PreparedTypedHoleStep,
        isLatestStep: Bool,
        isComplete: Bool,
        badgeDiameter: CGFloat,
        activeColor: Color,
        activeInk: Color,
        activeCardFill: Color,
        activeCardBorder: Color
    ) -> some View {
        let step = item.step

        return HStack(alignment: .top, spacing: 14) {
            unificationStepBadge(
                stepNumber: step.step,
                isLatestStep: isLatestStep,
                isComplete: isComplete,
                badgeDiameter: badgeDiameter,
                activeCardBorder: activeCardBorder
            )

            unificationStepCard(
                item: item,
                isLatestStep: isLatestStep,
                isComplete: isComplete,
                activeColor: activeColor,
                activeInk: activeInk,
                activeCardFill: activeCardFill,
                activeCardBorder: activeCardBorder
            )
        }
        .background(alignment: .leading) {
            // Continuous vertical spine extending smoothly into the next step or inline footer/conclusion
            Rectangle()
                .fill(
                    isLatestStep
                        ? activeCardBorder
                        : palette.hairline
                )
                .frame(width: isLatestStep ? 1.5 : 1.0)
                .padding(.leading, (badgeDiameter + 6) * 0.5 - (isLatestStep ? 0.75 : 0.5))
                .padding(.top, badgeDiameter + (isLatestStep ? 10 : 6))
                .accessibilityHidden(true)
        }
        .id("unification-step-\(hole.id)-\(step.step)")
        .transition(
            reduceMotion
                ? .opacity
                : .opacity.combined(with: .offset(y: 6))
        )
    }

    private func unificationStepBadge(
        stepNumber: Int,
        isLatestStep: Bool,
        isComplete: Bool,
        badgeDiameter: CGFloat,
        activeCardBorder: Color
    ) -> some View {
        ZStack {
            if isLatestStep {
                Circle()
                    .strokeBorder(activeCardBorder, lineWidth: 1.5)
                    .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
            }

            Circle()
                .fill(
                    isLatestStep
                        ? (isComplete ? palette.jade : palette.tintedSelectionFill)
                        : palette.linen
                )
                .frame(width: badgeDiameter, height: badgeDiameter)
                .overlay(
                    Circle()
                        .strokeBorder(
                            isLatestStep
                                ? (isComplete ? Color.clear : palette.tintedSelectionBorder)
                                : palette.structuralRule,
                            lineWidth: 0.85
                        )
                )

            Text("\(stepNumber)")
                .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                .foregroundStyle(
                    isLatestStep
                        ? (isComplete ? palette.accentForeground : palette.tintedSelectionInk)
                        : palette.secondaryInk
                )
        }
        .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
        .padding(.top, isLatestStep ? 6 : 2)
    }

    private func unificationStepCard(
        item: PreparedTypedHoleStep,
        isLatestStep: Bool,
        isComplete: Bool,
        activeColor: Color,
        activeInk: Color,
        activeCardFill: Color,
        activeCardBorder: Color
    ) -> some View {
        let step = item.step
        let stepTintColor: Color = isLatestStep ? activeInk : palette.secondaryInk

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                if isLatestStep && !isComplete {
                    Text(step.source)
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.tintedSelectionInk)
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.tintedSelectionFill))
                        .overlay(Capsule().strokeBorder(palette.tintedSelectionBorder, lineWidth: 0.5))
                } else {
                    EditorialBadge(
                        step.source,
                        tone: isLatestStep ? .verified : .neutral
                    )
                }

                Spacer(minLength: 0)
            }

            // Explicit Hindley-Milner constraint turnstile equation plate (concentric sm inside md)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("⊢")
                    .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                    .foregroundStyle(stepTintColor)
                    .accessibilityHidden(true)

                Text(item.highlightedConstraint)
                    .font(EditorialFonts.scaledCode(13, weight: isLatestStep ? .semibold : .medium, scale: fontScale))
                    .multilineTextAlignment(.leading)
                    .lineSpacing(3 * fontScale.scaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isLatestStep ? palette.codeWell : palette.folio.opacity(palette.isDark ? 0.65 : 0.82))
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        isLatestStep ? activeCardBorder : palette.hairline,
                        lineWidth: isLatestStep ? 0.85 : 0.5
                    )
            )

            Text(item.renderedDetail)
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(isLatestStep ? palette.ink : palette.secondaryInk)
                .lineSpacing(4.5 * fontScale.scaleMultiplier)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(isLatestStep ? 13 : 2)
        .padding(.leading, isLatestStep ? 2 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isLatestStep {
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(activeCardFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                            .strokeBorder(activeCardBorder, lineWidth: 0.9)
                    )
                    .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(activeColor)
                            .frame(width: 3)
                            .padding(.vertical, 10)
                            .padding(.leading, 4)
                    }
            }
        }
        .padding(.bottom, 14)
    }

    private func unificationTimelineFooter(
        hole: TypedHoleChallenge,
        clampedRevealed: Int,
        total: Int,
        isComplete: Bool,
        badgeDiameter: CGFloat
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(isComplete ? palette.jade : palette.tintedSelectionFill)
                    .frame(width: badgeDiameter, height: badgeDiameter)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isComplete ? Color.clear : palette.tintedSelectionBorder,
                                lineWidth: 1.0
                            )
                    )

                Image(systemName: isComplete ? "checkmark" : "arrow.down")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(isComplete ? palette.accentForeground : palette.tintedSelectionInk)
                    .accessibilityHidden(true)
            }
            .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
            .padding(.top, 4)

            if !isComplete {
                Button {
                    StudioHaptics.selection()
                    withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                        studio.revealedStepsCountByHole[hole.id] = min(clampedRevealed + 1, total)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                            .accessibilityHidden(true)
                        Text("下一步推导（\(clampedRevealed + 1)/\(total)）")
                    }
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .accessibilityLabel("推进到第 \(clampedRevealed + 1) 步类型统一推导")
                .padding(.top, 2)
            } else {
                // Final Unified Type Conclusion Card
                VStack(alignment: .leading, spacing: 8) {
                    Text("最终统一类型")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.jade)

                    Text("_ :: \(hole.inferredHoleType)")
                        .font(EditorialFonts.scaledCode(14, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .fill(palette.jadeTint.opacity(palette.isDark ? 0.24 : 0.45))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.jade.opacity(palette.isDark ? 0.48 : 0.40), lineWidth: 1.0)
                )
                .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                .transition(.opacity.combined(with: .offset(y: 6)))
            }
        }
    }
}
