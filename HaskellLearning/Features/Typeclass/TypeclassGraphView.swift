import SwiftUI

// MARK: - Typeclass Graph & Typed Holes View

/// Adaptive iPadOS workspace featuring:
/// 1. **类型类图谱 (Typeclassopedia Lattice — 17 Nodes)** — Zoomable & pannable `860×520` logical canvas
///    with 4 editorial cluster boxes, directed superclass & conceptual edges, animated ancestor/descendant
///    path pulses (respecting `accessibilityReduceMotion`), interactive node buttons, and a rich side Inspector.
/// 2. **Typed Holes (`_`) 类型推导实验台 (11 Challenges)** — Interactive Hindley-Milner unification
///    workbench with live candidate testing, GHC diagnostic output, step-by-step constraint timeline,
///    celebration feedback, and `:t` GHCi verification.
public struct TypeclassGraphView: View {
    private enum WorkspaceTab: String, CaseIterable, Identifiable {
        case lattice
        case typedHoles

        var id: String { rawValue }

        var title: String {
            switch self {
            case .lattice: return "类型类图谱"
            case .typedHoles: return "Typed Holes 推导台"
            }
        }

        var systemImage: String {
            switch self {
            case .lattice: return "point.3.connected.trianglepath.dotted"
            case .typedHoles: return "questionmark.square.dashed"
            }
        }
    }

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var activeTab: WorkspaceTab = .lattice

    // Graph canvas zoom/pan state (iPadOS 17.0+ MagnifyGesture + DragGesture)
    @State private var zoomScale: CGFloat = 1.0
    @GestureState private var liveMagnification: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @GestureState private var livePanOffset: CGSize = .zero
    @State private var isCompactInspectorExpanded: Bool = true

    // Typed Holes workbench state
    @State private var selectedHoleId: String? = nil
    @State private var selectedCandidateByHole: [String: String] = [:]
    @State private var solvedHoleIds: Set<String> = []
    @State private var revealedStepsCountByHole: [String: Int] = [:]

    private static let logicalWidth: CGFloat = 860
    private static let logicalHeight: CGFloat = 520

    public init() {}

    // MARK: - Derived Dataset Properties

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var nodesById: [String: TypeclassNode] {
        Dictionary(uniqueKeysWithValues: dataset.nodes.map { ($0.id, $0) })
    }

