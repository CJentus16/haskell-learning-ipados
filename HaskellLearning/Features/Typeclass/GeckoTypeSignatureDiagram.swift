import SwiftUI

// MARK: - GeckoGraph Geometric Variable Identity System (Strictly Monochrome Shapes)

private enum GeckoVarGlyphKind: Int, CaseIterable, Sendable {
    case circle         // ● (a)
    case diamond        // ◆ (b)
    case triangle       // ▲ (c)
    case square         // ■ (r / e / d / s / w)
    case ring           // ○ (5th distinct var fallback)
    case hollowDiamond  // ◇ (6th distinct var fallback)
}

/// Deterministic geometric identity assignment so every distinct polymorphic variable (`a`, `b`, `c`, `r`/`e`, ...)
/// carries a unique, consistent vector shape across the entire signature without rainbow colors.
private struct GeckoTypeVarRegistry: Sendable {
    private let mapping: [String: GeckoVarGlyphKind]
    let orderedVars: [String]

    init(variables: [String]) {
        self.orderedVars = variables
        var assigned: [String: GeckoVarGlyphKind] = [:]
        var used: Set<GeckoVarGlyphKind> = []

        // Pin canonical GeckoGraph anchors first (`a -> ●`, `b -> ◆`, `c -> ▲`, `r/e -> ■`)
        let pinned: [(String, GeckoVarGlyphKind)] = [
            ("a", .circle),
            ("b", .diamond),
            ("c", .triangle),
            ("r", .square),
            ("e", .square)
        ]
        for (name, glyph) in pinned where variables.contains(name) {
            if !used.contains(glyph) {
                assigned[name] = glyph
                used.insert(glyph)
            }
        }

        // Assign remaining distinct variables deterministically in appearance order without shape collision
        let fallbackOrder: [GeckoVarGlyphKind] = [.square, .circle, .diamond, .triangle, .ring, .hollowDiamond]
        for name in variables where assigned[name] == nil {
            if let next = fallbackOrder.first(where: { !used.contains($0) }) {
                assigned[name] = next
                used.insert(next)
            } else {
                let idx = abs(name.hashValue) % GeckoVarGlyphKind.allCases.count
                assigned[name] = GeckoVarGlyphKind(rawValue: idx) ?? .square
            }
        }

        self.mapping = assigned
    }

    func glyph(for name: String) -> GeckoVarGlyphKind {
        if let mapped = mapping[name] { return mapped }
        switch name {
        case "a": return .circle
        case "b": return .diamond
        case "c": return .triangle
        case "r", "e", "s", "w", "d": return .square
        default: return .ring
        }
    }
}

private struct GeckoDiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

private struct GeckoTriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct GeckoVarGlyphView: View {
    let kind: GeckoVarGlyphKind
    let size: CGFloat
    let color: Color

