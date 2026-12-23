import CoreGraphics
import Foundation

// MARK: - Pre-Warmed Typed Holes Render Models (0ms Instant Tab Switch)

public struct PreparedTypedHoleCandidate: Identifiable, Sendable {
    public let candidate: TypedHoleCandidate
    public let highlightedCode: AttributedString
    public let highlightedTypeSignature: AttributedString
    public let renderedExplanation: AttributedString

    public var id: String { candidate.id }

    public init(
        candidate: TypedHoleCandidate,
        highlightedCode: AttributedString,
        highlightedTypeSignature: AttributedString,
        renderedExplanation: AttributedString
    ) {
        self.candidate = candidate
        self.highlightedCode = highlightedCode
        self.highlightedTypeSignature = highlightedTypeSignature
        self.renderedExplanation = renderedExplanation
    }
}

public struct PreparedTypedHoleStep: Identifiable, Sendable {
    public let step: TypedHoleStep
    public let highlightedConstraint: AttributedString
    public let renderedDetail: AttributedString

    public var id: Int { step.id }

    public init(
        step: TypedHoleStep,
        highlightedConstraint: AttributedString,
        renderedDetail: AttributedString
    ) {
        self.step = step
        self.highlightedConstraint = highlightedConstraint
        self.renderedDetail = renderedDetail
    }
}

public struct PreparedTypedHole: Identifiable, Sendable {
    public let cacheKey: String
    public let hole: TypedHoleChallenge
    public let renderedTitle: AttributedString
    public let highlightedExprBefore: AttributedString
    public let highlightedExprAfter: AttributedString
    public let highlightedInferredType: AttributedString
    public let diagnosticText: AttributedString
    public let candidates: [PreparedTypedHoleCandidate]
    public let candidatesById: [String: PreparedTypedHoleCandidate]
    public let unificationSteps: [PreparedTypedHoleStep]

    public var id: String { hole.id }

    public init(
        cacheKey: String,
        hole: TypedHoleChallenge,
        renderedTitle: AttributedString,
        highlightedExprBefore: AttributedString,
        highlightedExprAfter: AttributedString,
        highlightedInferredType: AttributedString,
        diagnosticText: AttributedString,
        candidates: [PreparedTypedHoleCandidate],
        unificationSteps: [PreparedTypedHoleStep]
    ) {
        self.cacheKey = cacheKey
        self.hole = hole
        self.renderedTitle = renderedTitle
        self.highlightedExprBefore = highlightedExprBefore
        self.highlightedExprAfter = highlightedExprAfter
        self.highlightedInferredType = highlightedInferredType
        self.diagnosticText = diagnosticText
        self.candidates = candidates
        self.candidatesById = Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0) })
        self.unificationSteps = unificationSteps
    }
}

/// Thread-safe off-main-thread builder for `PreparedTypedHole` instances.
public enum PreparedTypedHoleBuilder {
    public static func cacheKey(paletteKey: String, fontScale: ReaderFontScale) -> String {
        "\(paletteKey)::\(fontScale.rawValue)"
    }

    public static func build(
        hole: TypedHoleChallenge,
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) -> PreparedTypedHole {
        let onDark = palette.isDark
        let titleCodeSize = fontScale.scaledCodePoints(22)
        let explanationCodeSize = fontScale.scaledCodePoints(14)
        let detailCodeSize = fontScale.scaledCodePoints(13)

        let renderedTitle = EditorialInlineMarkdown.render(
            hole.title,
            palette: palette,
            codePointSize: titleCodeSize,
            showCodeBackground: false
        )
        let exprBefore = HaskellSyntaxHighlighter.highlight(hole.exprBefore, onDarkWell: onDark)
        let exprAfter = HaskellSyntaxHighlighter.highlight(hole.exprAfter, onDarkWell: onDark)
        let inferredType = HaskellSyntaxHighlighter.highlight(hole.inferredHoleType, onDarkWell: onDark)
        let diagnostic = AttributedString(hole.ghcHoleDiagnostic)

        let preparedCandidates = hole.candidates.map { candidate in
            PreparedTypedHoleCandidate(
                candidate: candidate,
                highlightedCode: HaskellSyntaxHighlighter.highlight(candidate.code, onDarkWell: onDark),
                highlightedTypeSignature: HaskellSyntaxHighlighter.highlight(candidate.typeSignature, onDarkWell: onDark),
                renderedExplanation: EditorialInlineMarkdown.render(
                    candidate.explanation,
                    palette: palette,
                    codePointSize: explanationCodeSize,
                    showCodeBackground: true
                )
            )
        }

        let preparedSteps = hole.unificationSteps.map { step in
            PreparedTypedHoleStep(
                step: step,
                highlightedConstraint: HaskellSyntaxHighlighter.highlight(step.constraint, onDarkWell: onDark),
                renderedDetail: EditorialInlineMarkdown.render(
                    step.detail,
                    palette: palette,
                    codePointSize: detailCodeSize,
                    showCodeBackground: true
                )
            )
        }

        return PreparedTypedHole(
            cacheKey: cacheKey(paletteKey: palette.cacheKey, fontScale: fontScale),
            hole: hole,
            renderedTitle: renderedTitle,
            highlightedExprBefore: exprBefore,
            highlightedExprAfter: exprAfter,
            highlightedInferredType: inferredType,
            diagnosticText: diagnostic,
            candidates: preparedCandidates,
            unificationSteps: preparedSteps
        )
    }