    private var clustersById: [String: TypeclassCluster] {
        Dictionary(uniqueKeysWithValues: dataset.clusters.map { ($0.id, $0) })
    }

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = nodesById[id] {
            return node
        }
        return nodesById["Monad"] ?? dataset.nodes.first
    }

    private var activeAncestors: Set<String> {
        guard let node = selectedNode else { return [] }
        var visited: Set<String> = []
        var queue: [String] = node.superclasses
        while let current = queue.popLast() {
            if visited.insert(current).inserted, let target = nodesById[current] {
                queue.append(contentsOf: target.superclasses)
            }
        }
        return visited
    }

    private var activeDescendants: Set<String> {
        guard let node = selectedNode else { return [] }
        var visited: Set<String> = []
        var queue: [String] = node.subclasses
        while let current = queue.popLast() {
            if visited.insert(current).inserted, let target = nodesById[current] {
                queue.append(contentsOf: target.subclasses)
            }
        }
        return visited
    }

    private var activeCompanions: Set<String> {
        guard let node = selectedNode else { return [] }
        return Set(node.companions ?? [])
    }

    private var activeHole: TypedHoleChallenge? {
        if let id = selectedHoleId,
           let matched = dataset.typedHoles.first(where: { $0.id == id }) {
            return matched
        }
        return dataset.typedHoles.first
    }

    private var effectiveZoom: CGFloat {
        min(max(zoomScale * liveMagnification, 0.75), 2.2)
    }

    private var effectivePan: CGSize {
        CGSize(
            width: panOffset.width + livePanOffset.width,
            height: panOffset.height + livePanOffset.height
        )
    }

    // MARK: - Body

    public var body: some View {
        VStack(spacing: 0) {
            workspaceHeaderBar
            HairlineDivider()

            Group {
                switch activeTab {
                case .lattice:
                    latticeWorkspace
                case .typedHoles:
                    typedHolesWorkspace
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.canvas.ignoresSafeArea())
        .onAppear {
            if store.selectedTypeclassId == nil {
                store.selectedTypeclassId = nodesById["Monad"]?.id ?? dataset.nodes.first?.id
            }
            if selectedHoleId == nil {
                selectedHoleId = dataset.typedHoles.first?.id
            }
        }
    }

    // MARK: - Top Header & Tab Switcher

    private var workspaceHeaderBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                headerIdentityBlock
                Spacer(minLength: 12)
                workspaceTabSwitcher
            }

            VStack(alignment: .leading, spacing: 12) {
                headerIdentityBlock
                workspaceTabSwitcher
            }
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
        .padding(.vertical, 14)
        .background(palette.folio)
    }

    private var headerIdentityBlock: some View {
        HStack(spacing: 12) {
            LottieAnimationView(
                name: "typeclass_constellation",
                loopMode: .loop,
                speed: 0.85,
                isPlaying: !reduceMotion,
                isDarkTheme: palette.isDark
            )
            .frame(width: 44, height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
            )
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("TYPECLASSOPEDIA & HINDLEY-MILNER LAB")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)

                Text(activeTab == .lattice ? "Haskell 核心类型类代数图谱" : "Typed Holes (`_`) 类型推导实验台")
                    .font(EditorialFonts.subheading)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)
            }
        }
    }

    private var workspaceTabSwitcher: some View {
        HStack(spacing: 6) {
            ForEach(WorkspaceTab.allCases) { tab in
                let isSelected = activeTab == tab
                let badgeCount = tab == .lattice ? dataset.nodes.count : dataset.typedHoles.count

                Button {
                    if reduceMotion {
                        activeTab = tab
                    } else {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            activeTab = tab
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage)
                            .font(.caption.weight(.semibold))
                        Text(tab.title)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(isSelected ? .semibold : .medium)
                        Text("\(badgeCount)")
                            .font(EditorialFonts.monoBadge)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color.white.opacity(0.22) : palette.linen)
                            )
                    }
                    .foregroundStyle(
                        isSelected
                            ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                            : palette.ink
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                            .fill(isSelected ? palette.accent : palette.canvas)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                            .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .frame(minHeight: 38)
                .hoverEffect(.highlight)
                .accessibilityLabel("\(tab.title)，共 \(badgeCount) 项")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            }
        }
    }

    // MARK: - Tab 1: Typeclassopedia Lattice

    @ViewBuilder
    private var latticeWorkspace: some View {
        if dataset.nodes.isEmpty {
            emptyGraphState
        } else if horizontalSizeClass == .regular {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    graphControlsBar
                    HairlineDivider()
                    interactiveGraphStage
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 1)

                ScrollView {
                    inspectorContent
                        .padding(18)
                }
                .frame(width: 360)
                .background(palette.folio.opacity(0.82))
            }
        } else {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 0) {
                        graphControlsBar
                        HairlineDivider()
                        interactiveGraphStage
                            .frame(height: 360)
                    }
                    .background(palette.folio, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )

                    compactInspectorCard
                }
                .padding(14)
            }
        }
    }

    private var graphControlsBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                graphLegendItems
                Spacer(minLength: 8)
                zoomControlCluster
            }

            VStack(alignment: .leading, spacing: 8) {
                zoomControlCluster
                graphLegendItems
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.folio.opacity(0.65))
    }

    private var graphLegendItems: some View {
        HStack(spacing: 12) {
            legendItem(color: palette.accent, dashed: false, label: "超类继承")
            legendItem(color: palette.warn, dashed: true, label: "概念关联")
            if let node = selectedNode {
                EditorialBadge("焦点：\(node.id)", tone: .accent)
            }
        }
    }

    private func legendItem(color: Color, dashed: Bool, label: String) -> some View {
        HStack(spacing: 5) {
            if dashed {
                HStack(spacing: 2) {
                    Capsule().fill(color).frame(width: 5, height: 2)
                    Capsule().fill(color).frame(width: 5, height: 2)
                    Capsule().fill(color).frame(width: 5, height: 2)
                }
                .accessibilityHidden(true)
            } else {
                Capsule()
                    .fill(color)
                    .frame(width: 18, height: 2.5)
                    .accessibilityHidden(true)
            }
            Text(label)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.secondaryInk)
        }
    }

    private var zoomControlCluster: some View {
        HStack(spacing: 6) {
            Button {
                adjustZoom(by: -0.2)
            } label: {
                Image(systemName: "minus.magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(zoomScale <= 0.76)
            .accessibilityLabel("缩小类型类图谱")

            Text("\(Int((effectiveZoom * 100).rounded()))%")
                .font(EditorialFonts.monoNumeral)
                .foregroundStyle(palette.secondaryInk)
                .frame(minWidth: 44)
                .accessibilityLabel("当前缩放比例 \(Int((effectiveZoom * 100).rounded()))%")

            Button {
                adjustZoom(by: 0.2)
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(zoomScale >= 2.19)
            .accessibilityLabel("放大类型类图谱")

            Button {
                resetGraphViewport()
            } label: {
                Label("重置视图", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("重置类型类图谱缩放与平移位置")
        }
    }

    private var interactiveGraphStage: some View {
        GeometryReader { geo in
            let availW = max(geo.size.width - 20, 200)
            let availH = max(geo.size.height - 20, 180)
            let baseScale = max(0.26, min(availW / Self.logicalWidth, availH / Self.logicalHeight))
            let stageWidth = Self.logicalWidth * baseScale
            let stageHeight = Self.logicalHeight * baseScale

            let magnificationGesture = MagnifyGesture()
                .updating($liveMagnification) { value, state, _ in
                    state = value.magnification
                }
                .onEnded { value in
                    zoomScale = min(max(zoomScale * value.magnification, 0.75), 2.2)
                }

            let dragGesture = DragGesture(minimumDistance: 8)
                .updating($livePanOffset) { value, state, _ in
                    state = value.translation
                }
                .onEnded { value in
                    let maxPanX = max(120, stageWidth * effectiveZoom * 0.55)
                    let maxPanY = max(100, stageHeight * effectiveZoom * 0.55)
                    let nextW = min(max(panOffset.width + value.translation.width, -maxPanX), maxPanX)
                    let nextH = min(max(panOffset.height + value.translation.height, -maxPanY), maxPanY)
                    panOffset = CGSize(width: nextW, height: nextH)
                }

            ZStack {
                // Subtle dot grid editorial background
                palette.canvas

                ZStack(alignment: .topLeading) {
                    // Layer 1: Cluster boxes, directed edges, arrowheads, and animated path pulse
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
                        let phase = reduceMotion
                            ? 0.5
                            : (timeline.date.timeIntervalSinceReferenceDate * 0.36).truncatingRemainder(dividingBy: 1.0)

                        Canvas { context, _ in
                            drawClusters(in: &context, scale: baseScale)
                            drawEdges(in: &context, scale: baseScale, pulsePhase: phase)
                        }
                    }
                    .frame(width: stageWidth, height: stageHeight)
                    .allowsHitTesting(false)

                    // Layer 2: Interactive SwiftUI Node Buttons
                    ForEach(dataset.nodes) { node in
                        graphNodeButton(node: node, baseScale: baseScale)
                            .position(
                                x: CGFloat(node.x) * baseScale,
                                y: CGFloat(node.y) * baseScale
                            )
                    }
                }
                .frame(width: stageWidth, height: stageHeight)
                .scaleEffect(effectiveZoom, anchor: .center)
                .offset(effectivePan)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(dragGesture)
            .simultaneousGesture(magnificationGesture)
            .onTapGesture(count: 2) {
                resetGraphViewport()
            }
        }
    }

    // MARK: - Canvas Drawing (Clusters, Directed Edges, Arrowheads & Pulses)

    private func drawClusters(in context: inout GraphicsContext, scale: CGFloat) {
        let clusterFill = palette.linen.opacity(palette.isDark ? 0.38 : 0.55)
        let clusterStroke = palette.structuralRule.opacity(palette.isHighContrast ? 0.72 : 0.50)

        for cluster in dataset.clusters {
            let rect = CGRect(
                x: CGFloat(cluster.x) * scale,
                y: CGFloat(cluster.y) * scale,
                width: CGFloat(cluster.width) * scale,
                height: CGFloat(cluster.height) * scale
            )
            let rounded = Path(roundedRect: rect, cornerRadius: max(6, 12 * scale))
            context.fill(rounded, with: .color(clusterFill))
            context.stroke(
                rounded,
                with: .color(clusterStroke),
                style: StrokeStyle(lineWidth: max(0.85, 1.1 * scale), dash: [5 * scale, 4 * scale])
            )

            // Editorial cluster header label
            let titleText = Text(cluster.labelZh)
                .font(.system(size: max(9, 10.5 * scale), weight: .semibold, design: .serif))
                .foregroundStyle(palette.secondaryInk)
            context.draw(
                titleText,
                at: CGPoint(x: rect.minX + 9 * scale, y: rect.minY + 13 * scale),
                anchor: .leading
            )

            let enText = Text(cluster.labelEn)
                .font(.system(size: max(7, 8.2 * scale), weight: .regular, design: .monospaced))
                .foregroundStyle(palette.mutedInk)
            context.draw(
                enText,
                at: CGPoint(x: rect.minX + 9 * scale, y: rect.minY + 25 * scale),
                anchor: .leading
            )
        }
    }

    private func drawEdges(in context: inout GraphicsContext, scale: CGFloat, pulsePhase: Double) {
        let selectedId = selectedNode?.id
        let chainNodes: Set<String> = {
            var set = activeAncestors.union(activeDescendants)
            if let selectedId { set.insert(selectedId) }
            return set
        }()

        for (edgeIdx, edge) in dataset.edges.enumerated() {
            let isSuperclass = edge.relation == "superclass"
            let isDirectLink = (edge.from == selectedId || edge.to == selectedId)
            let isInActiveChain = isSuperclass && chainNodes.contains(edge.from) && chainNodes.contains(edge.to)
            let isHighlighted = isDirectLink || isInActiveChain

            let segments = parsedSegments(for: edge)
            guard !segments.isEmpty else { continue }

            let path = SVGPathParser.buildPath(from: segments, scale: scale)

            let strokeColor: Color = {
                if isHighlighted {
                    return isSuperclass ? palette.accent : palette.warn
                }
                return isSuperclass
                    ? palette.structuralRule.opacity(palette.isHighContrast ? 0.72 : 0.55)
                    : palette.mutedInk.opacity(palette.isHighContrast ? 0.58 : 0.36)
            }()

            let lineWidth: CGFloat = isHighlighted ? max(1.7, 2.3 * scale) : max(1.0, 1.3 * scale)
            let strokeStyle: StrokeStyle = isSuperclass
                ? StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                : StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round, dash: [5 * scale, 4 * scale])

            context.stroke(path, with: .color(strokeColor), style: strokeStyle)

            // Arrowhead at end of curve
            if let (tip, tangent) = SVGPathParser.endPointAndTangent(from: segments, scale: scale) {
                let arrowPath = arrowheadPath(at: tip, direction: tangent, size: max(5.5, 7.5 * scale))
                context.fill(arrowPath, with: .color(strokeColor))
            }

            // Optional conceptual edge label
            if let label = edge.label, !label.isEmpty, let pos = edge.labelPos {
                let pt = CGPoint(x: CGFloat(pos.x) * scale, y: CGFloat(pos.y) * scale)
                let resolved = Text(label)
                    .font(.system(size: max(7.5, 9 * scale), weight: isHighlighted ? .semibold : .medium, design: .monospaced))
                    .foregroundStyle(isHighlighted ? strokeColor : palette.mutedInk)
                context.draw(resolved, at: pt, anchor: .center)
            }

            // Animated pulse dot along active ancestor / descendant edges
            if isHighlighted && !reduceMotion {
                let offset = Double(edgeIdx % 5) * 0.17
                let t = (pulsePhase + offset).truncatingRemainder(dividingBy: 1.0)
                if let dotPt = SVGPathParser.samplePoint(from: segments, at: t, scale: scale) {
                    let haloRadius = max(4.0, 5.8 * scale)
                    let coreRadius = max(2.2, 3.2 * scale)
                    let haloRect = CGRect(
                        x: dotPt.x - haloRadius,
                        y: dotPt.y - haloRadius,
                        width: haloRadius * 2,
                        height: haloRadius * 2
                    )
                    let coreRect = CGRect(
                        x: dotPt.x - coreRadius,
                        y: dotPt.y - coreRadius,
                        width: coreRadius * 2,
                        height: coreRadius * 2
                    )
                    context.fill(Path(ellipseIn: haloRect), with: .color(strokeColor.opacity(0.28)))
                    context.fill(Path(ellipseIn: coreRect), with: .color(strokeColor))
                }
            }
        }
    }

    private func parsedSegments(for edge: TypeclassEdge) -> [GraphCurveSegment] {
        if let rawPath = edge.path, !rawPath.isEmpty {
            let parsed = SVGPathParser.parse(rawPath)
            if !parsed.isEmpty {
                return parsed
            }
        }
        if let fromNode = nodesById[edge.from], let toNode = nodesById[edge.to] {
            return [.line(
                from: CGPoint(x: fromNode.x, y: fromNode.y),
                to: CGPoint(x: toNode.x, y: toNode.y)
            )]
        }
        return []
    }

    private func arrowheadPath(at tip: CGPoint, direction: CGVector, size: CGFloat) -> Path {
        let length = hypot(direction.dx, direction.dy)
        guard length > 0.001 else { return Path() }
        let ux = direction.dx / length
        let uy = direction.dy / length
        let px = -uy
        let py = ux

        let base = CGPoint(x: tip.x - ux * size, y: tip.y - uy * size)
        let left = CGPoint(x: base.x + px * size * 0.46, y: base.y + py * size * 0.46)
        let right = CGPoint(x: base.x - px * size * 0.46, y: base.y - py * size * 0.46)

        var path = Path()
        path.move(to: tip)
        path.addLine(to: left)
        path.addLine(to: right)
        path.closeSubpath()
        return path
    }

    // MARK: - Interactive SwiftUI Node Button

    private func graphNodeButton(node: TypeclassNode, baseScale: CGFloat) -> some View {
        let isSelected = selectedNode?.id == node.id
        let isAncestor = activeAncestors.contains(node.id)
        let isDescendant = activeDescendants.contains(node.id)
        let isCompanion = activeCompanions.contains(node.id)
        let isRelated = isSelected || isAncestor || isDescendant || isCompanion

        let nodeWidth = max(72, 110 * baseScale)
        let nodeHeight = max(30, 42 * baseScale)

        let bgColor: Color = {
            if isSelected { return palette.accent }
            if isAncestor { return palette.accentTint }
            if isDescendant { return palette.verifiedTint }
            if isCompanion { return palette.warnTint }
            return palette.folio
        }()

        let fgColor: Color = {
            if isSelected { return palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8") }
            return palette.ink
        }()

        let borderColor: Color = {
            if isSelected { return palette.accentDeep }
            if isAncestor { return palette.accent }
            if isDescendant { return palette.verified }
            if isCompanion { return palette.warn }
            return palette.structuralRule
        }()

        let relationText: String = {
            if isSelected { return "当前选中节点" }
            if isAncestor { return "\(selectedNode?.id ?? "") 的超类" }
            if isDescendant { return "\(selectedNode?.id ?? "") 的子类" }
            if isCompanion { return "\(selectedNode?.id ?? "") 的概念关联" }
            return "未高亮"
        }()

        return Button {
            selectNode(node.id)
        } label: {
            VStack(spacing: max(1, 2 * baseScale)) {
                Text(node.id)
                    .font(.system(size: max(9.5, 12.2 * baseScale), weight: isSelected ? .bold : .semibold, design: .monospaced))
                    .foregroundStyle(fgColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(node.kindShort)
                    .font(.system(size: max(7.0, 8.6 * baseScale), weight: .regular, design: .monospaced))
                    .foregroundStyle(isSelected ? fgColor.opacity(0.84) : palette.mutedInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, max(4, 7 * baseScale))
            .frame(width: nodeWidth, height: nodeHeight)
            .background(
                RoundedRectangle(cornerRadius: max(6, 9 * baseScale), style: .continuous)
                    .fill(bgColor)
                    .shadow(
                        color: isSelected ? palette.accent.opacity(0.28) : Color.black.opacity(palette.isDark ? 0.25 : 0.06),
                        radius: isSelected ? 8 : 3,
                        y: isSelected ? 2 : 1
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: max(6, 9 * baseScale), style: .continuous)
                    .strokeBorder(
                        borderColor,
                        lineWidth: isSelected ? max(1.8, 2.2 * baseScale) : (isRelated ? 1.4 : 1.0)
                    )
            )
            .overlay(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: max(8, 12 * baseScale), style: .continuous)
                            .strokeBorder(palette.accent.opacity(0.38), lineWidth: max(2.0, 3.0 * baseScale))
                            .padding(-max(3, 4 * baseScale))
                    }
                }
            )
            .opacity(selectedNode == nil || isRelated ? 1.0 : 0.72)
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .accessibilityLabel("\(node.id)，种类 \(node.kind)，所属分组 \(clustersById[node.cluster]?.labelZh ?? node.cluster)")
        .accessibilityValue(relationText)
        .accessibilityHint("轻点查看 \(node.id) 的代数定律、最小定义与常见实例")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }

    // MARK: - Side / Expandable Inspector Panel

    private var compactInspectorCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if reduceMotion {
                    isCompactInspectorExpanded.toggle()
                } else {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isCompactInspectorExpanded.toggle()
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isCompactInspectorExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)

                    Text(selectedNode.map { "\($0.id) 详情检查器" } ?? "类型类检查器")
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(palette.ink)

                    Spacer()

                    if let node = selectedNode {
                        EditorialBadge(node.kindShort, tone: .accent)
                    }
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(isCompactInspectorExpanded ? "收起类型类详情面板" : "展开类型类详情面板")

            if isCompactInspectorExpanded {
                HairlineDivider()
                inspectorContent
                    .padding(16)
            }
        }
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var inspectorContent: some View {
        if let node = selectedNode {
            VStack(alignment: .leading, spacing: 16) {
                // Header: Name + Kind + Module
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(node.id)
                            .font(EditorialFonts.chapterTitle)
                            .foregroundStyle(palette.ink)

                        Spacer(minLength: 4)

                        EditorialBadge(node.kind, tone: .accent)
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "shippingbox")
                            .font(.caption2)
                            .foregroundStyle(palette.mutedInk)
                        Text(node.module)
                            .font(EditorialFonts.codeCaption)
                            .foregroundStyle(palette.secondaryInk)
                    }

                    Text(node.intuition)
                        .font(EditorialFonts.bodyProse)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Superclasses / Subclasses / Companions quick jump chips
                if !node.superclasses.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
                    VStack(alignment: .leading, spacing: 8) {
                        if !node.superclasses.isEmpty {
                            relationChipRow(title: "超类", ids: node.superclasses, tone: .accent)
                        }
                        if !node.subclasses.isEmpty {
                            relationChipRow(title: "子类", ids: node.subclasses, tone: .verified)
                        }
                        if let companions = node.companions, !companions.isEmpty {
                            relationChipRow(title: "关联", ids: companions, tone: .warn)
                        }
                    }
                    .padding(12)
                    .background(palette.canvas.opacity(palette.isDark ? 0.5 : 0.75), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )
                }

                // Minimal Definition Code Plate
                CodePlateView(
                    title: "最小完整定义 (MINIMAL)",
                    code: node.minimalDefinition,
                    languageLabel: "Pragma"
                )

                // Core Signature Code Plate
                CodePlateView(
                    title: "核心类定义",
                    code: node.coreSignature,
                    languageLabel: "Haskell",
                    onCheckType: { _ in
                        store.openInGhci(code: node.id, command: .info, autoRun: true)
                    }
                )

                // Quick Actions: GHCi Example, Chapter, Hackage
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        store.openInGhci(code: node.ghciExample, command: .eval, autoRun: true)
                    } label: {
                        Label("在 GHCi 运行示例", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    .accessibilityLabel("在 GHCi 中运行 \(node.id) 示例代码")

                    HStack(spacing: 8) {
                        Button {
                            store.jumpToChapter(node.chapterId)
                        } label: {
                            Label("跳至相关章节", systemImage: "book.closed")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                        .accessibilityLabel("跳转至\(node.chapterLabel)")

                        Button {
                            store.jumpToHackage(query: node.id)
                        } label: {
                            Label("在 Hackage 速查", systemImage: "books.vertical")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                        .accessibilityLabel("在 Hackage 中检索 \(node.id)")
                    }

                    Text(node.chapterLabel)
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.mutedInk)
                }

                HairlineDivider()

                // Algebraic Laws
                if !node.laws.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("代数定律（Laws）")
                            .font(EditorialFonts.cardTitle)
                            .foregroundStyle(palette.ink)

                        ForEach(node.laws) { law in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(law.name)
                                    .font(EditorialFonts.captionProse)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.accent)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(law.equation)
                                        .font(EditorialFonts.codeCaption)
                                        .foregroundStyle(palette.codeInk)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                                Text(law.explanation)
                                    .font(EditorialFonts.footnote)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineSpacing(3)
                            }
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.canvas.opacity(palette.isDark ? 0.45 : 0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                        }
                    }
                }

                // Instances
                if !node.instances.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("经典实例（Instances）")
                            .font(EditorialFonts.cardTitle)
                            .foregroundStyle(palette.ink)

                        ForEach(node.instances) { inst in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(inst.typeName)
                                    .font(EditorialFonts.codeCaption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.ink)

                                Text(inst.behavior)
                                    .font(EditorialFonts.footnote)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineSpacing(3)

                                if let example = inst.example, !example.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        Text(example)
                                            .font(EditorialFonts.codeCaption)
                                            .foregroundStyle(palette.accent)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    .padding(.top, 2)
                                }
                            }
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.linen.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                        }
                    }
                }
            }
        } else {
            VStack(spacing: 14) {
                LottieAnimationView(
                    name: "typeclass_constellation",
                    loopMode: .loop,
                    speed: 0.9,
                    isPlaying: !reduceMotion,
                    isDarkTheme: palette.isDark
                )
                .frame(width: 140, height: 100)
                .accessibilityHidden(true)

                Text("轻点左侧任一类型类节点")
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(palette.ink)

                Text("查看超类约束链、最小完整定义、代数定律、典型实例以及可运行 GHCi 演示。")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
        }
    }

    private func relationChipRow(title: String, ids: [String], tone: EditorialBadgeTone) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(title)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)
                .frame(width: 34, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ids, id: \.self) { targetId in
                        Button {
                            selectNode(targetId)
                        } label: {
                            EditorialBadge(targetId, tone: tone)
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("切换焦点至\(title)节点 \(targetId)")
                    }
                }
            }
        }
    }

    private var emptyGraphState: some View {
        VStack(spacing: 14) {
            LottieAnimationView(
                name: "typeclass_constellation",
                loopMode: .loop,
                speed: 0.9,
                isPlaying: !reduceMotion,
                isDarkTheme: palette.isDark
            )
            .frame(width: 180, height: 120)
            .accessibilityHidden(true)

            Text("正在加载 Typeclassopedia 代数星图")
                .font(EditorialFonts.subheading)
                .foregroundStyle(palette.ink)
            Text("17 个核心类型类节点与 11 道 Typed Holes 类型推导挑战即将就绪。")
                .font(EditorialFonts.captionProse)
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    // MARK: - Tab 2: Typed Holes (`_`) Inference Workbench

    private var typedHolesWorkspace: some View {
        VStack(spacing: 0) {
            if dataset.typedHoles.isEmpty {
                emptyGraphState
            } else {
                holeSelectorStrip
                HairlineDivider()

                ScrollView {
                    if let hole = activeHole {
                        typedHoleDetailView(hole: hole)
                            .frame(maxWidth: 1040, alignment: .leading)
                            .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
                            .padding(.vertical, 22)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
        }
    }

    private var holeSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(dataset.typedHoles.enumerated()), id: \.element.id) { idx, hole in
                    let isSelected = activeHole?.id == hole.id
                    let isSolved = solvedHoleIds.contains(hole.id)

                    Button {
                        selectHole(hole.id)
                    } label: {
                        HStack(spacing: 6) {
                            Text(String(format: "%02d", idx + 1))
                                .font(EditorialFonts.monoBadge)

                            Text(hole.title)
                                .font(EditorialFonts.captionProse)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .lineLimit(1)

                            if isSolved {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption2)
                                    .foregroundStyle(
                                        isSelected
                                            ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                                            : palette.verified
                                    )
                            }
                        }
                        .foregroundStyle(
                            isSelected
                                ? (palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                                : palette.ink
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(isSelected ? palette.accent : palette.folio)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? palette.accent : (isSolved ? palette.verified.opacity(0.55) : palette.hairline),
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 38)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("空洞挑战 \(idx + 1)：\(hole.title)\(isSolved ? "，已验证通过" : "")")
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
                }
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
            .padding(.vertical, 10)
        }
        .background(palette.folio.opacity(0.85))
    }

    private func typedHoleDetailView(hole: TypedHoleChallenge) -> some View {
        let selectedCandidateId = selectedCandidateByHole[hole.id]
        let selectedCandidate = hole.candidates.first(where: { $0.id == selectedCandidateId })

        return VStack(alignment: .leading, spacing: 20) {
            // Header row
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    holeHeaderTitle(hole: hole)
                    Spacer(minLength: 8)
                    holeQuickButtons(hole: hole)
                }

                VStack(alignment: .leading, spacing: 10) {
                    holeHeaderTitle(hole: hole)
                    holeQuickButtons(hole: hole)
                }
            }

            // Highlighted Expression Plate (`exprBefore` + accented `_` + `exprAfter`)
            holeExpressionPlate(hole: hole, selectedCandidate: selectedCandidate)

            // Adaptive 2-column (Regular) or stacked (Compact) Workbench
            if horizontalSizeClass == .regular {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 16) {
                        candidateSelectorSection(hole: hole, selectedCandidate: selectedCandidate)
                        if let candidate = selectedCandidate {
                            candidateEvaluationCard(hole: hole, candidate: candidate)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 16) {
                        ghcDiagnosticBox(hole: hole)
                        unificationTimelineSection(hole: hole)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                candidateSelectorSection(hole: hole, selectedCandidate: selectedCandidate)
                if let candidate = selectedCandidate {
                    candidateEvaluationCard(hole: hole, candidate: candidate)
                }
                ghcDiagnosticBox(hole: hole)
                unificationTimelineSection(hole: hole)
            }
        }
    }

    private func holeHeaderTitle(hole: TypedHoleChallenge) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                EditorialBadge(hole.conceptTag, tone: .accent, systemImage: "questionmark.square.dashed")
                EditorialBadge("_ :: \(hole.inferredHoleType)", tone: .neutral)
            }

            Text(hole.title)
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)
        }
    }

    private func holeQuickButtons(hole: TypedHoleChallenge) -> some View {
        HStack(spacing: 8) {
            if let relatedTC = hole.relatedTypeclass, nodesById[relatedTC] != nil {
                Button {
                    store.selectedTypeclassId = relatedTC
                    activeTab = .lattice
                } label: {
                    Label("查看 \(relatedTC) 图谱", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
            }

            Button {
                let query = strippedTypeCommand(hole.defaultGhciTypeQuery)
                store.openInGhci(code: query, command: .type, autoRun: true)
            } label: {
                Label(":t GHCi 验证", systemImage: "terminal")
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
            .accessibilityLabel("在 GHCi 中查询空洞表达式类型")
        }
    }

    private func holeExpressionPlate(hole: TypedHoleChallenge, selectedCandidate: TypedHoleCandidate?) -> some View {
        let holeText = selectedCandidate?.code ?? hole.holeDisplay
        let holeAccent: Color = {
            guard let candidate = selectedCandidate else { return Color(hex: "#DF8A5D") }
            return candidate.isValid ? palette.verified : palette.fault
        }()
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(holeAccent)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)

                    Text(selectedCandidate == nil ? "TYPED HOLE EXPRESSION" : (selectedCandidate?.isValid == true ? "UNIFIED EXPRESSION" : "TYPE MISMATCH"))
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(holeAccent)
                }

                Spacer()

                if selectedCandidate != nil {
                    Button {
                        selectedCandidateByHole.removeValue(forKey: hole.id)
                    } label: {
                        Label("恢复 _ 空洞", systemImage: "arrow.counterclockwise")
                            .font(EditorialFonts.codeCaption)
                            .foregroundStyle(palette.codeMuted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("重置表达式为空洞占位符")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.035))

            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 1)

            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .center, spacing: 0) {
                    if !hole.exprBefore.isEmpty {
                        Text(hole.exprBefore)
                            .font(.system(.title3, design: .monospaced))
                            .foregroundStyle(palette.codeInk)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Text(holeText)
                        .font(.system(.title3, design: .monospaced).weight(.bold))
                        .foregroundStyle(Color(hex: "#FCFBF8"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(holeAccent.opacity(0.28))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(holeAccent, lineWidth: 1.75)
                        )
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 3)

                    if !hole.exprAfter.isEmpty {
                        Text(hole.exprAfter)
                            .font(.system(.title3, design: .monospaced))
                            .foregroundStyle(palette.codeInk)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(holeAccent.opacity(0.55), lineWidth: 1.25)
        )
        .draggable(filledExpression)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
    }

    private func candidateSelectorSection(hole: TypedHoleChallenge, selectedCandidate: TypedHoleCandidate?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "TEST CANDIDATE TERMS",
                title: "点击候选表达式填入 `_` 检验类型统一",
                subtitle: "每个候选项都将触发即时类型校验：合法项展示求值结果，非法项展示真实 GHC 报错。"
            )

            VStack(alignment: .leading, spacing: 10) {
                ForEach(hole.candidates) { candidate in
                    let isChosen = selectedCandidate?.id == candidate.id

                    let tintColor: Color = {
                        guard isChosen else { return palette.folio }
                        return candidate.isValid ? palette.verifiedTint : palette.faultTint
                    }()

                    let borderColor: Color = {
                        guard isChosen else { return palette.hairline }
                        return candidate.isValid ? palette.verified : palette.fault
                    }()

                    Button {
                        testCandidate(candidate, for: hole)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(systemName: isChosen ? (candidate.isValid ? "checkmark.circle.fill" : "xmark.octagon.fill") : "circle")
                                .font(.title3)
                                .foregroundStyle(isChosen ? (candidate.isValid ? palette.verified : palette.fault) : palette.mutedInk)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(candidate.code)
                                    .font(EditorialFonts.codeBody)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.ink)
                                    .multilineTextAlignment(.leading)

                                Text(":: \(candidate.typeSignature)")
                                    .font(EditorialFonts.codeCaption)
                                    .foregroundStyle(palette.secondaryInk)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            if isChosen {
                                EditorialBadge(
                                    candidate.isValid ? "类型匹配" : "类型冲突",
                                    tone: candidate.isValid ? .verified : .fault
                                )
                            } else {
                                Text("测试")
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(palette.accentTint, in: Capsule())
                            }
                        }
                        .padding(14)
                        .background(tintColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(borderColor, lineWidth: isChosen ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("候选表达式 \(candidate.code)，类型 \(candidate.typeSignature)")
                    .accessibilityValue(isChosen ? (candidate.isValid ? "已验证通过" : "类型不匹配") : "未测试")
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : [.isButton])
                }
            }
        }
        .padding(16)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private func candidateEvaluationCard(hole: TypedHoleChallenge, candidate: TypedHoleCandidate) -> some View {
        let accent = candidate.isValid ? palette.verified : palette.fault
        let tint = candidate.isValid ? palette.verifiedTint : palette.faultTint

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: candidate.isValid ? "checkmark.seal.fill" : "exclamationmark.octagon.fill")
                    .font(.headline)
                    .foregroundStyle(accent)

                Text(candidate.isValid ? "Hindley-Milner 类型统一成功" : "GHC 类型检查拒绝此候选项")
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(accent)

                Spacer()
            }

            if candidate.isValid, let evalResult = candidate.evalResult, !evalResult.isEmpty {
                HStack(spacing: 8) {
                    Text("求值结果")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.verified)
                    Text(evalResult)
                        .font(EditorialFonts.codeBody)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.folio, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.verified.opacity(0.4), lineWidth: 1)
                )
            }

            if !candidate.isValid, let ghcError = candidate.ghcError, !ghcError.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(ghcError)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(Color(hex: "#F19595"))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.fault.opacity(0.6), lineWidth: 1)
                )
            }

            Text(candidate.explanation)
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.ink)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button {
                    let isTypeCmd = candidate.ghciCode.trimmingCharacters(in: .whitespaces).hasPrefix(":t")
                    if isTypeCmd {
                        store.openInGhci(code: strippedTypeCommand(candidate.ghciCode), command: .type, autoRun: true)
                    } else {
                        store.openInGhci(code: candidate.ghciCode, command: .eval, autoRun: true)
                    }
                } label: {
                    Label("在 GHCi 实测此候选项", systemImage: "play.fill")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: accent))
                .accessibilityLabel("在 GHCi 中运行 \(candidate.ghciCode)")

                Spacer()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(accent.opacity(0.55), lineWidth: 1.25)
        )
    }

    private func ghcDiagnosticBox(hole: TypedHoleChallenge) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "terminal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.codeAccent)
                Text("GHC Typed Hole 编译器诊断输出")
                    .font(EditorialFonts.codeCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.codeInk)
                Spacer()
                Text("GHC 9.10")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.codeMuted)
            }

            ScrollView(.horizontal, showsIndicators: true) {
                Text(hole.ghcHoleDiagnostic)
                    .font(EditorialFonts.codeCaption)
                    .foregroundStyle(palette.codeInk.opacity(0.92))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .lineSpacing(4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.structuralRule, lineWidth: 1)
        )
    }

    private func unificationTimelineSection(hole: TypedHoleChallenge) -> some View {
        let total = hole.unificationSteps.count
        let revealedCount = revealedStepsCountByHole[hole.id] ?? total

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "UNIFICATION DERIVATION",
                title: "逐步类型统一推导（\(revealedCount) / \(total)）",
                subtitle: "观察 Hindley-Milner 如何从外层上下文与函数签名收窄空洞类型。"
            ) {
                HStack(spacing: 6) {
                    if revealedCount < total {
                        Button {
                            revealedStepsCountByHole[hole.id] = min(revealedCount + 1, total)
                        } label: {
                            Label("下一步", systemImage: "plus.circle")
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    }

                    Button {
                        revealedStepsCountByHole[hole.id] = (revealedCount == total && total > 1) ? 1 : total
                    } label: {
                        Text(revealedCount == total ? "单步演练" : "显示全部")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(hole.unificationSteps.prefix(revealedCount).enumerated()), id: \.element.id) { idx, step in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 4) {
                            Text("\(step.step)")
                                .font(EditorialFonts.monoNumeral)
                                .fontWeight(.bold)
                                .foregroundStyle(palette.isDark ? Color(hex: "#0F1115") : Color(hex: "#FCFBF8"))
                                .frame(width: 24, height: 24)
                                .background(palette.accent, in: Circle())

                            if idx < revealedCount - 1 {
                                Rectangle()
                                    .fill(palette.accent.opacity(0.32))
                                    .frame(width: 2)
                                    .frame(minHeight: 28)
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                EditorialBadge(step.source, tone: .accent)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(step.constraint)
                                        .font(EditorialFonts.codeCaption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.ink)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }

                            Text(step.detail)
                                .font(EditorialFonts.captionProse)
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.canvas.opacity(palette.isDark ? 0.5 : 0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                        )
                    }
                }
            }
        }
        .padding(16)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    // MARK: - Actions

    private func selectNode(_ id: String) {
        guard nodesById[id] != nil else { return }
        if reduceMotion {
            store.selectedTypeclassId = id
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                store.selectedTypeclassId = id
            }
        }
    }

    private func selectHole(_ id: String) {
        if reduceMotion {
            selectedHoleId = id
        } else {
            withAnimation(.easeInOut(duration: 0.18)) {
                selectedHoleId = id
            }
        }
    }

    private func testCandidate(_ candidate: TypedHoleCandidate, for hole: TypedHoleChallenge) {
        if reduceMotion {
            selectedCandidateByHole[hole.id] = candidate.id
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                selectedCandidateByHole[hole.id] = candidate.id
            }
        }

        if candidate.isValid {
            let newlySolved = solvedHoleIds.insert(hole.id).inserted
            if newlySolved {
                store.triggerCelebration("Typed Hole 验证通过：\(candidate.code) :: \(hole.inferredHoleType)")
            }
        }
    }

    private func adjustZoom(by delta: CGFloat) {
        let next = min(max(zoomScale + delta, 0.75), 2.2)
        if reduceMotion {
            zoomScale = next
        } else {
            withAnimation(.easeOut(duration: 0.18)) {
                zoomScale = next
            }
        }
    }

    private func resetGraphViewport() {
        if reduceMotion {
            zoomScale = 1.0
            panOffset = .zero
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                zoomScale = 1.0
                panOffset = .zero
            }
        }
    }

    private func strippedTypeCommand(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(":type ") {
            return String(trimmed.dropFirst(6)).trimmingCharacters(in: .whitespaces)
        }
        if trimmed.hasPrefix(":t ") {
            return String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        }
        return trimmed
    }
}