    var body: some View {
        Group {
            switch kind {
            case .circle:
                Circle()
                    .fill(color)
            case .diamond:
                GeckoDiamondShape()
                    .fill(color)
            case .triangle:
                GeckoTriangleShape()
                    .fill(color)
            case .square:
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(color)
            case .ring:
                Circle()
                    .strokeBorder(color, lineWidth: 1.45)
            case .hollowDiamond:
                GeckoDiamondShape()
                    .stroke(color, lineWidth: 1.35)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Vertically-Centered Wrapping Blueprint Flow Layout

/// Precision wrapping flow layout that vertically centers every stage in each row along one optical
/// baseline, preventing any horizontal clipping across `.compact / .standard / .large` font scales.
struct GeckoCenteredFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 7
    var verticalSpacing: CGFloat = 9

    private struct Row {
        var items: [(subview: LayoutSubview, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil))
            let proposedWidth = current.items.isEmpty ? size.width : (current.width + horizontalSpacing + size.width)
            if !current.items.isEmpty && proposedWidth > maxWidth {
                rows.append(current)
                current = Row(items: [(subview, size)], width: size.width, height: size.height)
            } else {
                current.items.append((subview, size))
                current.width = proposedWidth
                current.height = max(current.height, size.height)
            }
        }
        if !current.items.isEmpty {
            rows.append(current)
        }
        return rows
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        let widestRow = rows.map(\.width).max() ?? 0
        let totalHeight = rows.enumerated().reduce(CGFloat(0)) { acc, entry in
            acc + entry.element.height + (entry.offset > 0 ? verticalSpacing : 0)
        }
        return CGSize(
            width: proposal.width ?? widestRow,
            height: totalHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        var y = bounds.minY

        for row in rows {
            var x = bounds.minX
            let rowMidY = y + row.height * 0.5
            for item in row.items {
                let itemY = rowMidY - item.size.height * 0.5
                item.subview.place(
                    at: CGPoint(x: x, y: itemY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }
}

// MARK: - GeckoGraph Visual Signature Blueprint (`GeckoTypeSignatureDiagram`)

enum GeckoHoleSocketState: Equatable {
    case none
    case open(placeholder: String)
    case unified(code: String)
    case mismatch(placeholder: String, attemptedCode: String)

    var isUnified: Bool {
        if case .unified = self { return true }
        return false
    }

    var isOpenOrMismatch: Bool {
        switch self {
        case .open, .mismatch: return true
        case .none, .unified: return false
        }
    }
}

struct GeckoCandidateComparison: Equatable {
    let code: String
    let typeSignature: String
    let isValid: Bool
}

struct GeckoContextBlueprint: Equatable {
    let typeclassName: String
    let methodName: String
    let typeSignature: String
}

enum GeckoPlateSurface {
    case workbench
    case sheet
}

/// Pure Visual Polymorphism & Currying Blueprint inspired by GeckoGraph (2024):
/// - Geometric identity markers (`● a`, `◆ b`, `▲ c`, `■ r/e`) track polymorphic flow in 2+1 monochrome style.
/// - Architectural capsule frames (`f [ ● a ]`, `m [ ◆ b ]`) visualize functorial / monadic contexts.
/// - Recessed nested socket plates (`[ λ ● a → ◆ b ]`) expose higher-order function slots & exact function order.
/// - Open dashed Signature Indigo hole sockets (`_`) animate shut into solid Muted Sage upon valid unification.
struct GeckoTypeSignatureDiagram: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let title: String
    let methodName: String?
    let signature: String
    let holeState: GeckoHoleSocketState
    let candidateComparison: GeckoCandidateComparison?
    let contextBlueprint: GeckoContextBlueprint?
    let surfaceStyle: GeckoPlateSurface

    private var parsed: ParsedGeckoSignature {
        GeckoTypeSignatureParser.parse(signature)
    }

    private var leftRailColor: Color {
        switch holeState {
        case .unified:
            return palette.jade
        case .mismatch:
            return palette.vermilion
        case .open:
            return palette.accent
        case .none:
            return parsed.root.functionOrder >= 2 ? palette.accent : palette.structuralRule
        }
    }

    private var plateBackground: Color {
        switch surfaceStyle {
        case .workbench: return palette.folio
        case .sheet: return palette.canvas
        }
    }

    private var stageBackground: Color {
        switch surfaceStyle {
        case .workbench:
            return palette.codeWell.opacity(palette.isDark ? 0.72 : 0.62)
        case .sheet:
            return palette.codeWell.opacity(palette.isDark ? 0.85 : 0.72)
        }
    }

    var body: some View {
        let parsedSig = parsed
        let root = parsedSig.root
        let chain = root.curriedChain
        let registry = GeckoTypeVarRegistry(variables: root.distinctTypeVariables)
        let order = root.functionOrder
        let showOrderBadge = order >= 2
        let orderTone: EditorialBadgeTone = holeState.isUnified ? .verified : .accent
        let resolvedMethodName = methodName ?? parsedSig.methodName
        let candidateParsed: ParsedGeckoSignature? = candidateComparison.map {
            GeckoTypeSignatureParser.parse($0.typeSignature)
        }

        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(leftRailColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                headerBar(
                    constraint: parsedSig.constraint,
                    orderLabel: showOrderBadge ? root.functionOrderLabel : nil,
                    orderTone: orderTone
                )

                HairlineDivider()

                VStack(alignment: .leading, spacing: 10) {
                    blueprintStage(
                        resolvedMethodName: resolvedMethodName,
                        chain: chain,
                        registry: registry
                    )

                    if let contextBlueprint {
                        enclosingContextStrip(contextBlueprint)
                    }

                    if let comparison = candidateComparison, let candParsed = candidateParsed {
                        candidateUnificationStrip(
                            comparison: comparison,
                            candidateParsed: candParsed
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(plateBackground)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    holeState.isUnified
                        ? palette.jade.opacity(0.45)
                        : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : (holeState.isUnified ? 1.0 : 0.5)
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary(parsed: parsedSig))
    }

    // MARK: - Subcomponents

    private func blueprintStage(
        resolvedMethodName: String?,
        chain: (arguments: [GeckoTypeNode], result: GeckoTypeNode),
        registry: GeckoTypeVarRegistry
    ) -> some View {
        GeckoCenteredFlowLayout(horizontalSpacing: 7, verticalSpacing: 9) {
            anchorPrefixView(resolvedMethodName: resolvedMethodName)
            curriedChainNodes(chain: chain, registry: registry)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(stageBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    holeState.isUnified
                        ? palette.jade.opacity(0.40)
                        : palette.hairline,
                    lineWidth: holeState.isUnified ? 1.0 : 0.5
                )
        )
    }

    @ViewBuilder
    private func anchorPrefixView(resolvedMethodName: String?) -> some View {
        switch holeState {
        case .none:
            if let name = resolvedMethodName, !name.isEmpty {
                methodAnchorChip(name)
                doubleColonSeparator
            }
        case .open(let placeholder):
            typedHoleSocketChip(
                isUnified: false,
                isMismatch: false,
                label: placeholder
            )
            doubleColonSeparator
        case .unified(let code):
            typedHoleSocketChip(
                isUnified: true,
                isMismatch: false,
                label: code
            )
            doubleColonSeparator
        case .mismatch(let placeholder, _):
            typedHoleSocketChip(
                isUnified: false,
                isMismatch: true,
                label: placeholder
            )
            doubleColonSeparator
        }
    }

    @ViewBuilder
    private func curriedChainNodes(
        chain: (arguments: [GeckoTypeNode], result: GeckoTypeNode),
        registry: GeckoTypeVarRegistry
    ) -> some View {
        if chain.arguments.isEmpty {
            GeckoTypeNodeView(
                node: chain.result,
                registry: registry,
                depth: 0,
                isInsideHigherOrderSlot: false
            )
        } else {
            ForEach(Array(chain.arguments.enumerated()), id: \.offset) { _, arg in
                GeckoTypeNodeView(
                    node: arg,
                    registry: registry,
                    depth: 0,
                    isInsideHigherOrderSlot: false
                )

                curriedArrowSeparator
            }

            GeckoTypeNodeView(
                node: chain.result,
                registry: registry,
                depth: 0,
                isInsideHigherOrderSlot: false
            )
        }
    }

    private func headerBar(
        constraint: String?,
        orderLabel: String?,
        orderTone: EditorialBadgeTone
    ) -> some View {
        let titleContent = HStack(spacing: 6) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: max(11, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(holeState.isUnified ? palette.jade : palette.secondaryInk)
                .accessibilityHidden(true)

            Text(title)
                .font(
                    EditorialFonts.scaled(
                        13,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            if let constraint, !constraint.isEmpty {
                Text("\(constraint) ⇒")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(palette.linen, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
            }
        }

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                titleContent
                Spacer(minLength: 8)
                if let orderLabel {
                    EditorialBadge(orderLabel, tone: orderTone)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                titleContent
                if let orderLabel {
                    EditorialBadge(orderLabel, tone: orderTone)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(palette.codeHeader.opacity(0.68))
    }

    private func methodAnchorChip(_ name: String) -> some View {
        Text(name)
            .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
            .foregroundStyle(palette.ink)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(palette.structuralRule, lineWidth: 0.75)
            )
    }

    private func typedHoleSocketChip(
        isUnified: Bool,
        isMismatch: Bool,
        label: String
    ) -> some View {
        let fg: Color = isUnified ? palette.jade : (isMismatch ? palette.vermilion : palette.tintedSelectionInk)
        let bg: Color = isUnified ? palette.jadeTint : (isMismatch ? palette.vermilionTint : palette.tintedSelectionFill)
        let iconName: String = isUnified
            ? "checkmark.circle.fill"
            : (isMismatch ? "exclamationmark.circle" : "square.dashed")
        let shape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        return HStack(spacing: 5) {
            Image(systemName: iconName)
                .font(.system(size: max(12, round(12.5 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(fg)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isUnified)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)

            Text(label)
                .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                .foregroundStyle(fg)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(shape.fill(bg))
        .overlay(
            ZStack {
                // Open dashed Signature Indigo / Rose socket while awaiting valid unification
                shape
                    .strokeBorder(
                        fg,
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4.5, 3.5])
                    )
                    .opacity(isUnified ? 0 : 1)

                // Solid closed Muted Sage socket once unified
                shape
                    .strokeBorder(palette.jade, lineWidth: 1.5)
                    .opacity(isUnified ? 1 : 0)
            }
        )
    }

    private var doubleColonSeparator: some View {
        Text("::")
            .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
            .foregroundStyle(palette.mutedInk)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityHidden(true)
    }

    private var curriedArrowSeparator: some View {
        Image(systemName: "arrow.right")
            .font(.system(size: max(10.5, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
            .foregroundStyle(palette.mutedInk)
            .accessibilityHidden(true)
    }

    private func enclosingContextStrip(_ context: GeckoContextBlueprint) -> some View {
        let ctxParsed = GeckoTypeSignatureParser.parse(context.typeSignature)
        let ctxChain = ctxParsed.root.curriedChain
        let ctxRegistry = GeckoTypeVarRegistry(variables: ctxParsed.root.distinctTypeVariables)

        return VStack(alignment: .leading, spacing: 7) {
            Text(context.typeclassName)
                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            GeckoCenteredFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                Text(context.methodName)
                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Text("::")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                if let constraint = ctxParsed.constraint {
                    Text("\(constraint) ⇒")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                compactChainNodes(chain: ctxChain, registry: ctxRegistry)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.canvas.opacity(palette.isDark ? 0.55 : 0.72), in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    private func candidateUnificationStrip(
        comparison: GeckoCandidateComparison,
        candidateParsed: ParsedGeckoSignature
    ) -> some View {
        let statusColor = comparison.isValid ? palette.jade : palette.vermilion
        let statusBg = comparison.isValid ? palette.jadeTint : palette.vermilionTint
        let candChain = candidateParsed.root.curriedChain
        let candRegistry = GeckoTypeVarRegistry(variables: candidateParsed.root.distinctTypeVariables)

        return GeckoCenteredFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            Image(systemName: comparison.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: max(12, round(12.5 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(statusColor)
                .symbolEffect(.bounce, value: comparison.isValid)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)

            Text(comparison.code)
                .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Text("::")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            if let constraint = candidateParsed.constraint {
                Text("\(constraint) ⇒")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            compactChainNodes(chain: candChain, registry: candRegistry)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(statusBg.opacity(0.65), in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(statusColor.opacity(0.32), lineWidth: 0.75)
        )
        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
    }

    @ViewBuilder
    private func compactChainNodes(
        chain: (arguments: [GeckoTypeNode], result: GeckoTypeNode),
        registry: GeckoTypeVarRegistry
    ) -> some View {
        if chain.arguments.isEmpty {
            GeckoTypeNodeView(
                node: chain.result,
                registry: registry,
                depth: 1,
                isInsideHigherOrderSlot: false
            )
        } else {
            ForEach(Array(chain.arguments.enumerated()), id: \.offset) { _, arg in
                GeckoTypeNodeView(
                    node: arg,
                    registry: registry,
                    depth: 1,
                    isInsideHigherOrderSlot: false
                )
                Image(systemName: "arrow.right")
                    .font(.system(size: max(9.5, round(10 * fontScale.scaleMultiplier)), weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)
            }
            GeckoTypeNodeView(
                node: chain.result,
                registry: registry,
                depth: 1,
                isInsideHigherOrderSlot: false
            )
        }
    }

    private func accessibilitySummary(parsed: ParsedGeckoSignature) -> String {
        let prefix = methodName ?? parsed.methodName ?? "类型空洞"
        let status: String = {
            switch holeState {
            case .none: return ""
            case .open: return "，待统一"
            case .unified(let code): return "，已由 \(code) 统一闭合"
            case .mismatch(_, let code): return "，候选 \(code) 未匹配"
            }
        }()
        return "\(title)，\(prefix) 的签名为 \(signature)，\(parsed.root.functionOrderLabel)\(status)"
    }
}

// MARK: - Recursive Visual Node Renderer (`GeckoTypeNodeView`)

private struct GeckoTypeNodeView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let node: GeckoTypeNode
    let registry: GeckoTypeVarRegistry
    let depth: Int
    let isInsideHigherOrderSlot: Bool

    private var glyphSize: CGFloat {
        max(6.5, round((depth > 0 ? 6.8 : 7.6) * fontScale.scaleMultiplier))
    }

    private var tokenFontSize: CGFloat {
        depth > 0 ? 12.0 : 13.0
    }

    var body: some View {
        if depth >= 10 {
            Text(node.compactSummary)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
        } else {
            nodeContent
        }
    }

    @ViewBuilder
    private var nodeContent: some View {
        switch node {
        case .typeVar(let name):
            typeVarChip(name: name)
        case .concrete(let name):
            concreteTypeChip(name: name)
        case .hole:
            typedHoleChip
        case .list(let element):
            architecturalCapsuleFrame(wrapperLabel: "[]", args: [element])
        case .container(let wrapper, let args):
            architecturalCapsuleFrame(wrapperLabel: wrapper, args: args)
        case .tuple(let elements):
            tupleFrame(elements: elements)
        case .function:
            higherOrderFunctionPlate(chain: node.curriedChain)
        }
    }

    private func typeVarChip(name: String) -> some View {
        HStack(spacing: 4.5) {
            GeckoVarGlyphView(
                kind: registry.glyph(for: name),
                size: glyphSize,
                color: palette.ink
            )
            Text(name)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, depth > 0 ? 7 : 8.5)
        .padding(.vertical, depth > 0 ? 3.5 : 4.5)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                .fill(palette.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                .strokeBorder(
                    palette.structuralRule.opacity(palette.isHighContrast ? 0.95 : 0.78),
                    lineWidth: palette.isHighContrast ? 1.0 : 0.65
                )
        )
    }

    private func concreteTypeChip(name: String) -> some View {
        Text(name)
            .font(EditorialFonts.scaledCode(tokenFontSize, weight: .medium, scale: fontScale))
            .foregroundStyle(palette.isHighContrast ? palette.ink : palette.secondaryInk)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, depth > 0 ? 7 : 8.5)
            .padding(.vertical, depth > 0 ? 3.5 : 4.5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
    }

    private var typedHoleChip: some View {
        HStack(spacing: 4) {
            Image(systemName: "square.dashed")
                .font(.system(size: max(10.5, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(palette.tintedSelectionInk)
                .accessibilityHidden(true)
            Text("_")
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.tintedSelectionInk)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                .fill(palette.tintedSelectionFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                .strokeBorder(
                    palette.tintedSelectionBorder,
                    style: StrokeStyle(lineWidth: 1.35, lineCap: .round, dash: [4, 3])
                )
        )
    }

    private func tupleFrame(elements: [GeckoTypeNode]) -> some View {
        HStack(spacing: 4) {
            Text("(")
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
            ForEach(Array(elements.enumerated()), id: \.offset) { idx, elem in
                if idx > 0 {
                    Text(",")
                        .font(EditorialFonts.scaledCode(tokenFontSize - 1, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
                GeckoTypeNodeView(
                    node: elem,
                    registry: registry,
                    depth: depth + 1,
                    isInsideHigherOrderSlot: isInsideHigherOrderSlot
                )
            }
            Text(")")
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(depth.isMultiple(of: 2) ? palette.folio : palette.canvas)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.structuralRule.opacity(0.70), lineWidth: 0.65)
        )
    }

    /// Recessed nested socket plate clearly denoting a higher-order function parameter `(a -> b)`.
    private func higherOrderFunctionPlate(
        chain: (arguments: [GeckoTypeNode], result: GeckoTypeNode)
    ) -> some View {
        HStack(spacing: 5) {
            Text("λ")
                .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.tintedSelectionInk)
                .padding(.horizontal, 4.5)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(palette.tintedSelectionFill)
                )
                .accessibilityHidden(true)

            ForEach(Array(chain.arguments.enumerated()), id: \.offset) { _, arg in
                GeckoTypeNodeView(
                    node: arg,
                    registry: registry,
                    depth: depth + 1,
                    isInsideHigherOrderSlot: true
                )
                Image(systemName: "arrow.right")
                    .font(.system(size: max(9, round(9.5 * fontScale.scaleMultiplier)), weight: .semibold))
                    .foregroundStyle(palette.tintedSelectionInk.opacity(0.85))
                    .accessibilityHidden(true)
            }

            GeckoTypeNodeView(
                node: chain.result,
                registry: registry,
                depth: depth + 1,
                isInsideHigherOrderSlot: true
            )
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.tintedSelectionFill.opacity(palette.isDark ? 0.55 : 0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    palette.tintedSelectionBorder,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.9
                )
        )
    }

    /// Crisp architectural capsule frame (`f [ ● a ]`, `m [ ◆ b ]`, `Maybe [ Int ]`, `[] [ ● a ]`)
    /// showing values and nested functions living inside a functorial/monadic context.
    private func architecturalCapsuleFrame(wrapperLabel: String, args: [GeckoTypeNode]) -> some View {
        let outerFill: Color = depth.isMultiple(of: 2) ? palette.folio : palette.canvas
        let chamberFill: Color = depth.isMultiple(of: 2) ? palette.canvas : palette.folio

        return HStack(spacing: 5.5) {
            Text(wrapperLabel)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 2)

            HStack(spacing: 4.5) {
                ForEach(Array(args.enumerated()), id: \.offset) { idx, arg in
                    if idx > 0 {
                        Text("·")
                            .font(EditorialFonts.scaledCode(11, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                    GeckoTypeNodeView(
                        node: arg,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: isInsideHigherOrderSlot
                    )
                }
            }
            .padding(.horizontal, 5.5)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(chamberFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(outerFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    palette.structuralRule.opacity(palette.isHighContrast ? 0.95 : 0.80),
                    lineWidth: palette.isHighContrast ? 1.1 : 0.75
                )
        )
    }
}