    public static func buildAll(
        holes: [TypedHoleChallenge],
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) -> [PreparedTypedHole] {
        holes.map { build(hole: $0, palette: palette, fontScale: fontScale) }
    }
}

// MARK: - Precomputed Off-Main-Thread Typeclass DAG Layout Geometry

public struct PrecomputedTypeclassCluster: Identifiable, Equatable, Sendable {
    public let cluster: TypeclassCluster
    public let rect: CGRect

    public var id: String { cluster.id }

    public init(cluster: TypeclassCluster, rect: CGRect) {
        self.cluster = cluster
        self.rect = rect
    }
}

public struct PrecomputedTypeclassNode: Identifiable, Equatable, Sendable {
    public let node: TypeclassNode
    public let rect: CGRect
    public let layer: Int
    public let normalizedCenter: CGPoint

    public var id: String { node.id }
    public var center: CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

    public init(node: TypeclassNode, rect: CGRect, layer: Int, normalizedCenter: CGPoint) {
        self.node = node
        self.rect = rect
        self.layer = layer
        self.normalizedCenter = normalizedCenter
    }
}

public struct PrecomputedTypeclassEdge: Identifiable, Equatable, Sendable {
    public let edge: TypeclassEdge
    public let start: CGPoint
    public let control1: CGPoint
    public let control2: CGPoint
    public let end: CGPoint
    public let arrowTip: CGPoint
    public let arrowLeft: CGPoint
    public let arrowRight: CGPoint
    public let labelText: String?
    public let labelCenter: CGPoint?
    public let isSuperclass: Bool

    public var id: String { edge.id }

    public init(
        edge: TypeclassEdge,
        start: CGPoint,
        control1: CGPoint,
        control2: CGPoint,
        end: CGPoint,
        arrowTip: CGPoint,
        arrowLeft: CGPoint,
        arrowRight: CGPoint,
        labelText: String?,
        labelCenter: CGPoint?,
        isSuperclass: Bool
    ) {
        self.edge = edge
        self.start = start
        self.control1 = control1
        self.control2 = control2
        self.end = end
        self.arrowTip = arrowTip
        self.arrowLeft = arrowLeft
        self.arrowRight = arrowRight
        self.labelText = labelText
        self.labelCenter = labelCenter
        self.isSuperclass = isSuperclass
    }
}

public struct PrecomputedTypeclassLayout: Equatable, Sendable {
    public let layoutKey: String
    public let canvasSize: CGSize
    public let clusters: [PrecomputedTypeclassCluster]
    public let nodes: [PrecomputedTypeclassNode]
    public let nodesById: [String: PrecomputedTypeclassNode]
    public let edges: [PrecomputedTypeclassEdge]

    public init(
        layoutKey: String,
        canvasSize: CGSize,
        clusters: [PrecomputedTypeclassCluster],
        nodes: [PrecomputedTypeclassNode],
        nodesById: [String: PrecomputedTypeclassNode],
        edges: [PrecomputedTypeclassEdge]
    ) {
        self.layoutKey = layoutKey
        self.canvasSize = canvasSize
        self.clusters = clusters
        self.nodes = nodes
        self.nodesById = nodesById
        self.edges = edges
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.layoutKey == rhs.layoutKey && lhs.canvasSize == rhs.canvasSize
    }

    public static let empty = PrecomputedTypeclassLayout(
        layoutKey: "empty",
        canvasSize: CGSize(width: 960, height: 640),
        clusters: [],
        nodes: [],
        nodesById: [:],
        edges: []
    )
}

/// Pure, thread-safe Sugiyama DAG auto-layout engine executed once off-main-thread during repository load.
public enum TypeclassLayoutEngine {
    private static let nodeWidth: CGFloat = 156
    private static let nodeHeight: CGFloat = 56
    private static let hGap: CGFloat = 24
    private static let vGap: CGFloat = 58
    private static let clusterPadX: CGFloat = 20
    private static let clusterPadTop: CGFloat = 48
    private static let clusterPadBottom: CGFloat = 18
    private static let clusterGapX: CGFloat = 38
    private static let clusterGapY: CGFloat = 38
    private static let outerMargin: CGFloat = 32