// MARK: - Lightweight SVG Path Parser & Bezier Evaluator

private enum GraphCurveSegment {
    case line(from: CGPoint, to: CGPoint)
    case quad(from: CGPoint, control: CGPoint, to: CGPoint)
    case cubic(from: CGPoint, c1: CGPoint, c2: CGPoint, to: CGPoint)

    var approxLength: CGFloat {
        switch self {
        case let .line(a, b):
            return hypot(b.x - a.x, b.y - a.y)
        case let .quad(a, c, b):
            return 0.5 * (hypot(c.x - a.x, c.y - a.y) + hypot(b.x - c.x, b.y - c.y) + hypot(b.x - a.x, b.y - a.y))
        case let .cubic(a, c1, c2, b):
            return 0.5 * (hypot(c1.x - a.x, c1.y - a.y) + hypot(c2.x - c1.x, c2.y - c1.y) + hypot(b.x - c2.x, b.y - c2.y) + hypot(b.x - a.x, b.y - a.y))
        }
    }

    func point(at t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        switch self {
        case let .line(a, b):
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        case let .quad(a, c, b):
            let x = u * u * a.x + 2 * u * t * c.x + t * t * b.x
            let y = u * u * a.y + 2 * u * t * c.y + t * t * b.y
            return CGPoint(x: x, y: y)
        case let .cubic(a, c1, c2, b):
            let x = u * u * u * a.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * b.x
            let y = u * u * u * a.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * b.y
            return CGPoint(x: x, y: y)
        }
    }

