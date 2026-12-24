import SwiftUI

// MARK: - Geometric Binding Glyphs (Alligator-Eggs Identity Markers — Zero Circular Bullseyes)

private struct ReductDiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else {
            return Path()
        }
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

private struct ReductTriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else {
            return Path()
        }
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct ReductHexagonShape: Shape {
    func path(in rect: CGRect) -> Path {
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else {
            return Path()
        }
        let cx = rect.midX
        let cy = rect.midY
        let r = min(rect.width, rect.height) * 0.5
        var p = Path()
        for i in 0..<6 {
            let angle = CGFloat(i) * (.pi / 3.0) - (.pi / 6.0)
            let pt = CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

internal struct ReductGlyphView: View {
    let glyph: ReductVarGlyph
    let color: Color
    let size: CGFloat

    var body: some View {
        Group {
            switch glyph {
            case .diamond:
                ReductDiamondShape().fill(color)
            case .square:
                RoundedRectangle(cornerRadius: 1.4, style: .continuous).fill(color)
            case .triangle:
                ReductTriangleShape().fill(color)
            case .hexagon:
                ReductHexagonShape().fill(color)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Reduct Visual Expression Renderer (`图形块` ⇄ `混合`)

private struct ReductVisualRenderContext {
    let fadingLevel: ReductFadingLevel
    let isFinalStep: Bool
    let canTapRedex: Bool
    let redexText: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onTapRedex: (() -> Void)?
    let onReportRedexCenter: ((CGPoint) -> Void)?

    var isHybrid: Bool {
        fadingLevel == .hybrid
    }

    var syntax: EditorialSyntaxPalette {
        ReductionSyntaxColors.resolved(isDark: palette.isDark)
    }

    var codeSize: CGFloat {
        switch fontScale {
        case .compact: return isHybrid ? 16.5 : 15.5
        case .standard: return isHybrid ? 18.0 : 17.0
        case .large: return isHybrid ? 20.5 : 19.5
        }
    }

    var microTagSize: CGFloat {
        fontScale.scaledCodePoints(10.5)
    }

    var glyphSize: CGFloat {
        let base: CGFloat = isHybrid ? 6.0 : 7.5
        return (base * fontScale.scaleMultiplier * 2.0).rounded() / 2.0
    }
}

internal struct ReductVisualExpressionView: View, Equatable {
    let rootNode: ReductVisualNode
    let fadingLevel: ReductFadingLevel
    let isFinalStep: Bool
    let canTapRedex: Bool
    let redexText: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onTapRedex: (() -> Void)?
    let onReportRedexCenter: ((CGPoint) -> Void)?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.rootNode == rhs.rootNode
            && lhs.fadingLevel == rhs.fadingLevel
            && lhs.isFinalStep == rhs.isFinalStep
            && lhs.canTapRedex == rhs.canTapRedex
            && lhs.redexText == rhs.redexText
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        ReductVisualChildSlot(
            node: rootNode,
            depth: 0,
            context: ReductVisualRenderContext(
                fadingLevel: fadingLevel,
                isFinalStep: isFinalStep,
                canTapRedex: canTapRedex,
                redexText: redexText,
                palette: palette,
                fontScale: fontScale,
                reduceMotion: reduceMotion,
                onTapRedex: onTapRedex,
                onReportRedexCenter: onReportRedexCenter
            )
        )
        .fixedSize()
    }
}

/// Fast non-recursive AST node dispatcher breaking SwiftUI's static `View.Body` generic type
/// cycle (`Body == AnyView` -> `Never`) AND routing each AST kind to its own tiny, flat leaf
/// `View` struct (eliminating monolithic 10-way `_ConditionalContent` type metadata overhead).
private struct ReductVisualChildSlot: View {
    private static let maxDepth: Int = 16

    let node: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: AnyView {
        if depth >= Self.maxDepth {
            return AnyView(
                Text(node.plainTextFallback)
                    .font(.system(size: context.codeSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(context.syntax.ink)
            )
        }
        switch node {
        case let .token(_, text, kind, boundGlyph):
            return AnyView(ReductTokenLeafView(text: text, kind: kind, boundGlyph: boundGlyph, context: context))

        case let .sequence(_, items):
            return AnyView(ReductSequenceNodeView(items: items, depth: depth, context: context))

        case let .letScope(_, binderDisplay, boundParams, rhs, body, bindingHeaderIsRedex, isThunkSuspended):
            return AnyView(
                ReductLetScopeNodeView(
                    binderDisplay: binderDisplay,
                    boundParams: boundParams,
                    rhs: rhs,
                    bodyNode: body,
                    bindingHeaderIsRedex: bindingHeaderIsRedex,
                    isThunkSuspended: isThunkSuspended,
                    depth: depth,
                    context: context
                )
            )

        case let .lambdaScope(_, params, body):
            return AnyView(ReductLambdaScopeNodeView(params: params, bodyNode: body, depth: depth, context: context))

        case let .thunkCapsule(_, inner):
            return AnyView(ReductThunkCapsuleNodeView(inner: inner, depth: depth, context: context))

        case let .doBlock(_, statements):
            return AnyView(ReductDoBlockNodeView(statements: statements, depth: depth, context: context))

        case let .listLiteral(_, elements, isRange, isComprehension):
            return AnyView(
                ReductListLiteralNodeView(
                    elements: elements,
                    isRange: isRange,
                    isComprehension: isComprehension,
                    depth: depth,
                    context: context
                )
            )

        case let .consChain(_, items):
            return AnyView(ReductConsChainNodeView(items: items, depth: depth, context: context))

        case let .group(_, children, isTuple, isOperatorSection):
            return AnyView(
                ReductGroupNodeView(
                    children: children,
                    isTuple: isTuple,
                    isOperatorSection: isOperatorSection,
                    depth: depth,
                    context: context
                )
            )

        case let .redex(_, inner, _):
            return AnyView(ReductRedexCapsuleNodeView(inner: inner, depth: depth, context: context))
        }
    }
}

/// Fast child renderer: leaf `.token` nodes render directly as concrete `ReductTokenLeafView`
/// with ZERO `AnyView` boxing; only nested compound containers cross `ReductVisualChildSlot`.
private struct ReductInlineChildView: View {
    let node: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        if case let .token(_, text, kind, boundGlyph) = node {
            ReductTokenLeafView(text: text, kind: kind, boundGlyph: boundGlyph, context: context)
        } else {
            ReductVisualChildSlot(node: node, depth: depth, context: context)
        }
    }
}

private struct ReductSequenceNodeView: View {
    let items: [ReductVisualNode]
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        HStack(alignment: .center, spacing: context.isHybrid ? 6 : 7) {
            ForEach(items) { item in
                ReductInlineChildView(node: item, depth: depth + 1, context: context)
            }
        }
        .fixedSize()
    }
}

private struct ReductLetScopeNodeView: View {
    let binderDisplay: String
    let boundParams: [ReductBoundParam]
    let rhs: ReductVisualNode
    let bodyNode: ReductVisualNode
    let bindingHeaderIsRedex: Bool
    let isThunkSuspended: Bool
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        let headerRow = HStack(alignment: .center, spacing: isHybrid ? 7 : 8) {
            Text("let")
                .font(.system(size: isHybrid ? codeSize : context.fontScale.scaledCodePoints(13.5), weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? syntax.keyword : palette.accent)

            if boundParams.count == 1, let param = boundParams.first, binderDisplay == param.name {
                ReductBoundVariableChipView(name: param.name, glyph: param.glyph, isDefinition: true, context: context)
            } else {
                HStack(spacing: 5) {
                    ForEach(boundParams) { param in
                        ReductGlyphView(glyph: param.glyph, color: palette.accent, size: context.glyphSize)
                    }
                    Text(binderDisplay)
                        .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accent)
                }
                .padding(.horizontal, isHybrid ? 4 : 7)
                .padding(.vertical, isHybrid ? 1.5 : 3)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(isHybrid ? Color.clear : palette.accentTint.opacity(0.75))
                )
            }

            Text("=")
                .font(.system(size: codeSize, weight: .medium, design: .monospaced))
                .foregroundStyle(syntax.operator)

            if isThunkSuspended && !isHybrid {
                ReductThunkCapsuleNodeView(inner: rhs, depth: depth + 1, context: context)
            } else {
                ReductInlineChildView(node: rhs, depth: depth + 1, context: context)
            }
        }

        VStack(alignment: .leading, spacing: isHybrid ? 8 : 11) {
            if bindingHeaderIsRedex {
                ReductTappableRedexWrapperView(context: context) {
                    headerRow
                }
            } else {
                headerRow
            }

            HStack(alignment: .center, spacing: isHybrid ? 8 : 9) {
                Text("in")
                    .font(.system(size: isHybrid ? codeSize : context.fontScale.scaledCodePoints(13), weight: .semibold, design: .monospaced))
                    .foregroundStyle(isHybrid ? syntax.keyword : palette.mutedInk)

                ReductInlineChildView(node: bodyNode, depth: depth + 1, context: context)
            }
            .padding(.leading, isHybrid ? 2 : 4)
        }
        .padding(.leading, isHybrid ? 10 : 14)
        .padding(.vertical, isHybrid ? 3 : 5)
        .overlay(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(palette.accent.opacity(isHybrid ? 0.38 : (palette.isDark ? 0.72 : 0.62)))
                .frame(width: isHybrid ? 1.5 : 2.25)
                .padding(.vertical, 2)
                .accessibilityHidden(true)
        }
        .fixedSize()
    }
}

private struct ReductLambdaScopeNodeView: View {
    let params: [ReductBoundParam]
    let bodyNode: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let codeSize = context.codeSize

        HStack(alignment: .center, spacing: isHybrid ? 7 : 9) {
            HStack(alignment: .center, spacing: 5) {
                Text(isHybrid ? "\\" : "λ")
                    .font(.system(size: isHybrid ? codeSize : context.fontScale.scaledCodePoints(15.5), weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.accent)

                ForEach(params) { param in
                    ReductBoundVariableChipView(name: param.name, glyph: param.glyph, isDefinition: true, context: context)
                }

                Text(isHybrid ? "->" : "→")
                    .font(.system(size: codeSize - 1, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, isHybrid ? 2 : 6)
            .padding(.vertical, isHybrid ? 1 : 3)
            .background {
                if !isHybrid {
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(palette.accentTint.opacity(palette.isDark ? 0.55 : 0.62))
                }
            }

            ReductInlineChildView(node: bodyNode, depth: depth + 1, context: context)
        }
        .padding(.leading, isHybrid ? 6 : 10)
        .padding(.vertical, isHybrid ? 2 : 3)
        .overlay(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(palette.accent.opacity(isHybrid ? 0.30 : 0.48))
                .frame(width: isHybrid ? 1.25 : 1.75)
                .padding(.vertical, 2)
                .accessibilityHidden(true)
        }
        .fixedSize()
    }
}

private struct ReductThunkCapsuleNodeView: View {
    let inner: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let microTagSize = context.microTagSize

        HStack(alignment: .center, spacing: 7) {
            HStack(spacing: 4) {
                Image(systemName: "hourglass")
                    .font(.system(size: max(9, microTagSize - 1), weight: .semibold))
                    .accessibilityHidden(true)
                Text("THUNK")
                    .font(.system(size: microTagSize, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(palette.vermilion)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.vermilionTint))
            .fixedSize()

            ReductInlineChildView(node: inner, depth: depth + 1, context: context)
                .fixedSize()
        }
        .fixedSize()
        .padding(.horizontal, isHybrid ? 8 : 10)
        .padding(.vertical, isHybrid ? 4.5 : 6)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isHybrid ? Color.clear : palette.vermilionTint.opacity(palette.isDark ? 0.48 : 0.40))
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    palette.vermilion.opacity(isHybrid ? 0.55 : 0.70),
                    style: StrokeStyle(lineWidth: isHybrid ? 0.8 : 1.0, dash: [4.5, 3.0])
                )
        )
    }
}

private struct ReductDoBlockNodeView: View {
    let statements: [ReductVisualNode]
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        HStack(alignment: .center, spacing: isHybrid ? 6 : 8) {
            Text("do")
                .font(.system(size: isHybrid ? codeSize : context.fontScale.scaledCodePoints(13.5), weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? syntax.keyword : palette.accent)

            if isHybrid {
                Text("{")
                    .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(syntax.comment)
            }

            HStack(alignment: .center, spacing: 6) {
                ForEach(Array(statements.enumerated()), id: \.element.id) { idx, stmt in
                    ReductInlineChildView(node: stmt, depth: depth + 1, context: context)
                    if idx < statements.count - 1 {
                        Text(";")
                            .font(.system(size: codeSize - 1, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.codeMuted)
                    }
                }
            }

            if isHybrid {
                Text("}")
                    .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(syntax.comment)
            }
        }
        .padding(.leading, isHybrid ? 4 : 10)
        .padding(.vertical, isHybrid ? 2 : 3)
        .overlay(alignment: .leading) {
            if !isHybrid {
                Capsule(style: .continuous)
                    .fill(palette.accent.opacity(0.45))
                    .frame(width: 1.75)
                    .padding(.vertical, 2)
                    .accessibilityHidden(true)
            }
        }
        .fixedSize()
    }
}

private struct ReductListLiteralNodeView: View {
    let elements: [ReductVisualNode]
    let isRange: Bool
    let isComprehension: Bool
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        HStack(alignment: .center, spacing: isHybrid ? 4 : 5) {
            Text("[")
                .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? syntax.comment : palette.mutedInk)

            if elements.isEmpty {
                Text(isHybrid ? "" : "∅")
                    .font(.system(size: context.fontScale.scaledCodePoints(12), weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.codeMuted)
            } else if isRange || isComprehension {
                ForEach(elements) { elem in
                    ReductInlineChildView(node: elem, depth: depth + 1, context: context)
                }
            } else {
                ForEach(Array(elements.enumerated()), id: \.element.id) { idx, elem in
                    ReductInlineChildView(node: elem, depth: depth + 1, context: context)
                    if idx < elements.count - 1 {
                        Text(isHybrid ? "," : "·")
                            .font(.system(size: codeSize - 1, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.codeMuted)
                    }
                }
            }

            Text("]")
                .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? syntax.comment : palette.mutedInk)
        }
        .padding(.horizontal, isHybrid ? 2 : 7)
        .padding(.vertical, isHybrid ? 1 : 3.5)
        .background {
            if !isHybrid {
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.linen.opacity(palette.isDark ? 0.55 : 0.65))
            }
        }
        .fixedSize()
    }
}

private struct ReductConsChainNodeView: View {
    let items: [ReductVisualNode]
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        HStack(alignment: .center, spacing: isHybrid ? 5 : 6) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                ReductInlineChildView(node: item, depth: depth + 1, context: context)
                if idx < items.count - 1 {
                    Text(":")
                        .font(.system(size: isHybrid ? context.codeSize : context.fontScale.scaledCodePoints(14), weight: .bold, design: .monospaced))
                        .foregroundStyle(context.syntax.operator)
                        .padding(.horizontal, isHybrid ? 1 : 2)
                }
            }
        }
        .fixedSize()
    }
}