    private struct LocalClusterLayout {
        let cluster: TypeclassCluster
        let size: CGSize
        let localNodes: [(node: TypeclassNode, localRect: CGRect, layer: Int)]
    }

    public static func compute(
        dataset: TypeclassGraphDataset,
        clusterFilter: String = "ALL"
    ) -> PrecomputedTypeclassLayout {
        let visibleNodes: [TypeclassNode] = clusterFilter == "ALL"
            ? dataset.nodes
            : dataset.nodes.filter { $0.cluster == clusterFilter }

        guard !visibleNodes.isEmpty else { return .empty }

        let visibleNodeIds = Set(visibleNodes.map(\.id))
        let visibleEdges = dataset.edges.filter {
            visibleNodeIds.contains($0.from) && visibleNodeIds.contains($0.to)
        }

        let (orderedClusters, nodesByCluster) = collectOrderedClusters(
            from: dataset,
            visibleNodes: visibleNodes
        )

        var localLayouts: [String: LocalClusterLayout] = [:]
        for cluster in orderedClusters {
            let clusterNodes = nodesByCluster[cluster.id] ?? []
            let local = layoutSingleCluster(
                cluster: cluster,
                nodes: clusterNodes,
                allEdges: visibleEdges
            )
            localLayouts[cluster.id] = LocalClusterLayout(
                cluster: cluster,
                size: local.size,
                localNodes: local.nodes
            )
        }

        let clusterOrigins = placeClusterOrigins(
            orderedClusters: orderedClusters,
            localLayouts: localLayouts
        )

        let assembled = assembleWorldGeometry(
            orderedClusters: orderedClusters,
            localLayouts: localLayouts,
            clusterOrigins: clusterOrigins
        )

        let laidOutEdges = routeEdges(
            edges: visibleEdges,
            nodesById: assembled.nodesById,
            allNodes: assembled.nodes
        )

        return PrecomputedTypeclassLayout(
            layoutKey: "\(clusterFilter)::\(assembled.nodes.count)::\(laidOutEdges.count)",
            canvasSize: assembled.canvasSize,
            clusters: assembled.clusters,
            nodes: assembled.nodes,
            nodesById: assembled.nodesById,
            edges: laidOutEdges
        )
    }

    private static func collectOrderedClusters(
        from dataset: TypeclassGraphDataset,
        visibleNodes: [TypeclassNode]
    ) -> (ordered: [TypeclassCluster], byCluster: [String: [TypeclassNode]]) {
        var nodesByCluster: [String: [TypeclassNode]] = [:]
        for node in visibleNodes {
            nodesByCluster[node.cluster, default: []].append(node)
        }

        var orderedClusters: [TypeclassCluster] = []
        var seenClusterIds: Set<String> = []
        for cluster in dataset.clusters {
            if let list = nodesByCluster[cluster.id], !list.isEmpty {
                orderedClusters.append(cluster)
                seenClusterIds.insert(cluster.id)
            }
        }
        for (cid, list) in nodesByCluster where !seenClusterIds.contains(cid) && !list.isEmpty {
            orderedClusters.append(TypeclassCluster(id: cid, labelZh: cid, labelEn: cid))
        }
        return (orderedClusters, nodesByCluster)
    }