    var endPoint: CGPoint {
        switch self {
        case let .line(_, b), let .quad(_, _, b), let .cubic(_, _, _, b):
            return b
        }
    }

    var endTangent: CGVector {
        switch self {
        case let .line(a, b):
            return CGVector(dx: b.x - a.x, dy: b.y - a.y)
        case let .quad(_, c, b):
            return CGVector(dx: b.x - c.x, dy: b.y - c.y)
        case let .cubic(_, _, c2, b):
            return CGVector(dx: b.x - c2.x, dy: b.y - c2.y)
        }
    }
}

private enum SVGPathParser {
    /// Parses standard absolute `M`, `L`, `Q`, `C` SVG path commands from `typeclass_graph.json`.
    static func parse(_ pathString: String) -> [GraphCurveSegment] {
        let tokens = tokenize(pathString)
        var segments: [GraphCurveSegment] = []
        var cursor = CGPoint.zero
        var index = 0
        var activeCommand: String = ""

        func nextDouble() -> CGFloat? {
            guard index < tokens.count, let value = Double(tokens[index]) else { return nil }
            index += 1
            return CGFloat(value)
        }

        while index < tokens.count {
            let token = tokens[index]
            if token == "M" || token == "L" || token == "Q" || token == "C" {
                activeCommand = token
                index += 1
                continue
            }

            switch activeCommand {
            case "M":
                guard let x = nextDouble(), let y = nextDouble() else { return segments }
                cursor = CGPoint(x: x, y: y)
                activeCommand = "L"

            case "L":
                guard let x = nextDouble(), let y = nextDouble() else { return segments }
                let dest = CGPoint(x: x, y: y)
                segments.append(.line(from: cursor, to: dest))
                cursor = dest

            case "Q":
                guard let cx = nextDouble(), let cy = nextDouble(),
                      let x = nextDouble(), let y = nextDouble() else { return segments }
                let dest = CGPoint(x: x, y: y)
                segments.append(.quad(from: cursor, control: CGPoint(x: cx, y: cy), to: dest))
                cursor = dest

            case "C":
                guard let c1x = nextDouble(), let c1y = nextDouble(),
                      let c2x = nextDouble(), let c2y = nextDouble(),
                      let x = nextDouble(), let y = nextDouble() else { return segments }
                let dest = CGPoint(x: x, y: y)
                segments.append(.cubic(
                    from: cursor,
                    c1: CGPoint(x: c1x, y: c1y),
                    c2: CGPoint(x: c2x, y: c2y),
                    to: dest
                ))
                cursor = dest

            default:
                index += 1
            }
        }

        return segments
    }

