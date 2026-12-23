import SwiftUI
import UIKit

// MARK: - Shared Pure Camera Geometry Helpers

enum TypeclassCameraGeometry {
    static let minZoomLimit: CGFloat = 0.35
    static let maxZoomLimit: CGFloat = 2.40

    static func dockMetrics(for viewport: CGSize) -> (topInset: CGFloat, bottomInset: CGFloat, sideInset: CGFloat) {
        if viewport.width >= 660 {
            return (topInset: 12, bottomInset: 108, sideInset: 12)
        } else {
            return (topInset: 12, bottomInset: 168, sideInset: 10)
        }
    }

    static func usableCenter(for viewport: CGSize) -> CGPoint {
        let m = dockMetrics(for: viewport)
        let cy = m.topInset + max(120, viewport.height - m.topInset - m.bottomInset) * 0.5
        return CGPoint(x: viewport.width * 0.5, y: cy)
    }

    static func computeFitScale(for viewport: CGSize, canvasSize: CGSize) -> CGFloat {
        guard viewport.width.isFinite, viewport.height.isFinite,
              viewport.width > 40, viewport.height > 40,
              canvasSize.width.isFinite, canvasSize.height.isFinite,
              canvasSize.width > 10, canvasSize.height > 10 else {
            return 0.78
        }
        let metrics = dockMetrics(for: viewport)
        let usableW = max(200, viewport.width - metrics.sideInset * 2)
        let usableH = max(200, viewport.height - metrics.topInset - metrics.bottomInset)
        let sx = usableW / canvasSize.width
        let sy = usableH / canvasSize.height
        let candidate = min(sx, sy)
        guard candidate.isFinite else { return 0.78 }
        return min(max(candidate, 0.40), 1.24)
    }

    static func fitOffset(for viewport: CGSize, canvasSize: CGSize, scale targetScale: CGFloat) -> CGSize {
        let center = usableCenter(for: viewport)
        return CGSize(
            width: center.x - canvasSize.width * 0.5 * targetScale,
            height: center.y - canvasSize.height * 0.5 * targetScale
        )
    }

    static func fitTransform(for viewport: CGSize, canvasSize: CGSize) -> (scale: CGFloat, offset: CGSize) {
        let s = computeFitScale(for: viewport, canvasSize: canvasSize)
        return (s, fitOffset(for: viewport, canvasSize: canvasSize, scale: s))
    }

    static func sanitizedSize(_ raw: CGSize) -> CGSize {
        CGSize(
            width: raw.width.isFinite ? max(raw.width, 0) : 0,
            height: raw.height.isFinite ? max(raw.height, 0) : 0
        )
    }

    static func sanitizedScale(_ raw: CGFloat) -> CGFloat {
        guard raw.isFinite else { return 0.78 }
        return min(max(raw, 0.25), maxZoomLimit)
    }

    static func sanitizedOffset(_ raw: CGSize) -> CGSize {
        CGSize(
            width: raw.width.isFinite ? min(max(raw.width, -20_000), 20_000) : 0,
            height: raw.height.isFinite ? min(max(raw.height, -20_000), 20_000) : 0
        )
    }
}

// MARK: - Hardware-Accelerated 120fps GPU Graph Stage (`TypeclassCameraState`)

enum GraphNodeRole: Int, CaseIterable, Sendable {
    case neutral = 0
    case companion = 1
    case descendant = 2
    case ancestor = 3
    case selected = 4
}

/// Pure imperative 120fps camera bridge driving the native UIKit `UIScrollView` + GPU `CALayer` viewport.
/// Strictly NOT `@Observable` — pan, inertia, pinch-zoom, and camera glides trigger ZERO SwiftUI body
/// evaluations across `TypeclassGraphStageHost`, `TypeclassGraphStageView`, `TypeclassCanvasViewport`,
/// and `floatingBottomDock`. Only the isolated `hud.zoomPercent` leaf updates on integer percentage change.
@MainActor
final class TypeclassCameraState {
    weak var hostView: TypeclassGPUGraphHostView?

    var layout: PrecomputedTypeclassLayout = .empty
    var isDetailSheetOpen: Bool = false {
        didSet {
            hostView?.isDetailSheetOpen = isDetailSheetOpen
        }
    }
    var reduceMotion: Bool = false {
        didSet {
            hostView?.reduceMotion = reduceMotion
        }
    }
    var isGraphActive: Bool = true {
        didSet {
            hostView?.isGraphActive = isGraphActive
        }
    }

    private var pendingFocusNodeId: String? = nil
    private var pendingFocusForceCenter: Bool = false

    let hud = TypeclassCameraHUDState()

    func attach(hostView: TypeclassGPUGraphHostView) {
        self.hostView = hostView
        hostView.isDetailSheetOpen = isDetailSheetOpen
        hostView.reduceMotion = reduceMotion
        hostView.isGraphActive = isGraphActive
        hostView.onZoomPercentChanged = { [weak self] pct in
            guard let self else { return }
            if self.hud.zoomPercent != pct {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    self.hud.zoomPercent = pct
                }
            }
        }
        flushPendingFocusIfPossible()
    }

    func updateZoomHUD(for targetScale: CGFloat) {
        guard targetScale.isFinite else { return }
        let clamped = min(max(targetScale, 0.25), 3.0)
        let pct = Int((clamped * 100).rounded())
        if hud.zoomPercent != pct {
            hud.zoomPercent = pct
        }
    }

    func queuePendingFocus(nodeId: String, forceCenter: Bool) {
        pendingFocusNodeId = nodeId
        pendingFocusForceCenter = forceCenter
    }

    func consumePendingFocus(for layout: PrecomputedTypeclassLayout) -> (nodeId: String, forceCenter: Bool)? {
        guard let pendingId = pendingFocusNodeId, layout.nodesById[pendingId] != nil else {
            return nil
        }
        let force = pendingFocusForceCenter
        pendingFocusNodeId = nil
        pendingFocusForceCenter = false
        return (pendingId, force)
    }

    private func flushPendingFocusIfPossible() {
        guard let hostView, hostView.hasFittedInitial,
              let pending = consumePendingFocus(for: layout) else { return }
        hostView.focusNode(pending.nodeId, forceCenter: pending.forceCenter)
    }

    func handleLayoutChange(_ newLayout: PrecomputedTypeclassLayout) {
        layout = newLayout
        guard let hostView else { return }
        if let pending = consumePendingFocus(for: newLayout) {
            hostView.applyLayoutChange(newLayout, pendingFocus: pending)
        } else {
            hostView.applyLayoutChange(newLayout, pendingFocus: nil)
        }
    }

    func fitToScreen(animated: Bool) {
        hostView?.fitToScreen(animated: animated)
    }

    func zoomBy(_ delta: CGFloat) {
        hostView?.zoomBy(delta)
    }

    func focusNode(_ nodeId: String, forceCenter: Bool) {
        guard let hostView, hostView.bounds.width > 40, hostView.bounds.height > 40,
              layout.nodesById[nodeId] != nil else {
            queuePendingFocus(nodeId: nodeId, forceCenter: forceCenter)
            return
        }
        hostView.focusNode(nodeId, forceCenter: forceCenter)
    }

    #if DEBUG
    func runDebugPanZoomSweep(completion: @escaping @MainActor () -> Void) {
        guard let hostView else {
            completion()
            return
        }
        hostView.runDebugPanZoomSweep(completion: completion)
    }
    #endif
}