private struct ReductGroupNodeView: View {
    let children: [ReductVisualNode]
    let isTuple: Bool
    let isOperatorSection: Bool
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        if isOperatorSection, let first = children.first {
            ReductInlineChildView(node: first, depth: depth + 1, context: context)
                .padding(.horizontal, isHybrid ? 2 : 6)
                .padding(.vertical, isHybrid ? 0 : 2.5)
                .background {
                    if !isHybrid {
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(palette.linen.opacity(palette.isDark ? 0.55 : 0.72))
                    }
                }
        } else {
            let useSoftWell = !isHybrid && depth < 2
            let showParens = isHybrid || isTuple || !useSoftWell

            HStack(alignment: .center, spacing: isHybrid ? 4 : 5) {
                if showParens {
                    Text("(")
                        .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                        .foregroundStyle(syntax.comment)
                }

                ForEach(Array(children.enumerated()), id: \.element.id) { idx, child in
                    ReductInlineChildView(node: child, depth: depth + 1, context: context)
                    if isTuple && idx < children.count - 1 {
                        Text(",")
                            .font(.system(size: codeSize - 1, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.codeMuted)
                    }
                }

                if showParens {
                    Text(")")
                        .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                        .foregroundStyle(syntax.comment)
                }
            }
            .padding(.horizontal, useSoftWell ? 8 : 2)
            .padding(.vertical, useSoftWell ? 4 : 1)
            .background {
                if useSoftWell {
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.linen.opacity(palette.isDark ? 0.45 : 0.62))
                }
            }
            .fixedSize()
        }
    }
}