    static func buildPath(from segments: [GraphCurveSegment], scale: CGFloat) -> Path {
        var path = Path()
        for (idx, seg) in segments.enumerated() {
            switch seg {
            case let .line(from, to):
                if idx == 0 {
                    path.move(to: scaled(from, scale))
                }
                path.addLine(to: scaled(to, scale))

            case let .quad(from, control, to):
                if idx == 0 {
                    path.move(to: scaled(from, scale))
                }
                path.addQuadCurve(to: scaled(to, scale), control: scaled(control, scale))

            case let .cubic(from, c1, c2, to):
                if idx == 0 {
                    path.move(to: scaled(from, scale))
                }
                path.addCurve(to: scaled(to, scale), control1: scaled(c1, scale), control2: scaled(c2, scale))
            }
        }
        return path
    }

    static func endPointAndTangent(from segments: [GraphCurveSegment], scale: CGFloat) -> (CGPoint, CGVector)? {
        guard let last = segments.last else { return nil }
        let pt = scaled(last.endPoint, scale)
        let t = last.endTangent
        return (pt, CGVector(dx: t.dx * scale, dy: t.dy * scale))
    }

    static func samplePoint(from segments: [GraphCurveSegment], at normalizedT: Double, scale: CGFloat) -> CGPoint? {
        guard !segments.isEmpty else { return nil }
        let lengths = segments.map { max($0.approxLength, 0.01) }
        let totalLength = lengths.reduce(0, +)
        let targetDist = CGFloat(min(max(normalizedT, 0.0), 1.0)) * totalLength

        var accumulated: CGFloat = 0
        for (idx, seg) in segments.enumerated() {
            let segLen = lengths[idx]
            if accumulated + segLen >= targetDist || idx == segments.count - 1 {
                let localT = min(max((targetDist - accumulated) / segLen, 0.0), 1.0)
                return scaled(seg.point(at: localT), scale)
            }
            accumulated += segLen
        }
        return nil
    }

    private static func scaled(_ pt: CGPoint, _ scale: CGFloat) -> CGPoint {
        CGPoint(x: pt.x * scale, y: pt.y * scale)
    }

    private static func tokenize(_ input: String) -> [String] {
        var result: [String] = []
        var buffer = ""

        func flush() {
            if !buffer.isEmpty {
                result.append(buffer)
                buffer = ""
            }
        }

        for ch in input {
            if ch == "M" || ch == "L" || ch == "Q" || ch == "C" {
                flush()
                result.append(String(ch))
            } else if ch == " " || ch == "," || ch == "\n" || ch == "\t" {
                flush()
            } else {
                buffer.append(ch)
            }
        }
        flush()
        return result
    }
}