// MARK: - GPU-Tiled Drafting Dot Grid Cache (256×256pt @2x CGImage Tiles for CAReplicatorLayer)

final class TypeclassDraftingTileCache: @unchecked Sendable {
    static let shared = TypeclassDraftingTileCache()

    static let tilePeriod: CGFloat = 256.0

    struct DraftingGridTiles: @unchecked Sendable {
        let minorTileCG: CGImage?
        let majorTileCG: CGImage?
    }

    private let lock = NSLock()
    private var cacheByPaletteKey: [String: DraftingGridTiles] = [:]

    private init() {}

    func hasCachedTiles(paletteKey: String) -> Bool {
        lock.lock()
        let hit = cacheByPaletteKey[paletteKey] != nil
        lock.unlock()
        return hit
    }

    func tiles(for palette: EditorialPalette) -> DraftingGridTiles {
        tiles(paletteKey: palette.cacheKey, inkColor: UIColor(palette.ink))
    }

    func prewarmTiles(paletteKey: String, inkColor: UIColor) {
        _ = tiles(paletteKey: paletteKey, inkColor: inkColor)
    }

    func tiles(paletteKey: String, inkColor: UIColor) -> DraftingGridTiles {
        lock.lock()
        if let hit = cacheByPaletteKey[paletteKey] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let built = buildTiles(inkColor: inkColor)

        lock.lock()
        if let existing = cacheByPaletteKey[paletteKey] {
            lock.unlock()
            return existing
        }
        cacheByPaletteKey[paletteKey] = built
        lock.unlock()
        return built
    }

    /// Renders two 256×256pt @ 2× standard-sRGB tiles (`minorTile` with 60 minor dots, `majorTile` with 4 major dots).
    /// Dot centers lie at `{16, 48, ..., 240}` (>= 14pt from boundaries -> zero tile seams);
    /// replicating at world origin `(-16, -16)` aligns major dots to `(128k, 128m)` and minor dots to `(32i, 32j)`.
    private func buildTiles(inkColor: UIColor) -> DraftingGridTiles {
        let tileSize = CGSize(width: Self.tilePeriod, height: Self.tilePeriod)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false
        format.preferredRange = .standard

        let minorRadius: CGFloat = 0.85
        let minorDiameter = minorRadius * 2.0
        let minorUIImage = UIGraphicsImageRenderer(size: tileSize, format: format).image { _ in
            inkColor.setFill()
            for col in 0..<8 {
                for row in 0..<8 {
                    if col % 4 == 0 && row % 4 == 0 { continue }
                    let cx = 16.0 + CGFloat(col) * 32.0
                    let cy = 16.0 + CGFloat(row) * 32.0
                    let rect = CGRect(
                        x: cx - minorRadius,
                        y: cy - minorRadius,
                        width: minorDiameter,
                        height: minorDiameter
                    )
                    UIBezierPath(ovalIn: rect).fill()
                }
            }
        }

        let majorRadius: CGFloat = 1.28
        let majorDiameter = majorRadius * 2.0
        let majorUIImage = UIGraphicsImageRenderer(size: tileSize, format: format).image { _ in
            inkColor.setFill()
            for col in stride(from: 0, to: 8, by: 4) {
                for row in stride(from: 0, to: 8, by: 4) {
                    let cx = 16.0 + CGFloat(col) * 32.0
                    let cy = 16.0 + CGFloat(row) * 32.0
                    let rect = CGRect(
                        x: cx - majorRadius,
                        y: cy - majorRadius,
                        width: majorDiameter,
                        height: majorDiameter
                    )
                    UIBezierPath(ovalIn: rect).fill()
                }
            }
        }

        return DraftingGridTiles(
            minorTileCG: minorUIImage.cgImage,
            majorTileCG: majorUIImage.cgImage
        )
    }
}

// MARK: - Thread-Safe Static + Per-Selection 120Hz World Geometry Cache

/// Separates **static world-space graph geometry** (built ONCE per `(layoutKey, fontScale)`, independent of selection)
/// from **per-node selection highlight batches** (built lazily & prewarmed off-main-thread for all 24 nodes).
/// Guarantees 0 `NSLock` calls, 0 `Path(roundedRect:)` allocations, 0 `Set.contains`, and 0 fractional typography
/// font allocations inside the 120Hz `Canvas` draw closure.
final class TypeclassCanvasRenderCache: @unchecked Sendable {
    static let shared = TypeclassCanvasRenderCache()

    struct AdjacencySnapshot: Sendable {
        let ancestors: Set<String>
        let descendants: Set<String>
        let companions: Set<String>
    }

    struct EdgeLabelSpec: Sendable {
        let text: String
        let worldPoint: CGPoint
        let pillRect: CGRect
        let pillPath: Path
    }

    struct PrecomputedClusterSpec: Sendable {
        let clusterId: String
        let labelZh: String
        let rect: CGRect
        let framePath: Path
        let tickPath: Path
        let titlePoint: CGPoint
        let headerHaloRect: CGRect
        let headerHaloPath: Path
    }

    struct RoutedEdgeGeometry: Sendable {
        let start: CGPoint
        let control1: CGPoint
        let control2: CGPoint
        let end: CGPoint
        let arrowTip: CGPoint
        let arrowLeft: CGPoint
        let arrowRight: CGPoint
        let labelCenter: CGPoint?
    }

    struct NodeTextLayoutSpec: Sendable {
        let textLeft: CGFloat
        let titleFontSize: CGFloat
        let titleCenterY: CGFloat
        let kindFontSize: CGFloat
        let kindCenterY: CGFloat
        let tagRect: CGRect?
        let tagPath: Path?
        let tagCenter: CGPoint?
    }