private struct ReductRedexCapsuleNodeView: View {
    let inner: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        ReductTappableRedexWrapperView(context: context) {
            ReductInlineChildView(node: inner, depth: depth + 1, context: context)
        }
    }
}

private struct ReductTappableRedexWrapperView<Content: View>: View {
    let context: ReductVisualRenderContext
    let content: Content

    init(
        context: ReductVisualRenderContext,
        @ViewBuilder content: () -> Content
    ) {
        self.context = context
        self.content = content()
    }

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let isFinalStep = context.isFinalStep
        let canTapRedex = context.canTapRedex
        let microTagSize = context.microTagSize
        let accentColor = isFinalStep ? palette.jade : palette.vermilion
        let fillColor = isFinalStep
            ? palette.jadeTint
            : palette.vermilionTint.opacity(isHybrid ? (palette.isDark ? 0.80 : 0.72) : 1.0)

        let capsuleBody = VStack(alignment: .leading, spacing: isHybrid ? 4 : 6) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    ReductDiamondShape()
                        .fill(accentColor)
                        .frame(width: 5.5, height: 5.5)
                        .accessibilityHidden(true)

                    Text(isFinalStep ? "范式 NF" : "REDEX")
                        .font(.system(size: microTagSize, weight: .bold, design: .monospaced))
                        .foregroundStyle(accentColor)
                        .lineLimit(1)
                        .fixedSize()
                }
                .fixedSize()

                if canTapRedex {
                    HStack(spacing: 3.5) {
                        Image(systemName: "hand.tap")
                            .font(.system(size: max(9, microTagSize - 0.5), weight: .semibold))
                            .accessibilityHidden(true)
                        Text("轻点归约")
                            .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: context.fontScale))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(accentColor.opacity(palette.isDark ? 0.16 : 0.10)))
                    .fixedSize()
                }
            }

            content
                .fixedSize()
        }
        .fixedSize()
        .padding(.horizontal, isHybrid ? 11 : 13)
        .padding(.vertical, isHybrid ? 7.5 : 9.5)
        .background(
            RoundedRectangle(cornerRadius: isHybrid ? StudioRadius.sm : StudioRadius.md, style: .continuous)
                .fill(fillColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: isHybrid ? StudioRadius.sm : StudioRadius.md, style: .continuous)
                .strokeBorder(
                    accentColor.opacity(isHybrid ? 0.72 : 0.85),
                    lineWidth: palette.isHighContrast ? 1.65 : (isHybrid ? 1.15 : 1.35)
                )
        )

        if canTapRedex, let onTapRedex = context.onTapRedex {
            Button(action: onTapRedex) {
                capsuleBody
            }
            .buttonStyle(
                RedexTactileButtonStyle(
                    accentColor: accentColor,
                    cornerRadius: isHybrid ? StudioRadius.sm : StudioRadius.md,
                    pressedScale: 0.96
                )
            )
            .hoverEffect(.highlight)
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .named(ReductionChoreography.stageCoordinateSpace))
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: { center in
                context.onReportRedexCenter?(center)
            }
            .id("activeRedexAnchor")
            .accessibilityLabel("当前可归约红框：\(context.redexText)，轻点执行下一步归约")
        } else {
            capsuleBody
                .id("activeRedexAnchor")
        }
    }
}