    private static func placeClusterOrigins(
        orderedClusters: [TypeclassCluster],
        localLayouts: [String: LocalClusterLayout]
    ) -> [String: CGPoint] {
        var clusterOrigins: [String: CGPoint] = [:]

        if orderedClusters.count == 1, let only = orderedClusters.first {
            clusterOrigins[only.id] = CGPoint(x: outerMargin, y: outerMargin)
            return clusterOrigins
        }

        let canonicalIds: Set<String> = [
            "container-effect",
            "value-algebra",
            "traversal-dual",
            "mtl-effects",
            "generalised-morphism"
        ]

        let leftSpineWidth = localLayouts["container-effect"]?.size.width ?? 0
        let leftSpineHeight = localLayouts["container-effect"]?.size.height ?? 0

        if localLayouts["container-effect"] != nil {
            clusterOrigins["container-effect"] = CGPoint(x: outerMargin, y: outerMargin)
        }

        let rightColX = leftSpineWidth > 0 ? (outerMargin + leftSpineWidth + clusterGapX) : outerMargin
        var rightCursorY = outerMargin

        if let vaBox = localLayouts["value-algebra"] {
            clusterOrigins["value-algebra"] = CGPoint(x: rightColX, y: rightCursorY)
            rightCursorY += vaBox.size.height + clusterGapY
        }

        if let travBox = localLayouts["traversal-dual"] {
            clusterOrigins["traversal-dual"] = CGPoint(x: rightColX, y: rightCursorY)
            rightCursorY += travBox.size.height + clusterGapY
        }

        let topTierBottomY = max(
            leftSpineHeight > 0 ? (outerMargin + leftSpineHeight) : outerMargin,
            rightCursorY - clusterGapY
        )
        let bottomRowY = topTierBottomY + clusterGapY

        var bottomCursorX = outerMargin
        var bottomRowMaxY = bottomRowY

        if let mtlBox = localLayouts["mtl-effects"] {
            clusterOrigins["mtl-effects"] = CGPoint(x: bottomCursorX, y: bottomRowY)
            bottomCursorX += mtlBox.size.width + clusterGapX
            bottomRowMaxY = max(bottomRowMaxY, bottomRowY + mtlBox.size.height)
        }

        if let gmBox = localLayouts["generalised-morphism"] {
            let preferredX: CGFloat = {
                if let travOrigin = clusterOrigins["traversal-dual"],
                   let travBox = localLayouts["traversal-dual"] {
                    return travOrigin.x + max(0, travBox.size.width - gmBox.size.width)
                }
                return bottomCursorX
            }()
            let finalX = max(preferredX, bottomCursorX)
            clusterOrigins["generalised-morphism"] = CGPoint(x: finalX, y: bottomRowY)
            bottomRowMaxY = max(bottomRowMaxY, bottomRowY + gmBox.size.height)
        }

        let extraIds = orderedClusters.map(\.id).filter { !canonicalIds.contains($0) }
        if !extraIds.isEmpty {
            var extraX = outerMargin
            let extraY = bottomRowMaxY + clusterGapY
            for cid in extraIds {
                guard let box = localLayouts[cid] else { continue }
                clusterOrigins[cid] = CGPoint(x: extraX, y: extraY)
                extraX += box.size.width + clusterGapX
            }
        }

        return clusterOrigins
    }

    private static func assembleWorldGeometry(
        orderedClusters: [TypeclassCluster],
        localLayouts: [String: LocalClusterLayout],
        clusterOrigins: [String: CGPoint]
    ) -> (
        canvasSize: CGSize,
        clusters: [PrecomputedTypeclassCluster],
        nodes: [PrecomputedTypeclassNode],
        nodesById: [String: PrecomputedTypeclassNode]
    ) {
        var laidOutClusters: [PrecomputedTypeclassCluster] = []
        var rawNodes: [(node: TypeclassNode, rect: CGRect, layer: Int)] = []
        var maxX: CGFloat = 0
        var maxY: CGFloat = 0

        for cluster in orderedClusters {
            guard let local = localLayouts[cluster.id],
                  let origin = clusterOrigins[cluster.id] else { continue }
            let worldClusterRect = CGRect(origin: origin, size: local.size)
            laidOutClusters.append(PrecomputedTypeclassCluster(cluster: cluster, rect: worldClusterRect))
            maxX = max(maxX, worldClusterRect.maxX)
            maxY = max(maxY, worldClusterRect.maxY)

            for item in local.localNodes {
                let worldRect = item.localRect.offsetBy(dx: origin.x, dy: origin.y)
                rawNodes.append((node: item.node, rect: worldRect, layer: item.layer))
            }
        }

        let canvasSize = CGSize(
            width: max(680, maxX + outerMargin),
            height: max(420, maxY + outerMargin)
        )

        var laidOutNodes: [PrecomputedTypeclassNode] = []
        laidOutNodes.reserveCapacity(rawNodes.count)
        var nodesById: [String: PrecomputedTypeclassNode] = [:]
        nodesById.reserveCapacity(rawNodes.count)

        for item in rawNodes {
            let norm = CGPoint(
                x: min(max(item.rect.midX / canvasSize.width, 0.05), 0.95),
                y: min(max(item.rect.midY / canvasSize.height, 0.05), 0.95)
            )
            let laid = PrecomputedTypeclassNode(
                node: item.node,
                rect: item.rect,
                layer: item.layer,
                normalizedCenter: norm
            )
            laidOutNodes.append(laid)
            nodesById[laid.id] = laid
        }

        return (canvasSize, laidOutClusters, laidOutNodes, nodesById)
    }

    // MARK: - Single Cluster Sugiyama Layering & Barycenter Ordering