    struct PrecomputedNodeSpec: Sendable {
        let id: String
        let kindShort: String
        let clusterId: String
        let rect: CGRect
        let center: CGPoint
        let cardPath: Path
        let haloPath: Path
        let notchPath: Path
        let neutralText: NodeTextLayoutSpec
        let selectedText: NodeTextLayoutSpec
        let lineageNoTagText: NodeTextLayoutSpec
        let lineageWithTagText: NodeTextLayoutSpec
    }

    /// Static world-space geometry independent of `selectedNodeId` (built ONCE per layout + fontScale).
    struct StaticWorldGeometry: Sendable {
        let cacheKey: String
        let clusters: [PrecomputedClusterSpec]
        let nodes: [PrecomputedNodeSpec]
        let nodesById: [String: PrecomputedNodeSpec]
        let routedEdgesById: [String: RoutedEdgeGeometry]
        let allSuperCurves: Path
        let allSuperArrows: Path
        let allSuperLabels: [EdgeLabelSpec]
        let allConceptCurves: Path
        let allConceptArrows: Path
        let allConceptLabels: [EdgeLabelSpec]
    }

    struct OrderedNodeDrawItem: Sendable {
        let spec: PrecomputedNodeSpec
        let role: GraphNodeRole
    }

    /// Dynamic selection overlay cached per `(layoutKey, fontScale, selectedNodeId, showConceptualEdges)`.
    struct SelectionOverlayBatch: Sendable {
        let activeClusterId: String?
        let dimmedConceptCurves: Path
        let dimmedConceptArrows: Path
        let ancestorCurves: Path
        let ancestorArrows: Path
        let ancestorLabels: [EdgeLabelSpec]
        let descendantCurves: Path
        let descendantArrows: Path
        let descendantLabels: [EdgeLabelSpec]
        let conceptualActiveCurves: Path
        let conceptualActiveArrows: Path
        let conceptualActiveLabels: [EdgeLabelSpec]
        let orderedNodes: [OrderedNodeDrawItem]
    }

    private struct CubicCurveCandidate {
        let start: CGPoint
        let c1: CGPoint
        let c2: CGPoint
        let end: CGPoint
    }

    private struct CurveEvaluation {
        let score: CGFloat
        let interHeaderHits: Int
        let titleHaloHits: Int
        let nodeHits: Int
    }

    private let lock = NSLock()
    private var staticCache: [String: StaticWorldGeometry] = [:]
    private var selectionCache: [String: SelectionOverlayBatch] = [:]
    private var prewarmedKeys: Set<String> = []
    private var adjacencyById: [String: AdjacencySnapshot] = [:]

    private init() {}

    func registerAdjacency(_ map: [String: AdjacencySnapshot]) {
        guard !map.isEmpty else { return }
        lock.lock()
        adjacencyById = map
        lock.unlock()
    }

    func adjacency(for nodeId: String) -> AdjacencySnapshot? {
        lock.lock()
        let hit = adjacencyById[nodeId]
        lock.unlock()
        return hit
    }

    func prewarm(
        layout: PrecomputedTypeclassLayout,
        adjacencyById: [String: AdjacencySnapshot],
        fontScale: ReaderFontScale
    ) {
        let prewarmKey = "\(layout.layoutKey)|\(fontScale.rawValue)"
        lock.lock()
        if !adjacencyById.isEmpty {
            self.adjacencyById = adjacencyById
        }
        let inserted = prewarmedKeys.insert(prewarmKey).inserted
        lock.unlock()
        guard inserted else { return }

        let staticGeom = staticGeometry(for: layout, fontScale: fontScale)
        for node in layout.nodes {
            let adj = adjacencyById[node.id] ?? AdjacencySnapshot(ancestors: [], descendants: [], companions: [])
            _ = selectionOverlay(
                for: layout,
                staticGeometry: staticGeom,
                selectedNodeId: node.id,
                ancestors: adj.ancestors,
                descendants: adj.descendants,
                companions: adj.companions,
                showConceptualEdges: true
            )
        }
    }

    func cachedStaticGeometry(
        for layout: PrecomputedTypeclassLayout,
        fontScale: ReaderFontScale
    ) -> StaticWorldGeometry? {
        let key = "\(layout.layoutKey)|\(fontScale.rawValue)"
        lock.lock()
        let hit = staticCache[key]
        lock.unlock()
        return hit
    }

    func cachedSelectionOverlay(
        staticGeometryKey: String,
        selectedNodeId: String?,
        showConceptualEdges: Bool
    ) -> SelectionOverlayBatch? {
        let key = "\(staticGeometryKey)|\(selectedNodeId ?? "none")|\(showConceptualEdges ? 1 : 0)"
        lock.lock()
        let hit = selectionCache[key]
        lock.unlock()
        return hit
    }