private struct ReductBoundVariableChipView: View {
    let name: String
    let glyph: ReductVarGlyph
    let isDefinition: Bool
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette

        HStack(spacing: isHybrid ? 4 : 5) {
            ReductGlyphView(glyph: glyph, color: palette.accent, size: context.glyphSize)

            Text(name)
                .font(.system(size: context.codeSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? context.syntax.ink : palette.accent)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, isHybrid ? 4.5 : 6.5)
        .padding(.vertical, isHybrid ? 1.5 : 2.5)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                .fill(isHybrid ? palette.accentTint.opacity(0.38) : palette.accentTint.opacity(isDefinition ? 0.92 : 0.65))
        )
        .fixedSize()
    }
}

private struct ReductTokenLeafView: View {
    let text: String
    let kind: ReductTokenKind
    let boundGlyph: ReductVarGlyph?
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        if let glyph = boundGlyph {
            ReductBoundVariableChipView(name: text, glyph: glyph, isDefinition: false, context: context)
        } else {
            switch kind {
            case .keyword:
                Text(text)
                    .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isHybrid ? syntax.keyword : palette.accent)

            case .constructor:
                Text(text)
                    .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(syntax.typeName)
                    .padding(.horizontal, isHybrid ? 1 : 4)
                    .padding(.vertical, isHybrid ? 0 : 1.5)
                    .background {
                        if !isHybrid {
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(palette.linen.opacity(palette.isDark ? 0.50 : 0.65))
                        }
                    }

            case .literal:
                Text(text)
                    .font(.system(size: codeSize, weight: .medium, design: .monospaced))
                    .foregroundStyle(syntax.literal)

            case .operatorToken:
                Text(text)
                    .font(.system(size: codeSize, weight: .medium, design: .monospaced))
                    .foregroundStyle(syntax.operator)
                    .padding(.horizontal, isHybrid ? 1 : 2.5)

            case .comment:
                Text(text)
                    .font(EditorialFonts.scaledCodeCaption(context.fontScale))
                    .foregroundStyle(palette.codeMuted)

            case .ident:
                Text(text)
                    .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(syntax.ink)
            }
        }
    }
}