    private static func layoutSingleCluster(
        cluster: TypeclassCluster,
        nodes: [TypeclassNode],
        allEdges: [TypeclassEdge]
    ) -> (size: CGSize, nodes: [(node: TypeclassNode, localRect: CGRect, layer: Int)]) {
        let indexById = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($0.element.id, $0.offset) })
        var (layers, parents, children) = assignSugiyamaLayers(nodes: nodes, allEdges: allEdges)

        if layers.count > 1 {
            reduceCrossingsByBarycenter(
                layers: &layers,
                parents: parents,
                children: children,
                indexById: indexById
            )
        }

        return assignLayerCoordinates(
            cluster: cluster,
            layers: layers,
            parents: parents
        )
    }

    private static func assignSugiyamaLayers(
        nodes: [TypeclassNode],
        allEdges: [TypeclassEdge]
    ) -> (layers: [[TypeclassNode]], parents: [String: [String]], children: [String: [String]]) {
        let clusterNodeIds = Set(nodes.map(\.id))
        var parents: [String: [String]] = [:]
        var children: [String: [String]] = [:]
        var inDegree: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })

        for edge in allEdges where edge.relation == "superclass" {
            guard clusterNodeIds.contains(edge.from), clusterNodeIds.contains(edge.to), edge.from != edge.to else {
                continue
            }
            children[edge.from, default: []].append(edge.to)
            parents[edge.to, default: []].append(edge.from)
            inDegree[edge.to, default: 0] += 1
        }

        var layerOf: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })
        var queue = nodes.filter { (inDegree[$0.id] ?? 0) == 0 }.map(\.id)

        while !queue.isEmpty {
            let u = queue.removeFirst()
            let uLayer = layerOf[u] ?? 0
            for v in children[u] ?? [] {
                layerOf[v] = max(layerOf[v] ?? 0, uLayer + 1)
                let nextDeg = (inDegree[v] ?? 1) - 1
                inDegree[v] = nextDeg
                if nextDeg == 0 {
                    queue.append(v)
                }
            }
        }

        let maxLayer = layerOf.values.max() ?? 0
        var layers: [[TypeclassNode]] = Array(repeating: [], count: maxLayer + 1)
        for node in nodes {
            let l = layerOf[node.id] ?? 0
            layers[l].append(node)
        }

        if layers.count == 1 && layers[0].count > 3 {
            let all = layers[0]
            let split = (all.count + 1) / 2
            layers = [Array(all.prefix(split)), Array(all.dropFirst(split))]
        }

        return (layers, parents, children)
    }

    private static func reduceCrossingsByBarycenter(
        layers: inout [[TypeclassNode]],
        parents: [String: [String]],
        children: [String: [String]],
        indexById: [String: Int]
    ) {
        var orderIndex: [String: CGFloat] = [:]
        func refreshIndices() {
            for row in layers {
                for (idx, n) in row.enumerated() {
                    orderIndex[n.id] = CGFloat(idx)
                }
            }
        }
        refreshIndices()

        for _ in 0..<2 {
            for l in 1..<layers.count {
                layers[l].sort { a, b in
                    let pa = parents[a.id] ?? []
                    let pb = parents[b.id] ?? []
                    let ba = pa.isEmpty ? (orderIndex[a.id] ?? 0) : pa.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(pa.count)
                    let bb = pb.isEmpty ? (orderIndex[b.id] ?? 0) : pb.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(pb.count)
                    if abs(ba - bb) > 0.01 { return ba < bb }
                    return (indexById[a.id] ?? 0) < (indexById[b.id] ?? 0)
                }
                refreshIndices()
            }
            for l in stride(from: layers.count - 2, through: 0, by: -1) {
                layers[l].sort { a, b in
                    let ca = children[a.id] ?? []
                    let cb = children[b.id] ?? []
                    let ba = ca.isEmpty ? (orderIndex[a.id] ?? 0) : ca.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(ca.count)
                    let bb = cb.isEmpty ? (orderIndex[b.id] ?? 0) : cb.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(cb.count)
                    if abs(ba - bb) > 0.01 { return ba < bb }
                    return (indexById[a.id] ?? 0) < (indexById[b.id] ?? 0)
                }
                refreshIndices()
            }
        }
    }

    private static func assignLayerCoordinates(
        cluster: TypeclassCluster,
        layers: [[TypeclassNode]],
        parents: [String: [String]]
    ) -> (size: CGSize, nodes: [(node: TypeclassNode, localRect: CGRect, layer: Int)]) {
        let maxCountInRow = max(1, layers.map(\.count).max() ?? 1)
        let rowGap: CGFloat = maxCountInRow >= 4 ? 20 : hGap
        let contentWidth = CGFloat(maxCountInRow) * nodeWidth + CGFloat(max(0, maxCountInRow - 1)) * rowGap
        let headerMinWidth: CGFloat = 210
        let innerWidth = max(contentWidth, headerMinWidth)

        let totalWidth = innerWidth + clusterPadX * 2
        let effectiveVGap: CGFloat = (cluster.id == "mtl-effects" && layers.count == 2) ? 34 : vGap
        let contentHeight = CGFloat(layers.count) * nodeHeight + CGFloat(max(0, layers.count - 1)) * effectiveVGap
        let totalHeight = clusterPadTop + contentHeight + clusterPadBottom

        var positionedById: [String: CGRect] = [:]
        var result: [(node: TypeclassNode, localRect: CGRect, layer: Int)] = []

        for (layerIdx, row) in layers.enumerated() {
            let rowWidth = CGFloat(row.count) * nodeWidth + CGFloat(max(0, row.count - 1)) * rowGap
            let startX = clusterPadX + (innerWidth - rowWidth) * 0.5
            let y = clusterPadTop + CGFloat(layerIdx) * (nodeHeight + effectiveVGap)

            var xs: [CGFloat] = row.enumerated().map { idx, _ in
                startX + CGFloat(idx) * (nodeWidth + rowGap)
            }

            if layerIdx > 0 {
                alignRowToParents(
                    row: row,
                    xs: &xs,
                    parents: parents,
                    positionedById: positionedById,
                    rowGap: rowGap,
                    totalWidth: totalWidth
                )
            }

            for (idx, node) in row.enumerated() {
                let rect = CGRect(x: xs[idx], y: y, width: nodeWidth, height: nodeHeight)
                positionedById[node.id] = rect
                result.append((node: node, localRect: rect, layer: layerIdx))
            }
        }

        return (CGSize(width: totalWidth, height: totalHeight), result)
    }

    private static func alignRowToParents(
        row: [TypeclassNode],
        xs: inout [CGFloat],
        parents: [String: [String]],
        positionedById: [String: CGRect],
        rowGap: CGFloat,
        totalWidth: CGFloat
    ) {
        for (idx, node) in row.enumerated() {
            let pIds = parents[node.id] ?? []
            let pRects = pIds.compactMap { positionedById[$0] }
            if !pRects.isEmpty {
                let desiredCenterX = pRects.map(\.midX).reduce(0, +) / CGFloat(pRects.count)
                let desiredX = min(
                    max(desiredCenterX - nodeWidth * 0.5, clusterPadX),
                    totalWidth - clusterPadX - nodeWidth
                )
                xs[idx] = desiredX
            }
        }
        for idx in 1..<xs.count {
            let minAllowed = xs[idx - 1] + nodeWidth + rowGap
            if xs[idx] < minAllowed {
                xs[idx] = minAllowed
            }
        }
        let maxAllowedRight = totalWidth - clusterPadX - nodeWidth
        if let last = xs.last, last > maxAllowedRight {
            let shift = last - maxAllowedRight
            for idx in xs.indices {
                xs[idx] -= shift
            }
            for idx in stride(from: xs.count - 2, through: 0, by: -1) {
                let maxAllowed = xs[idx + 1] - nodeWidth - rowGap
                if xs[idx] > maxAllowed {
                    xs[idx] = maxAllowed
                }
            }
        }
    }

    // MARK: - Obstacle-Aware Cubic Bézier Edge Router & Label Placement

    private enum PortSide {
        case top, bottom, left, right
    }

    private struct PortKey: Hashable {
        let nodeId: String
        let side: PortSide
    }

    private static func routeEdges(
        edges: [TypeclassEdge],
        nodesById: [String: PrecomputedTypeclassNode],
        allNodes: [PrecomputedTypeclassNode]
    ) -> [PrecomputedTypeclassEdge] {
        let (edgeSides, portOffsets) = assignEdgePortFractions(edges: edges, nodesById: nodesById)

        var placedLabelRects: [CGRect] = []
        var result: [PrecomputedTypeclassEdge] = []
        result.reserveCapacity(edges.count)

        for edge in edges {
            guard let src = nodesById[edge.from],
                  let dst = nodesById[edge.to],
                  let sides = edgeSides[edge.id] else { continue }

            let fracs = portOffsets[edge.id] ?? (0.5, 0.5)
            result.append(
                buildRoutedEdge(
                    edge,
                    src: src,
                    dst: dst,
                    sides: sides,
                    fracs: fracs,
                    allNodes: allNodes,
                    placedLabels: &placedLabelRects
                )
            )
        }

        return result
    }

    private static func chooseEdgePortSides(
        edge: TypeclassEdge,
        src: PrecomputedTypeclassNode,
        dst: PrecomputedTypeclassNode
    ) -> (fromSide: PortSide, toSide: PortSide) {
        let dx = dst.center.x - src.center.x
        let dy = dst.center.y - src.center.y

        if edge.relation == "superclass" {
            if dy > 28 {
                return (.bottom, .top)
            } else if dy < -28 {
                return (.top, .bottom)
            } else {
                return dx >= 0 ? (.right, .left) : (.left, .right)
            }
        } else {
            if abs(dx) > abs(dy) * 1.15 {
                return dx >= 0 ? (.right, .left) : (.left, .right)
            } else {
                return dy >= 0 ? (.bottom, .top) : (.top, .bottom)
            }
        }
    }

    private static func assignEdgePortFractions(
        edges: [TypeclassEdge],
        nodesById: [String: PrecomputedTypeclassNode]
    ) -> (
        edgeSides: [String: (fromSide: PortSide, toSide: PortSide)],
        portOffsets: [String: (fromFrac: CGFloat, toFrac: CGFloat)]
    ) {
        var edgeSides: [String: (fromSide: PortSide, toSide: PortSide)] = [:]
        var portBuckets: [PortKey: [(edgeId: String, sortCoord: CGFloat)]] = [:]

        for edge in edges {
            guard let src = nodesById[edge.from], let dst = nodesById[edge.to] else { continue }
            let sides = chooseEdgePortSides(edge: edge, src: src, dst: dst)
            edgeSides[edge.id] = sides
            let outSort = (sides.fromSide == .top || sides.fromSide == .bottom) ? dst.center.x : dst.center.y
            let inSort = (sides.toSide == .top || sides.toSide == .bottom) ? src.center.x : src.center.y
            portBuckets[PortKey(nodeId: src.id, side: sides.fromSide), default: []].append((edge.id, outSort))
            portBuckets[PortKey(nodeId: dst.id, side: sides.toSide), default: []].append((edge.id, inSort))
        }

        var fromFracByEdge: [String: CGFloat] = [:]
        var toFracByEdge: [String: CGFloat] = [:]
        let edgesById = Dictionary(uniqueKeysWithValues: edges.map { ($0.id, $0) })

        for (key, list) in portBuckets {
            let sorted = list.sorted { $0.sortCoord < $1.sortCoord }
            let count = sorted.count
            for (idx, item) in sorted.enumerated() {
                let frac: CGFloat = count == 1
                    ? 0.5
                    : (0.18 + 0.64 * CGFloat(idx) / CGFloat(count - 1))
                if let sides = edgeSides[item.edgeId], let edge = edgesById[item.edgeId] {
                    if edge.from == key.nodeId && sides.fromSide == key.side {
                        fromFracByEdge[item.edgeId] = frac
                    }
                    if edge.to == key.nodeId && sides.toSide == key.side {
                        toFracByEdge[item.edgeId] = frac
                    }
                }
            }
        }

        var portOffsets: [String: (fromFrac: CGFloat, toFrac: CGFloat)] = [:]
        for edge in edges {
            portOffsets[edge.id] = (fromFracByEdge[edge.id] ?? 0.5, toFracByEdge[edge.id] ?? 0.5)
        }
        return (edgeSides, portOffsets)
    }

    private static func buildRoutedEdge(
        _ edge: TypeclassEdge,
        src: PrecomputedTypeclassNode,
        dst: PrecomputedTypeclassNode,
        sides: (fromSide: PortSide, toSide: PortSide),
        fracs: (fromFrac: CGFloat, toFrac: CGFloat),
        allNodes: [PrecomputedTypeclassNode],
        placedLabels: inout [CGRect]
    ) -> PrecomputedTypeclassEdge {
        let start = portPoint(on: src.rect, side: sides.fromSide, fraction: fracs.fromFrac)
        let end = portPoint(on: dst.rect, side: sides.toSide, fraction: fracs.toFrac)

        let dist = hypot(end.x - start.x, end.y - start.y)
        let handle = min(max(dist * 0.35, 34), 130)

        var c1 = offsetPoint(start, along: sides.fromSide, distance: handle)
        var c2 = offsetPoint(end, along: sides.toSide, distance: handle)

        let obstacles = allNodes.filter { $0.id != src.id && $0.id != dst.id }
        let clearance = adjustControlPointsForObstacles(
            start: start,
            c1: c1,
            c2: c2,
            end: end,
            obstacles: obstacles
        )
        c1 = clearance.c1
        c2 = clearance.c2

        let tangent = CGVector(dx: end.x - c2.x, dy: end.y - c2.y)
        let arrow = makeArrowVertices(at: end, direction: tangent, size: edge.relation == "superclass" ? 9.0 : 8.0)

        var labelCenter: CGPoint? = nil
        if let label = edge.label, !label.isEmpty {
            labelCenter = chooseCollisionFreeLabelPoint(
                label: label,
                start: start,
                c1: c1,
                c2: c2,
                end: end,
                allNodes: allNodes,
                placedLabels: &placedLabels
            )
        }

        return PrecomputedTypeclassEdge(
            edge: edge,
            start: start,
            control1: c1,
            control2: c2,
            end: end,
            arrowTip: arrow.tip,
            arrowLeft: arrow.left,
            arrowRight: arrow.right,
            labelText: edge.label,
            labelCenter: labelCenter,
            isSuperclass: edge.relation == "superclass"
        )
    }

    private static func portPoint(on rect: CGRect, side: PortSide, fraction: CGFloat) -> CGPoint {
        let f = min(max(fraction, 0.14), 0.86)
        switch side {
        case .top:    return CGPoint(x: rect.minX + rect.width * f, y: rect.minY)
        case .bottom: return CGPoint(x: rect.minX + rect.width * f, y: rect.maxY)
        case .left:   return CGPoint(x: rect.minX, y: rect.minY + rect.height * f)
        case .right:  return CGPoint(x: rect.maxX, y: rect.minY + rect.height * f)
        }
    }

    private static func offsetPoint(_ pt: CGPoint, along side: PortSide, distance: CGFloat) -> CGPoint {
        switch side {
        case .top:    return CGPoint(x: pt.x, y: pt.y - distance)
        case .bottom: return CGPoint(x: pt.x, y: pt.y + distance)
        case .left:   return CGPoint(x: pt.x - distance, y: pt.y)
        case .right:  return CGPoint(x: pt.x + distance, y: pt.y)
        }
    }

    private static func cubicPoint(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint, t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t
        let x = uuu * start.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + ttt * end.x
        let y = uuu * start.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + ttt * end.y
        return CGPoint(x: x, y: y)
    }

    private static func adjustControlPointsForObstacles(
        start: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        end: CGPoint,
        obstacles: [PrecomputedTypeclassNode]
    ) -> (c1: CGPoint, c2: CGPoint) {
        func hitCount(_ a: CGPoint, _ b: CGPoint) -> Int {
            var hits = 0
            for step in 1...7 {
                let t = CGFloat(step) / 8.0
                let pt = cubicPoint(start: start, c1: a, c2: b, end: end, t: t)
                for obs in obstacles where obs.rect.insetBy(dx: -8, dy: -8).contains(pt) {
                    hits += 1
                    break
                }
            }
            return hits
        }

        if hitCount(c1, c2) == 0 {
            return (c1, c2)
        }

        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(hypot(dx, dy), 1)
        let nx = -dy / len
        let ny = dx / len

        var best = (c1, c2)
        var bestHits = hitCount(c1, c2)

        for mag in [CGFloat(50), 90, 140] {
            for sign in [CGFloat(1), -1] {
                let shiftX = nx * mag * sign
                let shiftY = ny * mag * sign
                let cand1 = CGPoint(x: c1.x + shiftX, y: c1.y + shiftY)
                let cand2 = CGPoint(x: c2.x + shiftX, y: c2.y + shiftY)
                let h = hitCount(cand1, cand2)
                if h < bestHits {
                    bestHits = h
                    best = (cand1, cand2)
                    if h == 0 { return best }
                }
            }
        }
        return best
    }

    private static func chooseCollisionFreeLabelPoint(
        label: String,
        start: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        end: CGPoint,
        allNodes: [PrecomputedTypeclassNode],
        placedLabels: inout [CGRect]
    ) -> CGPoint {
        let estW = max(56, CGFloat(label.count) * 11.0 + 16)
        let estH: CGFloat = 21
        let candidateTs: [CGFloat] = [0.50, 0.40, 0.60, 0.32, 0.68]
        let normalOffsets: [CGFloat] = [0, -16, 16, -28, 28]

        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(hypot(dx, dy), 1)
        let nx = -dy / len
        let ny = dx / len

        for t in candidateTs {
            let base = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: t)
            for off in normalOffsets {
                let pt = CGPoint(x: base.x + nx * off, y: base.y + ny * off)
                let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - estH * 0.5, width: estW, height: estH)
                let hitsNode = allNodes.contains { $0.rect.insetBy(dx: -6, dy: -6).intersects(rect) }
                let hitsLabel = placedLabels.contains { $0.insetBy(dx: -4, dy: -4).intersects(rect) }
                if !hitsNode && !hitsLabel {
                    placedLabels.append(rect)
                    return pt
                }
            }
        }

        let fallback = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: 0.5)
        placedLabels.append(CGRect(x: fallback.x - estW * 0.5, y: fallback.y - estH * 0.5, width: estW, height: estH))
        return fallback
    }

    private static func makeArrowVertices(
        at tip: CGPoint,
        direction: CGVector,
        size: CGFloat
    ) -> (tip: CGPoint, left: CGPoint, right: CGPoint) {
        let length = hypot(direction.dx, direction.dy)
        guard length > 0.001 else { return (tip, tip, tip) }
        let ux = direction.dx / length
        let uy = direction.dy / length
        let px = -uy
        let py = ux

        let base = CGPoint(x: tip.x - ux * size, y: tip.y - uy * size)
        let left = CGPoint(x: base.x + px * size * 0.44, y: base.y + py * size * 0.44)
        let right = CGPoint(x: base.x - px * size * 0.44, y: base.y - py * size * 0.44)
        return (tip, left, right)
    }
}