    func staticGeometry(
        for layout: PrecomputedTypeclassLayout,
        fontScale: ReaderFontScale
    ) -> StaticWorldGeometry {
        let key = "\(layout.layoutKey)|\(fontScale.rawValue)"
        lock.lock()
        if let hit = staticCache[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let built = Self.buildStaticGeometry(key: key, layout: layout, fontScale: fontScale)

        lock.lock()
        if staticCache.count >= 24 {
            staticCache.removeAll(keepingCapacity: true)
        }
        staticCache[key] = built
        lock.unlock()
        return built
    }

    func selectionOverlay(
        for layout: PrecomputedTypeclassLayout,
        staticGeometry: StaticWorldGeometry,
        selectedNodeId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        showConceptualEdges: Bool
    ) -> SelectionOverlayBatch {
        let key = "\(staticGeometry.cacheKey)|\(selectedNodeId ?? "none")|\(showConceptualEdges ? 1 : 0)"
        lock.lock()
        if let hit = selectionCache[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let built = Self.buildSelectionOverlay(
            layout: layout,
            staticGeometry: staticGeometry,
            selectedNodeId: selectedNodeId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges
        )

        lock.lock()
        if selectionCache.count >= 96 {
            selectionCache.removeAll(keepingCapacity: true)
        }
        selectionCache[key] = built
        lock.unlock()
        return built
    }

    // MARK: - Pure Thread-Safe World Geometry Builders (Typographic Metrics)

    private static func baseTitleFontSize(for fontScale: ReaderFontScale) -> CGFloat {
        switch fontScale {
        case .compact: return 13.0
        case .standard: return 13.8
        case .large: return 14.6
        }
    }

    private static func baseKindFontSize(for fontScale: ReaderFontScale) -> CGFloat {
        switch fontScale {
        case .compact: return 10.8
        case .standard: return 11.5
        case .large: return 12.2
        }
    }

    private static func measureMonospacedUnit(text: String, weight: UIFont.Weight) -> (widthPerPt: CGFloat, heightPerPt: CGFloat) {
        let refSize: CGFloat = 20.0
        let font = UIFont.monospacedSystemFont(ofSize: refSize, weight: weight)
        let attr = NSAttributedString(string: text, attributes: [.font: font])
        let bounds = attr.boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let width = ceil(bounds.width)
        let height = max(ceil(bounds.height), font.lineHeight, refSize * 1.15)
        return (
            widthPerPt: max(width / refSize, 0.2),
            heightPerPt: max(height / refSize, 0.5)
        )
    }

    private static func buildEdgeLabelSpec(text: String, at worldPoint: CGPoint, isHighlighted: Bool) -> EdgeLabelSpec {
        let fontSize: CGFloat = 9.8
        let unit = measureMonospacedUnit(text: text, weight: isHighlighted ? .semibold : .medium)
        let measuredW = unit.widthPerPt * fontSize * 1.04
        let measuredH = unit.heightPerPt * fontSize
        let pillW = measuredW + 15.0
        let pillH = measuredH + 6.4
        let pillRect = CGRect(
            x: worldPoint.x - pillW * 0.5,
            y: worldPoint.y - pillH * 0.5,
            width: pillW,
            height: pillH
        )
        return EdgeLabelSpec(
            text: text,
            worldPoint: worldPoint,
            pillRect: pillRect,
            pillPath: Path(roundedRect: pillRect, cornerRadius: pillH * 0.5)
        )
    }

    private static func appendRoutedCurve(of geom: RoutedEdgeGeometry, to path: inout Path) {
        path.move(to: geom.start)
        path.addCurve(to: geom.end, control1: geom.control1, control2: geom.control2)
    }

    private static func appendRoutedArrow(of geom: RoutedEdgeGeometry, to path: inout Path) {
        path.move(to: geom.arrowTip)
        path.addLine(to: geom.arrowLeft)
        path.addLine(to: geom.arrowRight)
        path.closeSubpath()
    }

    private static func cubicPoint(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint, t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        let uu = u * u
        let tt = t * t
        let uuu = uu * u
        let ttt = tt * t
        return CGPoint(
            x: uuu * start.x + 3.0 * uu * t * c1.x + 3.0 * u * tt * c2.x + ttt * end.x,
            y: uuu * start.y + 3.0 * uu * t * c1.y + 3.0 * u * tt * c2.y + ttt * end.y
        )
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

    // MARK: - Corridor-Aware Conceptual Edge Router

    /// Detects whenever a cross-cluster conceptual cubic Bézier curve (such as `Monad -> Comonad`)
    /// intersects the top `34pt` header band of any intermediate cluster box (e.g. `traversal-dual`)
    /// or any cluster title halo, and smoothly biases the curve & label pill through the open
    /// inter-cluster corridor with zero text or card collisions.
    private static func buildRoutedEdges(
        layout: PrecomputedTypeclassLayout,
        clusters: [PrecomputedClusterSpec]
    ) -> [String: RoutedEdgeGeometry] {
        let clusterById = Dictionary(uniqueKeysWithValues: clusters.map { ($0.clusterId, $0) })
        let headerBandById: [String: CGRect] = Dictionary(uniqueKeysWithValues: clusters.map { spec in
            (spec.clusterId, CGRect(x: spec.rect.minX, y: spec.rect.minY, width: spec.rect.width, height: 34.0))
        })

        var placedLabels: [CGRect] = []
        for item in layout.edges where item.isSuperclass {
            if let text = item.labelText, let pt = item.labelCenter {
                let w = max(56, CGFloat(text.count) * 11.0 + 16)
                placedLabels.append(CGRect(x: pt.x - w * 0.5, y: pt.y - 10.5, width: w, height: 21.0))
            }
        }

        var result: [String: RoutedEdgeGeometry] = [:]
        result.reserveCapacity(layout.edges.count)

        for item in layout.edges {
            guard !item.isSuperclass,
                  let src = layout.nodesById[item.edge.from],
                  let dst = layout.nodesById[item.edge.to],
                  src.node.cluster != dst.node.cluster,
                  let srcCluster = clusterById[src.node.cluster],
                  let dstCluster = clusterById[dst.node.cluster] else {
                result[item.id] = defaultRoutedGeometry(for: item)
                continue
            }

            let baseCurve = CubicCurveCandidate(
                start: item.start,
                c1: item.control1,
                c2: item.control2,
                end: item.end
            )
            let baseEval = evaluateCurve(
                baseCurve,
                srcId: src.id,
                dstId: dst.id,
                srcClusterId: srcCluster.clusterId,
                dstClusterId: dstCluster.clusterId,
                layout: layout,
                clusters: clusters,
                headerBandById: headerBandById
            )

            let labelHitsHeader = labelIntersectsClusterHeader(
                item: item,
                srcClusterId: srcCluster.clusterId,
                dstClusterId: dstCluster.clusterId,
                clusters: clusters,
                headerBandById: headerBandById
            )

            guard baseEval.interHeaderHits > 0 || baseEval.titleHaloHits > 0 || labelHitsHeader else {
                if let label = item.labelText, let pt = item.labelCenter {
                    let estW = max(58, CGFloat(label.count) * 11.5 + 18)
                    placedLabels.append(CGRect(x: pt.x - estW * 0.5, y: pt.y - 11, width: estW, height: 22))
                }
                result[item.id] = defaultRoutedGeometry(for: item)
                continue
            }

            let offendingClusters = findOffendingClusters(
                for: item,
                srcClusterId: srcCluster.clusterId,
                dstClusterId: dstCluster.clusterId,
                clusters: clusters,
                headerBandById: headerBandById
            )
            let candidates = buildCorridorCandidates(
                for: item,
                dst: dst,
                srcCluster: srcCluster,
                dstCluster: dstCluster,
                offendingClusters: offendingClusters
            )

            var bestCand = candidates[0]
            var bestScore = baseEval.score
            for cand in candidates.dropFirst() {
                let eval = evaluateCurve(
                    cand,
                    srcId: src.id,
                    dstId: dst.id,
                    srcClusterId: srcCluster.clusterId,
                    dstClusterId: dstCluster.clusterId,
                    layout: layout,
                    clusters: clusters,
                    headerBandById: headerBandById
                )
                if eval.score < bestScore {
                    bestScore = eval.score
                    bestCand = cand
                }
            }

            let tangent = CGVector(dx: bestCand.end.x - bestCand.c2.x, dy: bestCand.end.y - bestCand.c2.y)
            let arrow = makeArrowVertices(at: bestCand.end, direction: tangent, size: 8.0)
            let newLabelCenter: CGPoint? = item.labelText.map { text in
                chooseOpenLabelPoint(
                    text: text,
                    curve: bestCand,
                    layout: layout,
                    clusters: clusters,
                    headerBandById: headerBandById,
                    placedLabels: &placedLabels
                )
            }

            result[item.id] = RoutedEdgeGeometry(
                start: bestCand.start,
                control1: bestCand.c1,
                control2: bestCand.c2,
                end: bestCand.end,
                arrowTip: arrow.tip,
                arrowLeft: arrow.left,
                arrowRight: arrow.right,
                labelCenter: newLabelCenter
            )
        }

        return result
    }

    private static func defaultRoutedGeometry(for item: PrecomputedTypeclassEdge) -> RoutedEdgeGeometry {
        RoutedEdgeGeometry(
            start: item.start,
            control1: item.control1,
            control2: item.control2,
            end: item.end,
            arrowTip: item.arrowTip,
            arrowLeft: item.arrowLeft,
            arrowRight: item.arrowRight,
            labelCenter: item.labelCenter
        )
    }

    private static func evaluateCurve(
        _ curve: CubicCurveCandidate,
        srcId: String,
        dstId: String,
        srcClusterId: String,
        dstClusterId: String,
        layout: PrecomputedTypeclassLayout,
        clusters: [PrecomputedClusterSpec],
        headerBandById: [String: CGRect]
    ) -> CurveEvaluation {
        var interHeaderHits = 0
        var titleHaloHits = 0
        var nodeHits = 0
        var oobHits = 0
        var curveLength: CGFloat = 0
        var prev = curve.start
        let canvasBounds = CGRect(origin: .zero, size: layout.canvasSize).insetBy(dx: 10, dy: 10)

        for step in 1...27 {
            let t = CGFloat(step) / 28.0
            let pt = cubicPoint(start: curve.start, c1: curve.c1, c2: curve.c2, end: curve.end, t: t)
            curveLength += hypot(pt.x - prev.x, pt.y - prev.y)
            prev = pt

            if !canvasBounds.contains(pt) {
                oobHits += 1
            }
            for node in layout.nodes where node.id != srcId && node.id != dstId {
                if node.rect.insetBy(dx: -7, dy: -7).contains(pt) {
                    nodeHits += 1
                    break
                }
            }
            for cluster in clusters {
                if cluster.clusterId != srcClusterId && cluster.clusterId != dstClusterId,
                   let band = headerBandById[cluster.clusterId],
                   band.insetBy(dx: -3, dy: -3).contains(pt) {
                    interHeaderHits += 1
                    break
                }
            }
            for cluster in clusters {
                if cluster.headerHaloRect.insetBy(dx: -5, dy: -5).contains(pt) {
                    titleHaloHits += 1
                    break
                }
            }
        }

        let score = CGFloat(interHeaderHits) * 1200.0
            + CGFloat(titleHaloHits) * 800.0
            + CGFloat(nodeHits) * 240.0
            + CGFloat(oobHits) * 600.0
            + curveLength * 0.02
        return CurveEvaluation(
            score: score,
            interHeaderHits: interHeaderHits,
            titleHaloHits: titleHaloHits,
            nodeHits: nodeHits
        )
    }

    private static func labelIntersectsClusterHeader(
        item: PrecomputedTypeclassEdge,
        srcClusterId: String,
        dstClusterId: String,
        clusters: [PrecomputedClusterSpec],
        headerBandById: [String: CGRect]
    ) -> Bool {
        guard let label = item.labelText, let pt = item.labelCenter else { return false }
        let estW = max(58, CGFloat(label.count) * 11.5 + 18)
        let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - 11, width: estW, height: 22)
        return clusters.contains {
            $0.headerHaloRect.insetBy(dx: -4, dy: -4).intersects(rect)
                || (($0.clusterId != srcClusterId && $0.clusterId != dstClusterId)
                    && (headerBandById[$0.clusterId]?.intersects(rect) ?? false))
        }
    }

    private static func findOffendingClusters(
        for item: PrecomputedTypeclassEdge,
        srcClusterId: String,
        dstClusterId: String,
        clusters: [PrecomputedClusterSpec],
        headerBandById: [String: CGRect]
    ) -> [PrecomputedClusterSpec] {
        var offending: [PrecomputedClusterSpec] = []
        for cluster in clusters where cluster.clusterId != srcClusterId && cluster.clusterId != dstClusterId {
            guard let band = headerBandById[cluster.clusterId] else { continue }
            for step in 1...23 {
                let pt = cubicPoint(
                    start: item.start,
                    c1: item.control1,
                    c2: item.control2,
                    end: item.end,
                    t: CGFloat(step) / 24.0
                )
                if band.insetBy(dx: -4, dy: -4).contains(pt) {
                    offending.append(cluster)
                    break
                }
            }
        }
        return offending
    }

    private static func buildCorridorCandidates(
        for item: PrecomputedTypeclassEdge,
        dst: PrecomputedTypeclassNode,
        srcCluster: PrecomputedClusterSpec,
        dstCluster: PrecomputedClusterSpec,
        offendingClusters: [PrecomputedClusterSpec]
    ) -> [CubicCurveCandidate] {
        var endOptions: [CGPoint] = [item.end]
        if dst.rect.minY - dstCluster.rect.minY < 64.0 {
            endOptions.append(CGPoint(x: dst.rect.minX + dst.rect.width * 0.22, y: dst.rect.minY))
            endOptions.append(CGPoint(x: dst.rect.minX + dst.rect.width * 0.78, y: dst.rect.minY))
        }

        var candidates: [CubicCurveCandidate] = [
            CubicCurveCandidate(start: item.start, c1: item.control1, c2: item.control2, end: item.end)
        ]

        for candEnd in endOptions {
            for offending in offendingClusters {
                let corridorX: CGFloat = srcCluster.rect.maxX < offending.rect.minX
                    ? (srcCluster.rect.maxX + offending.rect.minX) * 0.5
                    : (offending.rect.minX - 19.0)
                let corridorYBelow: CGFloat = offending.rect.maxY < dstCluster.rect.minY
                    ? (offending.rect.maxY + dstCluster.rect.minY) * 0.5
                    : (offending.rect.maxY + 19.0)
                let corridorYAbove: CGFloat = offending.rect.minY - 19.0

                // Below/left inter-cluster channel (primary clean corridor for Monad -> Comonad around traversal-dual)
                for biasY in [CGFloat(24), 48, 70] {
                    candidates.append(CubicCurveCandidate(
                        start: item.start,
                        c1: CGPoint(x: corridorX, y: corridorYBelow + biasY),
                        c2: CGPoint(x: candEnd.x - 38.0, y: corridorYBelow - 13.0),
                        end: candEnd
                    ))
                    candidates.append(CubicCurveCandidate(
                        start: item.start,
                        c1: CGPoint(x: corridorX, y: corridorYBelow + biasY),
                        c2: CGPoint(x: corridorX + 120.0, y: corridorYBelow),
                        end: candEnd
                    ))
                }

                // Upper inter-cluster corridor arcing cleanly above offending header band
                candidates.append(CubicCurveCandidate(
                    start: item.start,
                    c1: CGPoint(x: item.start.x - 90.0, y: corridorYAbove),
                    c2: CGPoint(x: corridorX, y: corridorYAbove),
                    end: candEnd
                ))
                candidates.append(CubicCurveCandidate(
                    start: item.start,
                    c1: CGPoint(x: corridorX, y: corridorYAbove),
                    c2: CGPoint(x: corridorX, y: candEnd.y - 40.0),
                    end: candEnd
                ))
            }

            // Above-destination-cluster channel clearing destination title halo
            let dstAboveY = dstCluster.rect.minY - 19.0
            for dxBias in [CGFloat(0), 70, 140] {
                candidates.append(CubicCurveCandidate(
                    start: item.start,
                    c1: CGPoint(x: item.start.x + dxBias, y: dstAboveY),
                    c2: CGPoint(x: candEnd.x, y: dstAboveY - 12.0),
                    end: candEnd
                ))
            }

            // Normal-offset sweeps
            let dx = candEnd.x - item.start.x
            let dy = candEnd.y - item.start.y
            let len = max(hypot(dx, dy), 1)
            let nx = -dy / len
            let ny = dx / len
            for mag in [CGFloat(70), 120, 175] {
                for sign in [CGFloat(1), -1] {
                    candidates.append(CubicCurveCandidate(
                        start: item.start,
                        c1: CGPoint(x: item.control1.x + nx * mag * sign, y: item.control1.y + ny * mag * sign),
                        c2: CGPoint(x: item.control2.x + nx * mag * sign, y: item.control2.y + ny * mag * sign),
                        end: candEnd
                    ))
                }
            }
        }

        return candidates
    }

    private static func chooseOpenLabelPoint(
        text: String,
        curve: CubicCurveCandidate,
        layout: PrecomputedTypeclassLayout,
        clusters: [PrecomputedClusterSpec],
        headerBandById: [String: CGRect],
        placedLabels: inout [CGRect]
    ) -> CGPoint {
        let estW = max(58, CGFloat(text.count) * 11.5 + 18)
        let estH: CGFloat = 22
        let candidateTs: [CGFloat] = [0.52, 0.48, 0.58, 0.42, 0.64, 0.36, 0.70]
        let normalOffsets: [CGFloat] = [0, -14, 14, -26, 26]
        let dx = curve.end.x - curve.start.x
        let dy = curve.end.y - curve.start.y
        let len = max(hypot(dx, dy), 1)
        let nx = -dy / len
        let ny = dx / len

        for t in candidateTs {
            let base = cubicPoint(start: curve.start, c1: curve.c1, c2: curve.c2, end: curve.end, t: t)
            for off in normalOffsets {
                let pt = CGPoint(x: base.x + nx * off, y: base.y + ny * off)
                let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - estH * 0.5, width: estW, height: estH)
                let hitsNode = layout.nodes.contains { $0.rect.insetBy(dx: -6, dy: -6).intersects(rect) }
                let hitsHeader = clusters.contains {
                    $0.headerHaloRect.insetBy(dx: -6, dy: -6).intersects(rect)
                        || (headerBandById[$0.clusterId]?.insetBy(dx: -2, dy: -2).intersects(rect) ?? false)
                }
                let hitsLabel = placedLabels.contains { $0.insetBy(dx: -4, dy: -4).intersects(rect) }
                if !hitsNode && !hitsHeader && !hitsLabel {
                    placedLabels.append(rect)
                    return pt
                }
            }
        }

        let fallback = cubicPoint(start: curve.start, c1: curve.c1, c2: curve.c2, end: curve.end, t: 0.52)
        placedLabels.append(CGRect(x: fallback.x - estW * 0.5, y: fallback.y - estH * 0.5, width: estW, height: estH))
        return fallback
    }

    // MARK: - Static World Geometry Assembly

    private static func buildStaticGeometry(
        key: String,
        layout: PrecomputedTypeclassLayout,
        fontScale: ReaderFontScale
    ) -> StaticWorldGeometry {
        let clusters = buildClusterSpecs(layout: layout)
        let routedEdgesById = buildRoutedEdges(layout: layout, clusters: clusters)
        let edgeBatches = buildStaticEdgeBatches(layout: layout, routedEdgesById: routedEdgesById)
        let (nodes, nodesById) = buildNodeSpecs(layout: layout, fontScale: fontScale)

        return StaticWorldGeometry(
            cacheKey: key,
            clusters: clusters,
            nodes: nodes,
            nodesById: nodesById,
            routedEdgesById: routedEdgesById,
            allSuperCurves: edgeBatches.superCurves,
            allSuperArrows: edgeBatches.superArrows,
            allSuperLabels: edgeBatches.superLabels,
            allConceptCurves: edgeBatches.conceptCurves,
            allConceptArrows: edgeBatches.conceptArrows,
            allConceptLabels: edgeBatches.conceptLabels
        )
    }

    /// Precomputes cluster frames, ticks & 4pt-padded opaque header halo pill world paths.
    private static func buildClusterSpecs(layout: PrecomputedTypeclassLayout) -> [PrecomputedClusterSpec] {
        let clusterTitleFont = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        return layout.clusters.map { clusterItem in
            let rect = clusterItem.rect
            let corner = min(StudioRadius.lg, min(rect.width, rect.height) * 0.5)
            let framePath = Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
            let tickRect = CGRect(x: rect.minX + 16.0, y: rect.minY + 15.5, width: 2.5, height: 12.0)
            let tickPath = Path(roundedRect: tickRect, cornerRadius: 1.25)
            let titlePoint = CGPoint(x: rect.minX + 25.0, y: rect.minY + 21.5)

            let measuredTitle = (clusterItem.cluster.labelZh as NSString).size(withAttributes: [.font: clusterTitleFont])
            let haloMinX = rect.minX + 12.0 // 4pt left of tick at minX + 16
            let haloMaxX = min(rect.maxX - 10.0, titlePoint.x + ceil(measuredTitle.width) + 6.0)
            let haloHeight = max(22.0, ceil(measuredTitle.height) + 8.0) // 4pt vertical padding top & bottom
            let haloMinY = max(rect.minY + 4.0, titlePoint.y - haloHeight * 0.5)
            let headerHaloRect = CGRect(
                x: haloMinX,
                y: haloMinY,
                width: max(28.0, haloMaxX - haloMinX),
                height: haloHeight
            )
            let headerHaloPath = Path(roundedRect: headerHaloRect, cornerRadius: StudioRadius.xs, style: .continuous)

            return PrecomputedClusterSpec(
                clusterId: clusterItem.cluster.id,
                labelZh: clusterItem.cluster.labelZh,
                rect: rect,
                framePath: framePath,
                tickPath: tickPath,
                titlePoint: titlePoint,
                headerHaloRect: headerHaloRect,
                headerHaloPath: headerHaloPath
            )
        }
    }

    private struct StaticEdgeBatches {
        let superCurves: Path
        let superArrows: Path
        let superLabels: [EdgeLabelSpec]
        let conceptCurves: Path
        let conceptArrows: Path
        let conceptLabels: [EdgeLabelSpec]
    }

    private static func buildStaticEdgeBatches(
        layout: PrecomputedTypeclassLayout,
        routedEdgesById: [String: RoutedEdgeGeometry]
    ) -> StaticEdgeBatches {
        var allSuperCurves = Path()
        var allSuperArrows = Path()
        var allSuperLabels: [EdgeLabelSpec] = []
        var allConceptCurves = Path()
        var allConceptArrows = Path()
        var allConceptLabels: [EdgeLabelSpec] = []

        for item in layout.edges {
            let geom = routedEdgesById[item.id] ?? defaultRoutedGeometry(for: item)
            if item.isSuperclass {
                appendRoutedCurve(of: geom, to: &allSuperCurves)
                appendRoutedArrow(of: geom, to: &allSuperArrows)
                if let label = item.labelText, let pt = geom.labelCenter {
                    allSuperLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: false))
                }
            } else {
                appendRoutedCurve(of: geom, to: &allConceptCurves)
                appendRoutedArrow(of: geom, to: &allConceptArrows)
                if let label = item.labelText, let pt = geom.labelCenter {
                    allConceptLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: false))
                }
            }
        }

        return StaticEdgeBatches(
            superCurves: allSuperCurves,
            superArrows: allSuperArrows,
            superLabels: allSuperLabels,
            conceptCurves: allConceptCurves,
            conceptArrows: allConceptArrows,
            conceptLabels: allConceptLabels
        )
    }

    /// Precomputes all 28 node cards, halo rings, left notches & constant world-space text layouts.
    private static func buildNodeSpecs(
        layout: PrecomputedTypeclassLayout,
        fontScale: ReaderFontScale
    ) -> ([PrecomputedNodeSpec], [String: PrecomputedNodeSpec]) {
        let desiredTitleSize = baseTitleFontSize(for: fontScale)
        let desiredKindSize = baseKindFontSize(for: fontScale)
        let tagFontSize: CGFloat = 8.4
        let tagUnit = measureMonospacedUnit(text: "超类", weight: .semibold)
        let tagPillSize = CGSize(
            width: tagUnit.widthPerPt * tagFontSize * 1.04 + 8.5,
            height: tagUnit.heightPerPt * tagFontSize + 3.2
        )

        var nodes: [PrecomputedNodeSpec] = []
        nodes.reserveCapacity(layout.nodes.count)
        var nodesById: [String: PrecomputedNodeSpec] = [:]
        nodesById.reserveCapacity(layout.nodes.count)

        for item in layout.nodes {
            let rect = item.rect
            let cornerRadius = min(StudioRadius.sm, min(rect.width, rect.height) * 0.5)
            let cardPath = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
            let haloRect = rect.insetBy(dx: -3.6, dy: -3.6)
            let haloPath = Path(roundedRect: haloRect, cornerRadius: cornerRadius + 3.6, style: .continuous)

            let notchW: CGFloat = 3.0
            let notchH = min(rect.height * 0.52, 28.0)
            let notchRect = CGRect(
                x: rect.minX + 9.5,
                y: rect.midY - notchH * 0.5,
                width: notchW,
                height: notchH
            )
            let notchPath = Path(roundedRect: notchRect, cornerRadius: notchW * 0.5)

            let titleSemiUnit = measureMonospacedUnit(text: item.node.id, weight: .semibold)
            let titleBoldUnit = measureMonospacedUnit(text: item.node.id, weight: .bold)
            let kindUnit = measureMonospacedUnit(text: item.node.kindShort, weight: .medium)

            let spec = PrecomputedNodeSpec(
                id: item.node.id,
                kindShort: item.node.kindShort,
                clusterId: item.node.cluster,
                rect: rect,
                center: item.center,
                cardPath: cardPath,
                haloPath: haloPath,
                notchPath: notchPath,
                neutralText: buildNodeTextLayout(
                    rect: rect,
                    notchW: notchW,
                    hasNotch: false,
                    includeTag: false,
                    titleUnit: titleSemiUnit,
                    kindUnit: kindUnit,
                    desiredTitleSize: desiredTitleSize,
                    desiredKindSize: desiredKindSize,
                    tagPillSize: tagPillSize
                ),
                selectedText: buildNodeTextLayout(
                    rect: rect,
                    notchW: notchW,
                    hasNotch: true,
                    includeTag: false,
                    titleUnit: titleBoldUnit,
                    kindUnit: kindUnit,
                    desiredTitleSize: desiredTitleSize,
                    desiredKindSize: desiredKindSize,
                    tagPillSize: tagPillSize
                ),
                lineageNoTagText: buildNodeTextLayout(
                    rect: rect,
                    notchW: notchW,
                    hasNotch: true,
                    includeTag: false,
                    titleUnit: titleSemiUnit,
                    kindUnit: kindUnit,
                    desiredTitleSize: desiredTitleSize,
                    desiredKindSize: desiredKindSize,
                    tagPillSize: tagPillSize
                ),
                lineageWithTagText: buildNodeTextLayout(
                    rect: rect,
                    notchW: notchW,
                    hasNotch: true,
                    includeTag: true,
                    titleUnit: titleSemiUnit,
                    kindUnit: kindUnit,
                    desiredTitleSize: desiredTitleSize,
                    desiredKindSize: desiredKindSize,
                    tagPillSize: tagPillSize
                )
            )
            nodes.append(spec)
            nodesById[spec.id] = spec
        }

        return (nodes, nodesById)
    }

    private static func buildNodeTextLayout(
        rect: CGRect,
        notchW: CGFloat,
        hasNotch: Bool,
        includeTag: Bool,
        titleUnit: (widthPerPt: CGFloat, heightPerPt: CGFloat),
        kindUnit: (widthPerPt: CGFloat, heightPerPt: CGFloat),
        desiredTitleSize: CGFloat,
        desiredKindSize: CGFloat,
        tagPillSize: CGSize
    ) -> NodeTextLayoutSpec {
        let padLeft: CGFloat = hasNotch ? 9.5 : 11.5
        let padRight: CGFloat = 9.5
        let textLeft = rect.minX + padLeft + (hasNotch ? (notchW + 7.0) : 0)
        let textRight = rect.maxX - padRight
        let availableWidth = max(24.0, textRight - textLeft)
        let reservedTagWidth: CGFloat = includeTag ? (tagPillSize.width + 4.0) : 0
        let titleMaxWidth = max(20.0, availableWidth - reservedTagWidth)

        let measuredTitleW = titleUnit.widthPerPt * desiredTitleSize
        let fittedTitleSize: CGFloat = measuredTitleW > titleMaxWidth
            ? max(6.0, desiredTitleSize * max(0.68, (titleMaxWidth / max(measuredTitleW, 1)) * 0.975))
            : desiredTitleSize
        let titleHeight = titleUnit.heightPerPt * fittedTitleSize

        let measuredKindW = kindUnit.widthPerPt * desiredKindSize
        let fittedKindSize: CGFloat = measuredKindW > availableWidth
            ? max(6.0, desiredKindSize * max(0.66, (availableWidth / max(measuredKindW, 1)) * 0.975))
            : desiredKindSize
        let kindHeight = kindUnit.heightPerPt * fittedKindSize

        let rowSpacing: CGFloat = 2.4
        let totalTextH = titleHeight + rowSpacing + kindHeight
        let textTop = rect.midY - totalTextH * 0.5
        let titleCenterY = textTop + titleHeight * 0.5
        let kindCenterY = textTop + titleHeight + rowSpacing + kindHeight * 0.5

        let tagRect: CGRect?
        let tagPath: Path?
        let tagCenter: CGPoint?
        if includeTag {
            let r = CGRect(
                x: textRight - tagPillSize.width,
                y: titleCenterY - tagPillSize.height * 0.5,
                width: tagPillSize.width,
                height: tagPillSize.height
            )
            tagRect = r
            tagPath = Path(roundedRect: r, cornerRadius: tagPillSize.height * 0.5)
            tagCenter = CGPoint(x: r.midX, y: r.midY)
        } else {
            tagRect = nil
            tagPath = nil
            tagCenter = nil
        }

        return NodeTextLayoutSpec(
            textLeft: textLeft,
            titleFontSize: fittedTitleSize,
            titleCenterY: titleCenterY,
            kindFontSize: fittedKindSize,
            kindCenterY: kindCenterY,
            tagRect: tagRect,
            tagPath: tagPath,
            tagCenter: tagCenter
        )
    }

    private static func buildSelectionOverlay(
        layout: PrecomputedTypeclassLayout,
        staticGeometry: StaticWorldGeometry,
        selectedNodeId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        showConceptualEdges: Bool
    ) -> SelectionOverlayBatch {
        var dimmedConceptCurves = Path()
        var dimmedConceptArrows = Path()

        var ancestorCurves = Path()
        var ancestorArrows = Path()
        var ancestorLabels: [EdgeLabelSpec] = []

        var descendantCurves = Path()
        var descendantArrows = Path()
        var descendantLabels: [EdgeLabelSpec] = []

        var conceptualActiveCurves = Path()
        var conceptualActiveArrows = Path()
        var conceptualActiveLabels: [EdgeLabelSpec] = []

        if let selectedId = selectedNodeId {
            for item in layout.edges {
                let geom = staticGeometry.routedEdgesById[item.id] ?? defaultRoutedGeometry(for: item)
                let from = item.edge.from
                let to = item.edge.to
                if item.isSuperclass {
                    if (from == selectedId || ancestors.contains(from)) && (to == selectedId || ancestors.contains(to)) {
                        appendRoutedCurve(of: geom, to: &ancestorCurves)
                        appendRoutedArrow(of: geom, to: &ancestorArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            ancestorLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    } else if (from == selectedId || descendants.contains(from)) && (to == selectedId || descendants.contains(to)) {
                        appendRoutedCurve(of: geom, to: &descendantCurves)
                        appendRoutedArrow(of: geom, to: &descendantArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            descendantLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    }
                } else if showConceptualEdges {
                    if from == selectedId || to == selectedId {
                        appendRoutedCurve(of: geom, to: &conceptualActiveCurves)
                        appendRoutedArrow(of: geom, to: &conceptualActiveArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            conceptualActiveLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    } else {
                        appendRoutedCurve(of: geom, to: &dimmedConceptCurves)
                        appendRoutedArrow(of: geom, to: &dimmedConceptArrows)
                    }
                }
            }
        } else if showConceptualEdges {
            dimmedConceptCurves = staticGeometry.allConceptCurves
            dimmedConceptArrows = staticGeometry.allConceptArrows
        }

        // Pre-sort all 24 nodes into exact z-draw order ONCE per selection (zero 5-pass loops or Set.contains at 120Hz!)
        var buckets: [[OrderedNodeDrawItem]] = Array(repeating: [], count: GraphNodeRole.allCases.count)
        for spec in staticGeometry.nodes {
            let role: GraphNodeRole
            if spec.id == selectedNodeId {
                role = .selected
            } else if ancestors.contains(spec.id) {
                role = .ancestor
            } else if descendants.contains(spec.id) {
                role = .descendant
            } else if companions.contains(spec.id) {
                role = .companion
            } else {
                role = .neutral
            }
            buckets[role.rawValue].append(OrderedNodeDrawItem(spec: spec, role: role))
        }
        var orderedNodes: [OrderedNodeDrawItem] = []
        orderedNodes.reserveCapacity(staticGeometry.nodes.count)
        for bucket in buckets {
            orderedNodes.append(contentsOf: bucket)
        }

        let activeClusterId = selectedNodeId.flatMap { staticGeometry.nodesById[$0]?.clusterId }

        return SelectionOverlayBatch(
            activeClusterId: activeClusterId,
            dimmedConceptCurves: dimmedConceptCurves,
            dimmedConceptArrows: dimmedConceptArrows,
            ancestorCurves: ancestorCurves,
            ancestorArrows: ancestorArrows,
            ancestorLabels: ancestorLabels,
            descendantCurves: descendantCurves,
            descendantArrows: descendantArrows,
            descendantLabels: descendantLabels,
            conceptualActiveCurves: conceptualActiveCurves,
            conceptualActiveArrows: conceptualActiveArrows,
            conceptualActiveLabels: conceptualActiveLabels,
            orderedNodes: orderedNodes
        )
    }
}
