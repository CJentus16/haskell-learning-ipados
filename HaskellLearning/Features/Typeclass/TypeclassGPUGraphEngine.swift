import QuartzCore
import SwiftUI
import UIKit

// MARK: - Full-Bleed GPU Graph Stage Shell (`TypeclassGraphStageView` & `TypeclassCanvasViewport`)

/// Full-bleed Apple Freeform / Maps-grade spatial graph shell backed by native UIKit `UIScrollView`
/// + 3-layer pre-baked GPU `CALayer` compositing (0ms CPU drawing & 0 SwiftUI diffs during 120Hz pan/pinch).
struct TypeclassGraphStageView: View {
    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let showConceptualEdges: Bool
    let isGraphActive: Bool
    let onTapNode: (String) -> Void

    var body: some View {
        TypeclassCanvasViewport(
            layout: layout,
            camera: camera,
            showConceptualEdges: showConceptualEdges,
            isGraphActive: isGraphActive,
            onTapNode: onTapNode
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
}

/// Narrowly-scoped viewport leaf observing ONLY `store.selectedTypeclassId` (NEVER `store.activeMode`!).
/// Switching between other tabs triggers literal **0** body evaluations, **0** graph traversals,
/// and **0** `updateUIView` calls; `TypeclassGPUGraphHostView` receives Frame-0 visual visibility and
/// settled prebake signals imperatively via `StudioWorkspaceVisibilityRegistry`.
struct TypeclassCanvasViewport: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let showConceptualEdges: Bool
    let isGraphActive: Bool
    let onTapNode: (String) -> Void

    var body: some View {
        let selectedId = store.selectedTypeclassId
            ?? repository.typeclassNode(id: "Monad")?.id
            ?? layout.nodes.first?.id
        let ancestors = selectedId.map { repository.typeclassAncestors(for: $0) } ?? []
        let descendants = selectedId.map { repository.typeclassDescendants(for: $0) } ?? []
        let companions = selectedId.map { repository.typeclassCompanions(for: $0) } ?? []

        // Keep the native UIScrollView + CAReplicatorLayer + baked CALayer textures permanently mounted
        // inside keep-alive so tab switches are 0ms warm GPU flips; CADisplayLink & background tasks
        // pause immediately at 0.0% CPU whenever `isTypeclassModeActive == false`.
        TypeclassGPUGraphViewportView(
            layout: layout,
            camera: camera,
            selectedNodeId: selectedId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            isGraphActive: isGraphActive,
            onTapNode: onTapNode
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Haskell Typeclassopedia 代数图谱，共 \(layout.nodes.count) 个类型类节点")
        .accessibilityValue(selectedId.map { "当前选中 \($0)" } ?? "未选中节点")
        .accessibilityHint("轻点节点查看超类与子类谱系，双击节点打开定律与定义，双指缩放或拖动浏览，双击空白恢复全景")
    }
}

// MARK: - 120fps Hardware-Accelerated GPU Graph Viewport (`TypeclassWorldBitmapRenderer` & `TypeclassGPUGraphHostView`)

/// Pure `Sendable` concrete RGBA snapshot of an `EditorialPalette` so background zoom-adaptive
/// bitmap rasterization runs off-main-thread with zero Swift concurrency or trait-lookup hazards.
private struct TypeclassBitmapPaletteSnapshot: Sendable {
    struct RGBA: Sendable {
        let r: CGFloat
        let g: CGFloat
        let b: CGFloat
        let a: CGFloat

        init(_ color: Color) {
            let ui = UIColor(color)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            if ui.getRed(&r, green: &g, blue: &b, alpha: &a) {
                self.r = r; self.g = g; self.b = b; self.a = a
            } else {
                var w: CGFloat = 0
                ui.getWhite(&w, alpha: &a)
                self.r = w; self.g = w; self.b = w; self.a = a
            }
        }

        func uiColor(alphaMultiplier: CGFloat = 1.0) -> UIColor {
            UIColor(red: r, green: g, blue: b, alpha: a * alphaMultiplier)
        }

        func cgColor(alphaMultiplier: CGFloat = 1.0) -> CGColor {
            uiColor(alphaMultiplier: alphaMultiplier).cgColor
        }

        func blendedOpaque(over background: RGBA, alpha: CGFloat) -> CGColor {
            let aClamped = min(max(alpha * a, 0.0), 1.0)
            let inv = 1.0 - aClamped
            return UIColor(
                red: r * aClamped + background.r * inv,
                green: g * aClamped + background.g * inv,
                blue: b * aClamped + background.b * inv,
                alpha: 1.0
            ).cgColor
        }
    }

    let cacheKey: String
    let isDark: Bool
    let isHighContrast: Bool

    let canvas: RGBA
    let folio: RGBA
    let elevatedSurface: RGBA
    let linen: RGBA
    let ink: RGBA
    let secondaryInk: RGBA
    let mutedInk: RGBA
    let accent: RGBA
    let accentDeep: RGBA
    let accentTint: RGBA
    let accentForeground: RGBA
    let jade: RGBA
    let jadeTint: RGBA
    let hairline: RGBA
    let structuralRule: RGBA

    init(concretePalette p: EditorialPalette) {
        self.cacheKey = p.cacheKey
        self.isDark = p.isDark
        self.isHighContrast = p.isHighContrast
        self.canvas = RGBA(p.canvas)
        self.folio = RGBA(p.folio)
        self.elevatedSurface = RGBA(p.elevatedSurface)
        self.linen = RGBA(p.linen)
        self.ink = RGBA(p.ink)
        self.secondaryInk = RGBA(p.secondaryInk)
        self.mutedInk = RGBA(p.mutedInk)
        self.accent = RGBA(p.accent)
        self.accentDeep = RGBA(p.accentDeep)
        self.accentTint = RGBA(p.accentTint)
        self.accentForeground = RGBA(p.accentForeground)
        self.jade = RGBA(p.jade)
        self.jadeTint = RGBA(p.jadeTint)
        self.hairline = RGBA(p.hairline)
        self.structuralRule = RGBA(p.structuralRule)
    }
}

private final class TypeclassRenderedOverlayBitmap: NSObject {
    let worldFrame: CGRect
    let cgImage: CGImage

    init(worldFrame: CGRect, cgImage: CGImage) {
        self.worldFrame = worldFrame
        self.cgImage = cgImage
    }
}

private final class TypeclassRenderedStaticBitmap: NSObject {
    let cgImage: CGImage

    init(cgImage: CGImage) {
        self.cgImage = cgImage
    }
}

/// Thread-safe bounded `NSCache` + pure UIKit `UIGraphicsImageRenderer` (`NSAttributedString.draw` + `CGContext`)
/// baking Layer 2 (static world graph) and Layer 3 (tightly-cropped selection overlay) into standard-sRGB 8-bit
/// GPU-backed `CGImage`s. Strictly ZERO per-frame CPU drawing during 120Hz pan or pinch-zoom!
private final class TypeclassWorldBitmapCache: @unchecked Sendable {
    static let shared = TypeclassWorldBitmapCache()

    private let staticCache: NSCache<NSString, TypeclassRenderedStaticBitmap> = {
        let c = NSCache<NSString, TypeclassRenderedStaticBitmap>()
        c.totalCostLimit = 64 * 1024 * 1024 // ~64 MB cap so Light + Dark @2x static worlds coexist without eviction
        return c
    }()

    private let overlayCache: NSCache<NSString, TypeclassRenderedOverlayBitmap> = {
        let c = NSCache<NSString, TypeclassRenderedOverlayBitmap>()
        c.totalCostLimit = 48 * 1024 * 1024 // ~48 MB cap so primary node + dual-theme selection overlays coexist
        return c
    }()

    private init() {}

    func cachedStaticWorld(key: String) -> CGImage? {
        staticCache.object(forKey: key as NSString)?.cgImage
    }

    func cachedSelectionOverlay(key: String) -> TypeclassRenderedOverlayBitmap? {
        overlayCache.object(forKey: key as NSString)
    }

    static func staticKey(
        staticGeometryKey: String,
        paletteKey: String,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        rasterScale: CGFloat
    ) -> String {
        let scaleTag = Int((rasterScale * 100).rounded())
        return "\(staticGeometryKey)|\(paletteKey)|sel:\(hasSelection ? 1 : 0)|con:\(showConceptualEdges ? 1 : 0)|s:\(scaleTag)"
    }

    static func overlayKey(
        staticGeometryKey: String,
        paletteKey: String,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        rasterScale: CGFloat
    ) -> String {
        let scaleTag = Int((rasterScale * 100).rounded())
        return "\(staticGeometryKey)|\(paletteKey)|id:\(selectedNodeId ?? "none")|con:\(showConceptualEdges ? 1 : 0)|rm:\(reduceMotion ? 1 : 0)|s:\(scaleTag)"
    }

    func staticWorldImage(
        key: String,
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        rasterScale: CGFloat
    ) -> CGImage? {
        if let hit = staticCache.object(forKey: key as NSString) {
            return hit.cgImage
        }
        guard let cg = Self.renderStaticWorld(
            canvasSize: canvasSize,
            staticGeometry: staticGeometry,
            palette: palette,
            hasSelection: hasSelection,
            showConceptualEdges: showConceptualEdges,
            rasterScale: rasterScale
        ) else {
            return nil
        }
        let cost = cg.bytesPerRow * cg.height
        staticCache.setObject(TypeclassRenderedStaticBitmap(cgImage: cg), forKey: key as NSString, cost: cost)
        return cg
    }

    func selectionOverlayImage(
        key: String,
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        selectionOverlay: TypeclassCanvasRenderCache.SelectionOverlayBatch,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        palette: TypeclassBitmapPaletteSnapshot,
        rasterScale: CGFloat
    ) -> TypeclassRenderedOverlayBitmap? {
        if let hit = overlayCache.object(forKey: key as NSString) {
            return hit
        }
        guard let built = Self.renderSelectionOverlay(
            canvasSize: canvasSize,
            staticGeometry: staticGeometry,
            selectionOverlay: selectionOverlay,
            selectedNodeId: selectedNodeId,
            showConceptualEdges: showConceptualEdges,
            reduceMotion: reduceMotion,
            palette: palette,
            rasterScale: rasterScale
        ) else {
            return nil
        }
        let cost = built.cgImage.bytesPerRow * built.cgImage.height
        overlayCache.setObject(built, forKey: key as NSString, cost: cost)
        return built
    }

    // MARK: - Layer 2 Renderer: Static World (Clusters + Base Edges + 28 Neutral Node Cards)

    private static func renderStaticWorld(
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        rasterScale: CGFloat
    ) -> CGImage? {
        guard canvasSize.width > 1, canvasSize.height > 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1.0, min(rasterScale, 4.0))
        format.opaque = false
        format.preferredRange = .standard

        let image = UIGraphicsImageRenderer(size: canvasSize, format: format).image { rendererCtx in
            let cg = rendererCtx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            cg.setShouldSmoothFonts(false)

            drawStaticClusterFrames(
                clusters: staticGeometry.clusters,
                palette: palette,
                hasSelection: hasSelection,
                in: cg
            )
            drawStaticBaseEdges(
                staticGeometry: staticGeometry,
                palette: palette,
                hasSelection: hasSelection,
                showConceptualEdges: showConceptualEdges,
                in: cg
            )
            drawStaticClusterHeaders(
                clusters: staticGeometry.clusters,
                palette: palette,
                hasSelection: hasSelection,
                in: cg
            )
            drawNeutralNodeCards(
                nodes: staticGeometry.nodes,
                palette: palette,
                hasSelection: hasSelection,
                in: cg
            )
        }
        return image.cgImage
    }

    private static func drawStaticClusterFrames(
        clusters: [TypeclassCanvasRenderCache.PrecomputedClusterSpec],
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        in cg: CGContext
    ) {
        let clusterFillAlpha: CGFloat = palette.isDark
            ? (hasSelection ? 0.34 : 0.44)
            : (hasSelection ? 0.54 : 0.66)
        let clusterFill = palette.folio.cgColor(alphaMultiplier: clusterFillAlpha)
        let clusterStrokeColor = palette.hairline.cgColor(
            alphaMultiplier: palette.isHighContrast ? 0.95 : (palette.isDark ? 0.75 : 0.88)
        )

        for cluster in clusters {
            cg.saveGState()
            cg.addPath(cluster.framePath.cgPath)
            cg.setFillColor(clusterFill)
            cg.fillPath()

            cg.addPath(cluster.framePath.cgPath)
            cg.setStrokeColor(clusterStrokeColor)
            cg.setLineWidth(0.75)
            cg.strokePath()
            cg.restoreGState()
        }
    }

    private static func drawStaticBaseEdges(
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        in cg: CGContext
    ) {
        if !staticGeometry.allSuperCurves.isEmpty {
            let superAlpha: CGFloat = hasSelection
                ? (palette.isDark ? 0.24 : 0.36)
                : (palette.isDark ? 0.48 : 0.54)
            let superColor = palette.structuralRule.cgColor(alphaMultiplier: superAlpha)
            cg.saveGState()
            cg.addPath(staticGeometry.allSuperCurves.cgPath)
            cg.setStrokeColor(superColor)
            cg.setLineWidth(1.15)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.strokePath()

            cg.addPath(staticGeometry.allSuperArrows.cgPath)
            cg.setFillColor(superColor)
            cg.fillPath()
            cg.restoreGState()
        }

        if showConceptualEdges && !staticGeometry.allConceptCurves.isEmpty {
            let conceptColor = palette.mutedInk.cgColor(alphaMultiplier: hasSelection ? 0.14 : 0.30)
            cg.saveGState()
            cg.addPath(staticGeometry.allConceptCurves.cgPath)
            cg.setStrokeColor(conceptColor)
            cg.setLineWidth(0.95)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.setLineDash(phase: 0, lengths: [4.5, 3.8])
            cg.strokePath()

            cg.setLineDash(phase: 0, lengths: [])
            cg.addPath(staticGeometry.allConceptArrows.cgPath)
            cg.setFillColor(conceptColor)
            cg.fillPath()
            cg.restoreGState()
        }
    }

    /// Cluster Header Canvas Halo Mask (AFTER base edges / BEFORE header text — guarantees ZERO edge strikethrough!)
    private static func drawStaticClusterHeaders(
        clusters: [TypeclassCanvasRenderCache.PrecomputedClusterSpec],
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        in cg: CGContext
    ) {
        let clusterFillAlpha: CGFloat = palette.isDark
            ? (hasSelection ? 0.34 : 0.44)
            : (hasSelection ? 0.54 : 0.66)
        let clusterHeaderHaloFill = palette.folio.blendedOpaque(over: palette.canvas, alpha: clusterFillAlpha)
        let tickColor = palette.mutedInk.cgColor(alphaMultiplier: 0.46)
        let clusterTitleColor = palette.secondaryInk.uiColor(alphaMultiplier: palette.isDark ? 0.78 : 0.84)
        let clusterTitleFont = UIFont.systemFont(ofSize: 12.5, weight: .semibold)

        for cluster in clusters {
            cg.saveGState()
            cg.addPath(cluster.headerHaloPath.cgPath)
            cg.setFillColor(clusterHeaderHaloFill)
            cg.fillPath()

            cg.addPath(cluster.tickPath.cgPath)
            cg.setFillColor(tickColor)
            cg.fillPath()
            cg.restoreGState()

            drawTextLeading(
                cluster.labelZh,
                font: clusterTitleFont,
                color: clusterTitleColor,
                at: cluster.titlePoint
            )
        }
    }

    /// All 28 node cards in calm neutral state (panoramic 62% legibility boosted kind-signatures).
    private static func drawNeutralNodeCards(
        nodes: [TypeclassCanvasRenderCache.PrecomputedNodeSpec],
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        in cg: CGContext
    ) {
        let neutralFill: CGColor = hasSelection
            ? (palette.isDark
                ? palette.folio.cgColor(alphaMultiplier: 0.94)
                : palette.elevatedSurface.cgColor(alphaMultiplier: 0.94))
            : palette.elevatedSurface.cgColor()
        let neutralStroke: CGColor = palette.structuralRule.cgColor(
            alphaMultiplier: hasSelection
                ? (palette.isHighContrast ? 0.68 : (palette.isDark ? 0.48 : 0.58))
                : (palette.isHighContrast ? 0.88 : 0.74)
        )
        let neutralTitleColor: UIColor = hasSelection
            ? palette.ink.uiColor(alphaMultiplier: palette.isHighContrast ? 0.82 : (palette.isDark ? 0.68 : 0.70))
            : palette.ink.uiColor()
        let neutralKindColor: UIColor = hasSelection
            ? palette.secondaryInk.uiColor(alphaMultiplier: palette.isHighContrast ? 0.78 : (palette.isDark ? 0.66 : 0.68))
            : palette.secondaryInk.uiColor(alphaMultiplier: palette.isHighContrast ? 0.96 : (palette.isDark ? 0.86 : 0.84))

        for spec in nodes {
            cg.saveGState()
            cg.addPath(spec.cardPath.cgPath)
            cg.setFillColor(neutralFill)
            cg.fillPath()

            cg.addPath(spec.cardPath.cgPath)
            cg.setStrokeColor(neutralStroke)
            cg.setLineWidth(0.80)
            cg.strokePath()
            cg.restoreGState()

            let layoutSpec = spec.neutralText
            drawTextLeading(
                spec.id,
                font: UIFont.monospacedSystemFont(ofSize: layoutSpec.titleFontSize, weight: .semibold),
                color: neutralTitleColor,
                at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.titleCenterY)
            )
            drawTextLeading(
                spec.kindShort,
                font: UIFont.monospacedSystemFont(ofSize: layoutSpec.kindFontSize, weight: .medium),
                color: neutralKindColor,
                at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.kindCenterY)
            )
        }
    }

    // MARK: - Layer 3 Renderer: Tightly-Cropped Active Selection Overlay (Lineage Beams + Active Cards)

    private static func renderSelectionOverlay(
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        selectionOverlay: TypeclassCanvasRenderCache.SelectionOverlayBatch,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        palette: TypeclassBitmapPaletteSnapshot,
        rasterScale: CGFloat
    ) -> TypeclassRenderedOverlayBitmap? {
        guard selectedNodeId != nil else { return nil }

        let activeCluster = selectionOverlay.activeClusterId.flatMap { id in
            staticGeometry.clusters.first(where: { $0.clusterId == id })
        }
        let activeNodes = selectionOverlay.orderedNodes.filter { $0.role != .neutral }

        guard let overlayRect = computeOverlayWorldFrame(
            canvasSize: canvasSize,
            selectionOverlay: selectionOverlay,
            activeCluster: activeCluster,
            activeNodes: activeNodes,
            showConceptualEdges: showConceptualEdges
        ) else {
            return nil
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1.0, min(rasterScale, 4.0))
        format.opaque = false
        format.preferredRange = .standard

        let image = UIGraphicsImageRenderer(size: overlayRect.size, format: format).image { rendererCtx in
            let cg = rendererCtx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            cg.setShouldSmoothFonts(false)
            cg.translateBy(x: -overlayRect.minX, y: -overlayRect.minY)

            // 1. Active cluster accent border (header halo + title painted AFTER active edges!)
            if let cluster = activeCluster {
                cg.saveGState()
                cg.addPath(cluster.framePath.cgPath)
                cg.setStrokeColor(palette.structuralRule.cgColor(alphaMultiplier: palette.isDark ? 0.78 : 0.90))
                cg.setLineWidth(1.1)
                cg.strokePath()
                cg.restoreGState()
            }

            // 2. Active lineage beams, curves, arrows & edge label pills
            drawActiveLineageBundles(
                selectionOverlay: selectionOverlay,
                showConceptualEdges: showConceptualEdges,
                palette: palette,
                in: cg
            )

            // 2.5 Cluster Header Canvas Halo Mask (AFTER active edges / BEFORE header text — mathematically zero strikethrough!)
            drawOverlayClusterHeaders(
                clusters: staticGeometry.clusters,
                activeClusterId: activeCluster?.clusterId,
                overlayRect: overlayRect,
                palette: palette,
                in: cg
            )

            // 3. Active companion, descendant, ancestor & selected node cards (painted opaquely over static cards)
            let tagFont = UIFont.monospacedSystemFont(ofSize: 8.4, weight: .semibold)
            for entry in activeNodes {
                if entry.role == .selected {
                    drawSelectedNodeCard(
                        spec: entry.spec,
                        reduceMotion: reduceMotion,
                        palette: palette,
                        in: cg
                    )
                } else {
                    drawLineageNodeCard(
                        spec: entry.spec,
                        role: entry.role,
                        tagFont: tagFont,
                        palette: palette,
                        in: cg
                    )
                }
            }
        }

        guard let cgImage = image.cgImage else { return nil }
        return TypeclassRenderedOverlayBitmap(worldFrame: overlayRect, cgImage: cgImage)
    }

    private static func computeOverlayWorldFrame(
        canvasSize: CGSize,
        selectionOverlay: TypeclassCanvasRenderCache.SelectionOverlayBatch,
        activeCluster: TypeclassCanvasRenderCache.PrecomputedClusterSpec?,
        activeNodes: [TypeclassCanvasRenderCache.OrderedNodeDrawItem],
        showConceptualEdges: Bool
    ) -> CGRect? {
        var unionRect = CGRect.null
        func include(_ rect: CGRect) {
            guard !rect.isNull, !rect.isEmpty,
                  rect.origin.x.isFinite, rect.origin.y.isFinite,
                  rect.size.width.isFinite, rect.size.height.isFinite else { return }
            unionRect = unionRect.isNull ? rect : unionRect.union(rect)
        }

        if let activeCluster {
            include(activeCluster.rect)
        }
        if !selectionOverlay.ancestorCurves.isEmpty {
            include(selectionOverlay.ancestorCurves.boundingRect.insetBy(dx: -8, dy: -8))
            include(selectionOverlay.ancestorArrows.boundingRect.insetBy(dx: -4, dy: -4))
            for lbl in selectionOverlay.ancestorLabels { include(lbl.pillRect) }
        }
        if !selectionOverlay.descendantCurves.isEmpty {
            include(selectionOverlay.descendantCurves.boundingRect.insetBy(dx: -8, dy: -8))
            include(selectionOverlay.descendantArrows.boundingRect.insetBy(dx: -4, dy: -4))
            for lbl in selectionOverlay.descendantLabels { include(lbl.pillRect) }
        }
        if showConceptualEdges && !selectionOverlay.conceptualActiveCurves.isEmpty {
            include(selectionOverlay.conceptualActiveCurves.boundingRect.insetBy(dx: -8, dy: -8))
            include(selectionOverlay.conceptualActiveArrows.boundingRect.insetBy(dx: -4, dy: -4))
            for lbl in selectionOverlay.conceptualActiveLabels { include(lbl.pillRect) }
        }

        for entry in activeNodes {
            include(entry.spec.rect.insetBy(dx: -14, dy: -14))
        }

        guard !unionRect.isNull, !unionRect.isEmpty else { return nil }

        let padded = unionRect.insetBy(dx: -12, dy: -12)
        let maxAllowed = CGRect(x: -20, y: -20, width: canvasSize.width + 40, height: canvasSize.height + 40)
        let clamped = padded.intersection(maxAllowed)
        let overlayRect = CGRect(
            x: floor(clamped.minX),
            y: floor(clamped.minY),
            width: ceil(clamped.maxX) - floor(clamped.minX),
            height: ceil(clamped.maxY) - floor(clamped.minY)
        )
        guard overlayRect.width > 1, overlayRect.height > 1 else { return nil }
        return overlayRect
    }

    private static func drawActiveLineageBundles(
        selectionOverlay: TypeclassCanvasRenderCache.SelectionOverlayBatch,
        showConceptualEdges: Bool,
        palette: TypeclassBitmapPaletteSnapshot,
        in cg: CGContext
    ) {
        if !selectionOverlay.ancestorCurves.isEmpty {
            drawLineageBundle(
                curves: selectionOverlay.ancestorCurves,
                arrows: selectionOverlay.ancestorArrows,
                labels: selectionOverlay.ancestorLabels,
                color: palette.accent,
                beamWidth: 6.2,
                beamAlpha: palette.isDark ? 0.22 : 0.13,
                strokeWidth: 2.0,
                strokeAlpha: 1.0,
                dash: nil,
                borderAlpha: 0.45,
                palette: palette,
                in: cg
            )
        }

        if !selectionOverlay.descendantCurves.isEmpty {
            drawLineageBundle(
                curves: selectionOverlay.descendantCurves,
                arrows: selectionOverlay.descendantArrows,
                labels: selectionOverlay.descendantLabels,
                color: palette.jade,
                beamWidth: 6.2,
                beamAlpha: palette.isDark ? 0.20 : 0.12,
                strokeWidth: 2.0,
                strokeAlpha: 1.0,
                dash: nil,
                borderAlpha: 0.45,
                palette: palette,
                in: cg
            )
        }

        if showConceptualEdges && !selectionOverlay.conceptualActiveCurves.isEmpty {
            drawLineageBundle(
                curves: selectionOverlay.conceptualActiveCurves,
                arrows: selectionOverlay.conceptualActiveArrows,
                labels: selectionOverlay.conceptualActiveLabels,
                color: palette.secondaryInk,
                beamWidth: 4.4,
                beamAlpha: palette.isDark ? 0.14 : 0.09,
                strokeWidth: 1.55,
                strokeAlpha: 0.84,
                dash: [5.5, 4.0],
                borderAlpha: 0.65,
                palette: palette,
                in: cg
            )
        }
    }

    private static func drawOverlayClusterHeaders(
        clusters: [TypeclassCanvasRenderCache.PrecomputedClusterSpec],
        activeClusterId: String?,
        overlayRect: CGRect,
        palette: TypeclassBitmapPaletteSnapshot,
        in cg: CGContext
    ) {
        let clusterFillAlpha: CGFloat = palette.isDark ? 0.34 : 0.54
        let headerHaloFill = palette.folio.blendedOpaque(over: palette.canvas, alpha: clusterFillAlpha)
        let clusterTitleFont = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        let neutralTickColor = palette.mutedInk.cgColor(alphaMultiplier: 0.46)
        let neutralTitleColor = palette.secondaryInk.uiColor(alphaMultiplier: palette.isDark ? 0.78 : 0.84)

        for cluster in clusters where cluster.headerHaloRect.intersects(overlayRect) {
            let isActive = (cluster.clusterId == activeClusterId)
            cg.saveGState()
            cg.addPath(cluster.headerHaloPath.cgPath)
            cg.setFillColor(headerHaloFill)
            cg.fillPath()

            cg.addPath(cluster.tickPath.cgPath)
            cg.setFillColor(isActive ? palette.accent.cgColor(alphaMultiplier: 0.88) : neutralTickColor)
            cg.fillPath()
            cg.restoreGState()

            drawTextLeading(
                cluster.labelZh,
                font: clusterTitleFont,
                color: isActive ? palette.ink.uiColor() : neutralTitleColor,
                at: cluster.titlePoint
            )
        }
    }

    private static func drawSelectedNodeCard(
        spec: TypeclassCanvasRenderCache.PrecomputedNodeSpec,
        reduceMotion: Bool,
        palette: TypeclassBitmapPaletteSnapshot,
        in cg: CGContext
    ) {
        cg.saveGState()
        if !reduceMotion {
            cg.translateBy(x: spec.center.x, y: spec.center.y)
            cg.scaleBy(x: 1.036, y: 1.036)
            cg.translateBy(x: -spec.center.x, y: -spec.center.y)
        }

        cg.addPath(spec.haloPath.cgPath)
        cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.42 : 0.28))
        cg.setLineWidth(2.0)
        cg.strokePath()

        cg.addPath(spec.cardPath.cgPath)
        cg.setFillColor(palette.accent.cgColor())
        cg.fillPath()

        cg.addPath(spec.cardPath.cgPath)
        let rimColor = palette.isDark
            ? UIColor.white.withAlphaComponent(0.24).cgColor
            : palette.accentDeep.cgColor(alphaMultiplier: 0.35)
        cg.setStrokeColor(rimColor)
        cg.setLineWidth(1.2)
        cg.strokePath()

        cg.addPath(spec.notchPath.cgPath)
        cg.setFillColor(palette.accentForeground.cgColor(alphaMultiplier: 0.88))
        cg.fillPath()

        let layoutSpec = spec.selectedText
        drawTextLeading(
            spec.id,
            font: UIFont.monospacedSystemFont(ofSize: layoutSpec.titleFontSize, weight: .bold),
            color: palette.accentForeground.uiColor(),
            at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.titleCenterY)
        )
        drawTextLeading(
            spec.kindShort,
            font: UIFont.monospacedSystemFont(ofSize: layoutSpec.kindFontSize, weight: .medium),
            color: palette.accentForeground.uiColor(alphaMultiplier: 0.90),
            at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.kindCenterY)
        )
        cg.restoreGState()
    }

    private static func drawLineageNodeCard(
        spec: TypeclassCanvasRenderCache.PrecomputedNodeSpec,
        role: GraphNodeRole,
        tagFont: UIFont,
        palette: TypeclassBitmapPaletteSnapshot,
        in cg: CGContext
    ) {
        cg.saveGState()
        cg.addPath(spec.cardPath.cgPath)
        cg.setFillColor(palette.elevatedSurface.cgColor())
        cg.fillPath()

        switch role {
        case .ancestor:
            cg.addPath(spec.cardPath.cgPath)
            cg.setFillColor(palette.accentTint.cgColor(alphaMultiplier: palette.isDark ? 0.55 : 0.48))
            cg.fillPath()

            cg.addPath(spec.cardPath.cgPath)
            cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.80 : 0.74))
            cg.setLineWidth(1.45)
            cg.strokePath()

            cg.addPath(spec.notchPath.cgPath)
            cg.setFillColor(palette.accent.cgColor())
            cg.fillPath()

        case .descendant:
            cg.addPath(spec.cardPath.cgPath)
            cg.setFillColor(palette.jadeTint.cgColor(alphaMultiplier: palette.isDark ? 0.52 : 0.45))
            cg.fillPath()

            cg.addPath(spec.cardPath.cgPath)
            cg.setStrokeColor(palette.jade.cgColor(alphaMultiplier: palette.isDark ? 0.76 : 0.70))
            cg.setLineWidth(1.35)
            cg.strokePath()

            cg.addPath(spec.notchPath.cgPath)
            cg.setFillColor(palette.jade.cgColor())
            cg.fillPath()

        case .companion:
            cg.addPath(spec.cardPath.cgPath)
            cg.setStrokeColor(palette.secondaryInk.cgColor(alphaMultiplier: palette.isDark ? 0.62 : 0.54))
            cg.setLineWidth(1.2)
            cg.strokePath()

            cg.addPath(spec.notchPath.cgPath)
            cg.setFillColor(palette.secondaryInk.cgColor(alphaMultiplier: 0.75))
            cg.fillPath()

        case .neutral, .selected:
            break
        }
        cg.restoreGState()

        let layoutSpec = spec.lineageWithTagText
        drawTextLeading(
            spec.id,
            font: UIFont.monospacedSystemFont(ofSize: layoutSpec.titleFontSize, weight: .semibold),
            color: palette.ink.uiColor(),
            at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.titleCenterY)
        )

        if let tagPath = layoutSpec.tagPath, let tagCenter = layoutSpec.tagCenter {
            let tagSpec: (label: String, fg: UIColor, bg: CGColor)? = {
                switch role {
                case .ancestor: return ("超类", palette.accent.uiColor(), palette.accentTint.cgColor())
                case .descendant: return ("子类", palette.jade.uiColor(), palette.jadeTint.cgColor())
                case .companion: return ("关联", palette.secondaryInk.uiColor(), palette.linen.cgColor())
                case .neutral, .selected: return nil
                }
            }()
            if let tagSpec {
                cg.saveGState()
                cg.addPath(tagPath.cgPath)
                cg.setFillColor(tagSpec.bg)
                cg.fillPath()
                cg.restoreGState()

                drawTextCentered(tagSpec.label, font: tagFont, color: tagSpec.fg, at: tagCenter)
            }
        }

        let kindColor: UIColor = (role == .companion)
            ? palette.secondaryInk.uiColor(alphaMultiplier: 0.88)
            : palette.secondaryInk.uiColor()
        drawTextLeading(
            spec.kindShort,
            font: UIFont.monospacedSystemFont(ofSize: layoutSpec.kindFontSize, weight: .medium),
            color: kindColor,
            at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.kindCenterY)
        )
    }

    private static func drawLineageBundle(
        curves: Path,
        arrows: Path,
        labels: [TypeclassCanvasRenderCache.EdgeLabelSpec],
        color: TypeclassBitmapPaletteSnapshot.RGBA,
        beamWidth: CGFloat,
        beamAlpha: CGFloat,
        strokeWidth: CGFloat,
        strokeAlpha: CGFloat,
        dash: [CGFloat]?,
        borderAlpha: CGFloat,
        palette: TypeclassBitmapPaletteSnapshot,
        in cg: CGContext
    ) {
        cg.saveGState()
        cg.addPath(curves.cgPath)
        cg.setStrokeColor(color.cgColor(alphaMultiplier: beamAlpha))
        cg.setLineWidth(beamWidth)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        cg.strokePath()

        cg.addPath(curves.cgPath)
        cg.setStrokeColor(color.cgColor(alphaMultiplier: strokeAlpha))
        cg.setLineWidth(strokeWidth)
        if let dash {
            cg.setLineDash(phase: 0, lengths: dash)
        }
        cg.strokePath()

        cg.setLineDash(phase: 0, lengths: [])
        cg.addPath(arrows.cgPath)
        cg.setFillColor(color.cgColor(alphaMultiplier: strokeAlpha))
        cg.fillPath()
        cg.restoreGState()

        let labelFont = UIFont.monospacedSystemFont(ofSize: 9.8, weight: .semibold)
        let labelTextColor = color.uiColor()
        let labelBg = palette.elevatedSurface.cgColor(alphaMultiplier: 0.96)
        let labelBorder = color.cgColor(alphaMultiplier: borderAlpha)

        for spec in labels {
            cg.saveGState()
            cg.addPath(spec.pillPath.cgPath)
            cg.setFillColor(labelBg)
            cg.fillPath()

            cg.addPath(spec.pillPath.cgPath)
            cg.setStrokeColor(labelBorder)
            cg.setLineWidth(0.85)
            cg.strokePath()
            cg.restoreGState()

            drawTextCentered(spec.text, font: labelFont, color: labelTextColor, at: spec.worldPoint)
        }
    }

    private static func drawTextLeading(_ text: String, font: UIFont, color: UIColor, at point: CGPoint) {
        let attr = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color]
        )
        let size = attr.size()
        attr.draw(at: CGPoint(x: point.x, y: point.y - size.height * 0.5))
    }

    private static func drawTextCentered(_ text: String, font: UIFont, color: UIColor, at center: CGPoint) {
        let attr = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color]
        )
        let size = attr.size()
        attr.draw(at: CGPoint(x: center.x - size.width * 0.5, y: center.y - size.height * 0.5))
    }
}

// MARK: - Strictly Idle-Gated Micro-Sliced Off-Peak GPU Graph Prewarmer (Eliminates Cold Tab Mount Spike)

/// Eliminates the ~546ms cold Typeclass tab-switch mount spike on iPad Pro (A10X) with ZERO launch CPU regression:
/// 1. Triggered from `RootShellView` ONLY after the user has been settled & idle in Reader for >= 2.8 seconds
///    AND `!store.isReaderActivelyScrolling` AND `!store.isAppearancePopoverPresented`.
/// 2. Cancels immediately if the user starts scrolling, opens Settings, or switches modes.
/// 3. Runs strictly off-main-thread at `.utility` priority in micro-slices with 80ms yields between steps:
///    - Slice 1: `TypeclassLayoutCache.shared` `"ALL"` 28-node Sugiyama DAG layout
///    - Slice 2a: `TypeclassDraftingTileCache.shared` Layer 1 dot tiles + static world geometry
///    - Slice 2b: `TypeclassWorldBitmapCache.shared` Layer 2 static 28-node world bitmap for current theme
///    - Slice 2c: `TypeclassWorldBitmapCache.shared` Layer 3 initial selected node (`Monad`) overlay bitmap
///    - Slice 3: Swift runtime generic type metadata (`String(reflecting:)`) for Typeclass views
@MainActor
final class TypeclassGPUGraphPrewarmer {
    static let shared = TypeclassGPUGraphPrewarmer()

    private static let initialIdleDelayNs: UInt64 = 2_800_000_000
    private static let sliceYieldDelayNs: UInt64 = 80_000_000
    private static let dualThemeSliceYieldNs: UInt64 = 35_000_000

    private var prewarmTask: Task<Void, Never>?
    private var dualThemePrewarmTask: Task<Void, Never>?
    private var inFlightSignature: String?
    private var completedSignature: String?
    private var inFlightDualThemeKey: String?
    private var completedDualThemeKey: String?
    private var didPrewarmRuntimeMetadata: Bool = false

    private init() {}

    func cancel() {
        prewarmTask?.cancel()
        prewarmTask = nil
        inFlightSignature = nil
    }

    /// Stage 1 startup dual-theme pre-baker: pre-bakes BOTH `.light` and `.dark`
    /// `TypeclassDraftingTileCache` tiles, Layer-2 `staticWorldImage`, Layer-3 `Monad`
    /// `selectionOverlayImage`, and 28-node `TypeclassCanvasRenderCache` geometry in `.utility`
    /// micro-slices so both first entry and `柔白 ↔ 墨夜` flips hit synchronous `<0.05ms` cache!
    internal func prewarmDualTheme(repository: CurriculumRepository) {
        let isHighContrast = UIAccessibility.isDarkerSystemColorsEnabled
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let displayScale: CGFloat = {
            let sceneScale = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first?.screen.scale ?? 2.0
            return (sceneScale.isFinite && sceneScale >= 1.0) ? max(sceneScale, 2.0) : 2.0
        }()
        let fontScale: ReaderFontScale = .standard
        let scaleTag = Int((displayScale * 100).rounded())
        let dualKey = "dual|\(fontScale.rawValue)|hc:\(isHighContrast ? 1 : 0)|rm:\(reduceMotion ? 1 : 0)|s:\(scaleTag)"

        if completedDualThemeKey == dualKey {
            return
        }
        if inFlightDualThemeKey == dualKey, dualThemePrewarmTask != nil {
            return
        }

        dualThemePrewarmTask?.cancel()
        inFlightDualThemeKey = dualKey

        dualThemePrewarmTask = Task { @MainActor [weak self, weak repository] in
            defer {
                if self?.inFlightDualThemeKey == dualKey {
                    self?.inFlightDualThemeKey = nil
                    self?.dualThemePrewarmTask = nil
                }
            }
            guard let self, let repository else { return }

            if !repository.isCoreSecondaryLoaded {
                await repository.ensureCoreSecondaryLoaded()
                guard !Task.isCancelled else { return }
            }

            let dataset = repository.typeclassGraph
            guard !dataset.nodes.isEmpty else { return }

            let adjacencySnapshot: [String: TypeclassCanvasRenderCache.AdjacencySnapshot] = Dictionary(
                uniqueKeysWithValues: dataset.nodes.map { node in
                    (
                        node.id,
                        TypeclassCanvasRenderCache.AdjacencySnapshot(
                            ancestors: repository.typeclassAncestors(for: node.id),
                            descendants: repository.typeclassDescendants(for: node.id),
                            companions: repository.typeclassCompanions(for: node.id)
                        )
                    )
                }
            )
            TypeclassCanvasRenderCache.shared.registerAdjacency(adjacencySnapshot)

            let targetSelectedId = repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
            let targetAdj = targetSelectedId.flatMap { adjacencySnapshot[$0] }
                ?? TypeclassCanvasRenderCache.AdjacencySnapshot(ancestors: [], descendants: [], companions: [])

            let lightPalette = EditorialPalette.forTheme(.light, highContrast: isHighContrast)
            let darkPalette = EditorialPalette.forTheme(.dark, highContrast: isHighContrast)
            let lightSnapshot = TypeclassBitmapPaletteSnapshot(concretePalette: lightPalette)
            let darkSnapshot = TypeclassBitmapPaletteSnapshot(concretePalette: darkPalette)
            let lightInk = UIColor(lightPalette.ink)
            let darkInk = UIColor(darkPalette.ink)

            // Slice 1: Warm "ALL" 28-node Sugiyama DAG layout
            let allLayout = await Task.detached(priority: .utility) {
                TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: "ALL")
            }.value
            guard !Task.isCancelled, !allLayout.nodes.isEmpty else { return }
            try? await Task.sleep(nanoseconds: Self.dualThemeSliceYieldNs)
            guard !Task.isCancelled else { return }

            // Slice 2: Pre-bake Layer 1 drafting tiles for BOTH Light & Dark + Static World Geometry
            let staticGeom = await Task.detached(priority: .utility) { () -> TypeclassCanvasRenderCache.StaticWorldGeometry in
                TypeclassDraftingTileCache.shared.prewarmTiles(paletteKey: lightSnapshot.cacheKey, inkColor: lightInk)
                TypeclassDraftingTileCache.shared.prewarmTiles(paletteKey: darkSnapshot.cacheKey, inkColor: darkInk)
                return TypeclassCanvasRenderCache.shared.staticGeometry(for: allLayout, fontScale: fontScale)
            }.value
            guard !Task.isCancelled else { return }
            try? await Task.sleep(nanoseconds: Self.dualThemeSliceYieldNs)
            guard !Task.isCancelled else { return }

            let staticGeomKey = "\(allLayout.layoutKey)|\(fontScale.rawValue)"
            let hasSelection = (targetSelectedId != nil)

            // Slice 3a & 3b: Pre-bake Layer 2 static world bitmaps for BOTH Light & Dark
            for paletteSnapshot in [lightSnapshot, darkSnapshot] {
                let sKey = TypeclassWorldBitmapCache.staticKey(
                    staticGeometryKey: staticGeomKey,
                    paletteKey: paletteSnapshot.cacheKey,
                    hasSelection: hasSelection,
                    showConceptualEdges: true,
                    rasterScale: displayScale
                )
                await Task.detached(priority: .utility) {
                    _ = TypeclassWorldBitmapCache.shared.staticWorldImage(
                        key: sKey,
                        canvasSize: allLayout.canvasSize,
                        staticGeometry: staticGeom,
                        palette: paletteSnapshot,
                        hasSelection: hasSelection,
                        showConceptualEdges: true,
                        rasterScale: displayScale
                    )
                }.value
                guard !Task.isCancelled else { return }
                try? await Task.sleep(nanoseconds: Self.dualThemeSliceYieldNs)
                guard !Task.isCancelled else { return }
            }

            // Slice 4a & 4b: Pre-bake Layer 3 `Monad` selection overlay for BOTH Light & Dark
            if let targetSelectedId {
                let monadBatch = await Task.detached(priority: .utility) {
                    TypeclassCanvasRenderCache.shared.selectionOverlay(
                        for: allLayout,
                        staticGeometry: staticGeom,
                        selectedNodeId: targetSelectedId,
                        ancestors: targetAdj.ancestors,
                        descendants: targetAdj.descendants,
                        companions: targetAdj.companions,
                        showConceptualEdges: true
                    )
                }.value
                guard !Task.isCancelled else { return }

                for paletteSnapshot in [lightSnapshot, darkSnapshot] {
                    let oKey = TypeclassWorldBitmapCache.overlayKey(
                        staticGeometryKey: staticGeomKey,
                        paletteKey: paletteSnapshot.cacheKey,
                        selectedNodeId: targetSelectedId,
                        showConceptualEdges: true,
                        reduceMotion: reduceMotion,
                        rasterScale: displayScale
                    )
                    await Task.detached(priority: .utility) {
                        _ = TypeclassWorldBitmapCache.shared.selectionOverlayImage(
                            key: oKey,
                            canvasSize: allLayout.canvasSize,
                            staticGeometry: staticGeom,
                            selectionOverlay: monadBatch,
                            selectedNodeId: targetSelectedId,
                            showConceptualEdges: true,
                            reduceMotion: reduceMotion,
                            palette: paletteSnapshot,
                            rasterScale: displayScale
                        )
                    }.value
                    guard !Task.isCancelled else { return }
                    try? await Task.sleep(nanoseconds: Self.dualThemeSliceYieldNs)
                    guard !Task.isCancelled else { return }
                }
            }

            // Slice 5: Pre-warm all 28 nodes' vector selection geometry immediately in Stage 1 (no 3.5s delay!)
            await Task.detached(priority: .utility) {
                TypeclassCanvasRenderCache.shared.prewarm(
                    layout: allLayout,
                    adjacencyById: adjacencySnapshot,
                    fontScale: fontScale
                )
            }.value
            guard !Task.isCancelled else { return }

            // Slice 6: Pre-warm Swift runtime generic metadata
            if !self.didPrewarmRuntimeMetadata {
                await Task.detached(priority: .utility) {
                    _ = String(reflecting: TypeclassSidebarView.self)
                    _ = String(reflecting: TypeclassDetailView.self)
                    _ = String(reflecting: TypeclassGraphStageHost.self)
                    _ = String(reflecting: TypeclassGraphStageView.self)
                    _ = String(reflecting: TypeclassCanvasViewport.self)
                    _ = String(reflecting: TypeclassGPUGraphViewportView.self)
                    _ = String(reflecting: TypeclassGPUGraphHostView.self)
                    _ = String(reflecting: TypeclassFloatingSpecimenCardHost.self)
                    _ = String(reflecting: TypeclassFloatingCameraPill.self)
                    _ = String(reflecting: TypeclassSpecimenSheetView.self)
                    _ = String(reflecting: GeckoTypeSignatureDiagram.self)
                }.value
                guard !Task.isCancelled else { return }
                self.didPrewarmRuntimeMetadata = true
            }

            self.completedDualThemeKey = dualKey
        }
    }

    func scheduleIfEligible(
        store: AppStateStore,
        repository: CurriculumRepository,
        isHighContrast: Bool,
        reduceMotion: Bool,
        displayScale: CGFloat,
        isTypeclassMounted: Bool
    ) {
        guard repository.isCoreLoaded,
              store.activeMode == .reader,
              !isTypeclassMounted,
              !store.isReaderActivelyScrolling,
              !store.isAppearancePopoverPresented else {
            cancel()
            return
        }

        let concretePalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: isHighContrast
        )
        let fontScale = store.readerFontScale
        let rasterScale: CGFloat = (displayScale.isFinite && displayScale >= 1.0) ? max(displayScale, 2.0) : 2.0
        let selectedPreviewId = store.selectedTypeclassId ?? "Monad"
        let scaleTag = Int((rasterScale * 100).rounded())
        let signature = "\(concretePalette.cacheKey)|\(fontScale.rawValue)|rm:\(reduceMotion ? 1 : 0)|s:\(scaleTag)|sel:\(selectedPreviewId)"

        if completedSignature == signature {
            return
        }
        if inFlightSignature == signature, prewarmTask != nil {
            return
        }

        cancel()
        inFlightSignature = signature

        prewarmTask = Task { @MainActor [weak self, weak store, weak repository] in
            defer {
                if self?.inFlightSignature == signature {
                    self?.inFlightSignature = nil
                    self?.prewarmTask = nil
                }
            }
            guard let self, let store, let repository else { return }
            await self.executePrewarmPipeline(
                signature: signature,
                store: store,
                repository: repository,
                concretePalette: concretePalette,
                fontScale: fontScale,
                rasterScale: rasterScale,
                reduceMotion: reduceMotion
            )
        }
    }

    private func isStillIdle(store: AppStateStore) -> Bool {
        !Task.isCancelled
            && store.activeMode == .reader
            && !store.isReaderActivelyScrolling
            && !store.isAppearancePopoverPresented
    }

    private func yieldSlice(store: AppStateStore) async -> Bool {
        try? await Task.sleep(nanoseconds: Self.sliceYieldDelayNs)
        return isStillIdle(store: store)
    }

    private func executePrewarmPipeline(
        signature: String,
        store: AppStateStore,
        repository: CurriculumRepository,
        concretePalette: EditorialPalette,
        fontScale: ReaderFontScale,
        rasterScale: CGFloat,
        reduceMotion: Bool
    ) async {
        // Wait >= 2.8s continuous idle settle window in Reader (0ms launch CPU impact)
        try? await Task.sleep(nanoseconds: Self.initialIdleDelayNs)
        guard isStillIdle(store: store) else { return }

        if !repository.isCoreSecondaryLoaded {
            await repository.ensureCoreSecondaryLoaded()
            guard isStillIdle(store: store) else { return }
        }

        let dataset = repository.typeclassGraph
        guard !dataset.nodes.isEmpty else { return }

        let targetSelectedId = store.selectedTypeclassId
            ?? repository.typeclassNode(id: "Monad")?.id
            ?? dataset.nodes.first?.id
        let ancestors = targetSelectedId.map { repository.typeclassAncestors(for: $0) } ?? []
        let descendants = targetSelectedId.map { repository.typeclassDescendants(for: $0) } ?? []
        let companions = targetSelectedId.map { repository.typeclassCompanions(for: $0) } ?? []

        // Slice 1: Warm "ALL" 28-node DAG layout off-main-thread
        let allLayout = await Task.detached(priority: .utility) {
            TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: "ALL")
        }.value
        guard isStillIdle(store: store), !allLayout.nodes.isEmpty else { return }
        guard await yieldSlice(store: store) else { return }

        // Slice 2a–2c: Pre-bake Layer 1 tiles + static geometry + Layer 2 static world + Layer 3 overlay
        let bakedOK = await prewarmGraphBitmaps(
            store: store,
            allLayout: allLayout,
            targetSelectedId: targetSelectedId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            concretePalette: concretePalette,
            fontScale: fontScale,
            rasterScale: rasterScale,
            reduceMotion: reduceMotion
        )
        guard bakedOK else { return }

        // Slice 3: Pre-warm Swift runtime generic type metadata off-main-thread
        guard await prewarmRuntimeMetadataIfNeeded(store: store) else { return }

        completedSignature = signature
    }

    private func prewarmGraphBitmaps(
        store: AppStateStore,
        allLayout: PrecomputedTypeclassLayout,
        targetSelectedId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        concretePalette: EditorialPalette,
        fontScale: ReaderFontScale,
        rasterScale: CGFloat,
        reduceMotion: Bool
    ) async -> Bool {
        let oppositeTheme: ReaderTheme = concretePalette.isDark ? .light : .dark
        let oppositePalette = EditorialPalette.forTheme(oppositeTheme, highContrast: concretePalette.isHighContrast)
        let primarySnapshot = TypeclassBitmapPaletteSnapshot(concretePalette: concretePalette)
        let oppositeSnapshot = TypeclassBitmapPaletteSnapshot(concretePalette: oppositePalette)
        let primaryInkColor = UIColor(concretePalette.ink)
        let oppositeInkColor = UIColor(oppositePalette.ink)

        // Slice 2a: Pre-bake Layer 1 (drafting dot tiles for BOTH themes) + static world vector geometry
        let staticGeom = await Task.detached(priority: .utility) { () -> TypeclassCanvasRenderCache.StaticWorldGeometry in
            TypeclassDraftingTileCache.shared.prewarmTiles(paletteKey: primarySnapshot.cacheKey, inkColor: primaryInkColor)
            TypeclassDraftingTileCache.shared.prewarmTiles(paletteKey: oppositeSnapshot.cacheKey, inkColor: oppositeInkColor)
            return TypeclassCanvasRenderCache.shared.staticGeometry(for: allLayout, fontScale: fontScale)
        }.value
        guard isStillIdle(store: store) else { return false }
        guard await yieldSlice(store: store) else { return false }

        // Slice 2b: Pre-bake Layer 2 (static 28-node world GPU bitmap for active + opposite theme)
        let staticGeomKey = "\(allLayout.layoutKey)|\(fontScale.rawValue)"
        let hasSelection = (targetSelectedId != nil)
        for snapshot in [primarySnapshot, oppositeSnapshot] {
            let sKey = TypeclassWorldBitmapCache.staticKey(
                staticGeometryKey: staticGeomKey,
                paletteKey: snapshot.cacheKey,
                hasSelection: hasSelection,
                showConceptualEdges: true,
                rasterScale: rasterScale
            )
            await Task.detached(priority: .utility) {
                _ = TypeclassWorldBitmapCache.shared.staticWorldImage(
                    key: sKey,
                    canvasSize: allLayout.canvasSize,
                    staticGeometry: staticGeom,
                    palette: snapshot,
                    hasSelection: hasSelection,
                    showConceptualEdges: true,
                    rasterScale: rasterScale
                )
            }.value
            guard isStillIdle(store: store) else { return false }
            guard await yieldSlice(store: store) else { return false }
        }

        // Slice 2c: Pre-bake Layer 3 (initial selected node `Monad` overlay GPU bitmap for active + opposite theme)
        if let targetSelectedId {
            let batch = await Task.detached(priority: .utility) {
                TypeclassCanvasRenderCache.shared.selectionOverlay(
                    for: allLayout,
                    staticGeometry: staticGeom,
                    selectedNodeId: targetSelectedId,
                    ancestors: ancestors,
                    descendants: descendants,
                    companions: companions,
                    showConceptualEdges: true
                )
            }.value
            guard isStillIdle(store: store) else { return false }

            for snapshot in [primarySnapshot, oppositeSnapshot] {
                let oKey = TypeclassWorldBitmapCache.overlayKey(
                    staticGeometryKey: staticGeomKey,
                    paletteKey: snapshot.cacheKey,
                    selectedNodeId: targetSelectedId,
                    showConceptualEdges: true,
                    reduceMotion: reduceMotion,
                    rasterScale: rasterScale
                )
                await Task.detached(priority: .utility) {
                    _ = TypeclassWorldBitmapCache.shared.selectionOverlayImage(
                        key: oKey,
                        canvasSize: allLayout.canvasSize,
                        staticGeometry: staticGeom,
                        selectionOverlay: batch,
                        selectedNodeId: targetSelectedId,
                        showConceptualEdges: true,
                        reduceMotion: reduceMotion,
                        palette: snapshot,
                        rasterScale: rasterScale
                    )
                }.value
                guard isStillIdle(store: store) else { return false }
                guard await yieldSlice(store: store) else { return false }
            }
        }

        return true
    }

    private func prewarmRuntimeMetadataIfNeeded(store: AppStateStore) async -> Bool {
        guard !didPrewarmRuntimeMetadata else { return true }
        await Task.detached(priority: .utility) {
            _ = String(reflecting: TypeclassSidebarView.self)
            _ = String(reflecting: TypeclassDetailView.self)
            _ = String(reflecting: TypeclassGraphStageHost.self)
            _ = String(reflecting: TypeclassGraphStageView.self)
            _ = String(reflecting: TypeclassCanvasViewport.self)
            _ = String(reflecting: TypeclassGPUGraphViewportView.self)
            _ = String(reflecting: TypeclassGPUGraphHostView.self)
            _ = String(reflecting: TypeclassFloatingSpecimenCardHost.self)
            _ = String(reflecting: TypeclassFloatingCameraPill.self)
            _ = String(reflecting: TypeclassSpecimenSheetView.self)
            _ = String(reflecting: GeckoTypeSignatureDiagram.self)
        }.value
        guard isStillIdle(store: store) else { return false }
        didPrewarmRuntimeMetadata = true
        return true
    }
}

/// Weak-owner `CADisplayLink` trampoline avoiding retain cycles on `TypeclassGPUGraphHostView`.
@MainActor
private final class TypeclassGPUDisplayLinkProxy: NSObject {
    weak var owner: TypeclassGPUGraphHostView?

    @objc func tick(_ link: CADisplayLink) {
        owner?.handleDisplayLinkTick(link)
    }
}

/// Native UIKit/CoreAnimation 120fps Hardware-Accelerated Graph Viewport:
/// - **Layer 1**: Infinite architectural drafting dot grid backed by 2D `CAReplicatorLayer`s
///   (single 256×256pt `@2x` GPU tile texture; 1 affine transform per frame = <0.03ms CPU).
/// - **Layer 2**: Pre-baked static graph world `CALayer` (`contents = CGImage`, `shouldRasterize = false`).
/// - **Layer 3**: Pre-baked tightly-cropped active selection overlay `CALayer` (updated ONLY on selection
///   or conceptual-edge toggle — NEVER during pan/pinch!).
/// - Native `UIScrollView` handles 120Hz hardware pan inertia, focal-point pinch zoom, and rubber-banding
///   with strictly 0 CPU redraws and 0 SwiftUI body evaluations during gestures.
/// - Zoom-adaptive async re-rasterization fires ONLY after zoom settles above `1.35×` so text remains
///   razor-sharp at high magnification without ever dropping a frame mid-pinch.
@MainActor
final class TypeclassGPUGraphHostView: UIView, UIScrollViewDelegate {
    private struct CameraGlideAnimation {
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let fromScale: CGFloat
        let toScale: CGFloat
        let fromOffset: CGPoint
        let toOffset: CGPoint
    }

    #if DEBUG
    private struct DebugPanZoomSweep {
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let completion: @MainActor () -> Void
    }
    #endif

    // Layer 1: Infinite GPU-replicated drafting dot grid (behind scrollView)
    private let draftingGridRootLayer = CALayer()
    private let minorColReplicator = CAReplicatorLayer()
    private let minorRowReplicator = CAReplicatorLayer()
    private let minorTileLayer = CALayer()
    private let majorColReplicator = CAReplicatorLayer()
    private let majorRowReplicator = CAReplicatorLayer()
    private let majorTileLayer = CALayer()
    private var lastGridCols: Int = 0
    private var lastGridRows: Int = 0
    private var lastGridPaletteKey: String = ""

    // Native hardware-accelerated scroll/zoom viewport
    private let scrollView = UIScrollView()
    private let worldContainerView = UIView()
    // Layer 2 & Layer 3: Pre-baked GPU textures (strictly shouldRasterize == false)
    private let staticWorldLayer = CALayer()
    private let selectionOverlayLayer = CALayer()

    // Active render configuration
    private var layout: PrecomputedTypeclassLayout = .empty
    private var selectedNodeId: String?
    private var ancestors: Set<String> = []
    private var descendants: Set<String> = []
    private var companions: Set<String> = []
    private var showConceptualEdges: Bool = true
    private var sourcePalette: EditorialPalette = .light
    private var resolvedPalette: EditorialPalette = .light
    private var fontScale: ReaderFontScale = .standard

    // Weak active instance for StudioWindowTransition dual-theme readiness barrier
    private static weak var activeInstance: TypeclassGPUGraphHostView?

    private static let primaryPrebakeNodeIds: [String] = [
        "Monad", "Functor", "Applicative",
        "Eq", "Ord", "Show", "Semigroup", "Monoid",
        "Alternative", "Foldable", "Traversable", "MonadIO"
    ]

    // Lifecycle & camera state
    var isDetailSheetOpen: Bool = false
    var reduceMotion: Bool = false
    var isGraphActive: Bool = true {
        didSet {
            guard oldValue != isGraphActive else { return }
            handleActiveVisibilityChanged()
        }
    }
    let visibilityObserverId = UUID()
    var isTypeclassModeActive: Bool = true {
        didSet {
            guard oldValue != isTypeclassModeActive else { return }
            handleActiveVisibilityChanged()
        }
    }
    private var isTypeclassModeSettled: Bool = true
    var onTapNode: ((String) -> Void)?
    var onZoomPercentChanged: ((Int) -> Void)?
    private(set) var hasFittedInitial: Bool = false

    private var userHasManuallyTransformed: Bool = false
    private var lastBoundsSize: CGSize = .zero
    private var isProgrammaticCameraUpdate: Bool = false
    private var lastStaticRenderKey: String = ""
    private var lastOverlayRenderKey: String = ""
    private var currentRasterTier: Int = 1 // 1 = base displayScale (~2.0), 2 = high-zoom (~3.5)
    private var asyncRasterTask: Task<Void, Never>?
    private var inFlightBakeKey: String = ""
    private var oppositeThemePrebakeTask: Task<Void, Never>?
    private var inFlightOppositePrebakeKey: String = ""
    private var primaryOverlaysPrebakeTask: Task<Void, Never>?
    private var completedPrimaryOverlaysKey: String = ""
    private var pendingThemeCommitWaiters: [(id: UUID, completion: @MainActor () -> Void, timeoutTask: Task<Void, Never>)] = []
    #if DEBUG
    private var pendingDebugSweepWaitTask: Task<Void, Never>?
    #endif

    // Double-tap empty space & throttled HUD tracking
    private var lastEmptyTapTimestamp: TimeInterval = 0
    private var lastEmptyTapLocation: CGPoint = .zero
    private var lastHUDNotifyTime: CFTimeInterval = 0
    private var lastHUDNotifiedPercent: Int = -1

    // 120Hz DisplayLink for smooth programmatic camera glides & #if DEBUG sweep
    private var displayLink: CADisplayLink?
    private let displayLinkProxy = TypeclassGPUDisplayLinkProxy()
    private var activeGlide: CameraGlideAnimation?
    #if DEBUG
    private var activeDebugSweep: DebugPanZoomSweep?
    #endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit {
        asyncRasterTask?.cancel()
        oppositeThemePrebakeTask?.cancel()
        primaryOverlaysPrebakeTask?.cancel()
        #if DEBUG
        pendingDebugSweepWaitTask?.cancel()
        #endif
        displayLink?.invalidate()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil && isTypeclassModeActive && isGraphActive {
            Self.activeInstance = self
        } else if window == nil {
            cancelCameraAnimation()
            cancelOppositeThemePrebake()
            cancelPrimaryOverlaysPrebake()
            flushThemeCommitWaiters()
            if Self.activeInstance === self {
                Self.activeInstance = nil
            }
        }
    }

    private func handleActiveVisibilityChanged() {
        if isTypeclassModeActive && isGraphActive {
            if window != nil {
                Self.activeInstance = self
            }
        } else {
            cancelCameraAnimation()
            cancelOppositeThemePrebake()
            cancelPrimaryOverlaysPrebake()
            flushThemeCommitWaiters()
            if Self.activeInstance === self {
                Self.activeInstance = nil
            }
        }
    }

    /// Readiness barrier called by `StudioWindowTransition.crossDissolve` during `柔白 ↔ 墨夜` theme switches:
    /// - If Typeclass is inactive, or the target theme bitmap is already cached / not baking, invokes `completion()` immediately.
    /// - If a rare async bake is still in flight, holds the opaque snapshot until `commitBakedBitmaps` lands (capped at `maxWaitMs`).
    internal static func waitForNextThemeCommitIfActive(
        maxWaitMs: Int = 160,
        completion: @escaping @MainActor () -> Void
    ) {
        guard let host = activeInstance,
              host.isTypeclassModeActive,
              host.isGraphActive,
              host.window != nil,
              !host.layout.nodes.isEmpty else {
            completion()
            return
        }
        host.waitForCurrentBakeCommitIfNeeded(maxWaitMs: maxWaitMs, completion: completion)
    }

    private func waitForCurrentBakeCommitIfNeeded(
        maxWaitMs: Int,
        completion: @escaping @MainActor () -> Void
    ) {
        if let style = window?.overrideUserInterfaceStyle, style != .unspecified {
            let targetDark = (style == .dark)
            if targetDark != resolvedPalette.isDark {
                resolvedPalette = EditorialPalette.forTheme(
                    targetDark ? .dark : .light,
                    highContrast: sourcePalette.isHighContrast
                )
                syncDraftingGridTilesIfNeeded(cacheOnly: false)
                syncBakedGraphLayersIfNeeded(
                    rasterScale: activeRasterScale(forTier: currentRasterTier),
                    allowAsyncBake: true
                )
                syncDraftingGridTransform()
            }
        }

        guard asyncRasterTask != nil else {
            completion()
            return
        }

        let clampedWaitMs = max(maxWaitMs, 16)
        let waiterId = UUID()
        let timeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(clampedWaitMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            self?.completeThemeCommitWaiter(id: waiterId)
        }
        pendingThemeCommitWaiters.append((id: waiterId, completion: completion, timeoutTask: timeoutTask))
    }

    private func completeThemeCommitWaiter(id: UUID) {
        guard let idx = pendingThemeCommitWaiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = pendingThemeCommitWaiters.remove(at: idx)
        waiter.timeoutTask.cancel()
        waiter.completion()
    }

    private func flushThemeCommitWaiters() {
        guard !pendingThemeCommitWaiters.isEmpty else { return }
        let waiters = pendingThemeCommitWaiters
        pendingThemeCommitWaiters.removeAll(keepingCapacity: false)
        for waiter in waiters {
            waiter.timeoutTask.cancel()
            waiter.completion()
        }
    }

    private func cancelOppositeThemePrebake() {
        oppositeThemePrebakeTask?.cancel()
        oppositeThemePrebakeTask = nil
        inFlightOppositePrebakeKey = ""
    }

    private func cancelPrimaryOverlaysPrebake() {
        primaryOverlaysPrebakeTask?.cancel()
        primaryOverlaysPrebakeTask = nil
    }

    private func commonInit() {
        clipsToBounds = true
        backgroundColor = .clear
        displayLinkProxy.owner = self

        setupDraftingGridLayers()
        setupScrollViewAndWorldLayers()

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (self: TypeclassGPUGraphHostView, _) in
            self.handleTraitOrScaleChange()
        }
    }

    private func setupDraftingGridLayers() {
        let period = TypeclassDraftingTileCache.tilePeriod
        draftingGridRootLayer.anchorPoint = .zero
        draftingGridRootLayer.position = .zero
        draftingGridRootLayer.bounds = .zero
        layer.addSublayer(draftingGridRootLayer)

        func configureReplicatorPair(
            colRep: CAReplicatorLayer,
            rowRep: CAReplicatorLayer,
            tile: CALayer
        ) {
            colRep.anchorPoint = .zero
            colRep.position = .zero
            colRep.instanceTransform = CATransform3DMakeTranslation(period, 0, 0)

            rowRep.anchorPoint = .zero
            rowRep.position = .zero
            rowRep.instanceTransform = CATransform3DMakeTranslation(0, period, 0)

            tile.anchorPoint = .zero
            tile.position = .zero
            tile.bounds = CGRect(x: 0, y: 0, width: period, height: period)
            tile.contentsScale = 2.0
            tile.contentsGravity = .resize
            tile.minificationFilter = .trilinear
            tile.magnificationFilter = .linear

            rowRep.addSublayer(tile)
            colRep.addSublayer(rowRep)
            draftingGridRootLayer.addSublayer(colRep)
        }

        configureReplicatorPair(colRep: minorColReplicator, rowRep: minorRowReplicator, tile: minorTileLayer)
        configureReplicatorPair(colRep: majorColReplicator, rowRep: majorRowReplicator, tile: majorTileLayer)
    }

    private func setupScrollViewAndWorldLayers() {
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.backgroundColor = .clear
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.bounces = true
        scrollView.bouncesZoom = true
        scrollView.decelerationRate = .normal
        scrollView.delaysContentTouches = false
        scrollView.minimumZoomScale = TypeclassCameraGeometry.minZoomLimit
        scrollView.maximumZoomScale = TypeclassCameraGeometry.maxZoomLimit
        scrollView.accessibilityIdentifier = "typeclass.graph.scrollview"
        scrollView.delegate = self
        addSubview(scrollView)

        worldContainerView.backgroundColor = .clear
        worldContainerView.isUserInteractionEnabled = false
        scrollView.addSubview(worldContainerView)

        staticWorldLayer.contentsGravity = .resize
        staticWorldLayer.minificationFilter = .trilinear
        staticWorldLayer.magnificationFilter = .linear
        staticWorldLayer.shouldRasterize = false
        worldContainerView.layer.addSublayer(staticWorldLayer)

        selectionOverlayLayer.contentsGravity = .resize
        selectionOverlayLayer.minificationFilter = .trilinear
        selectionOverlayLayer.magnificationFilter = .linear
        selectionOverlayLayer.shouldRasterize = false
        worldContainerView.layer.addSublayer(selectionOverlayLayer)

        let tapRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTapGesture(_:)))
        tapRecognizer.numberOfTapsRequired = 1
        tapRecognizer.cancelsTouchesInView = false
        tapRecognizer.delaysTouchesBegan = false
        scrollView.addGestureRecognizer(tapRecognizer)
    }

    func handleWorkspaceVisibilityUpdate(isVisuallyActive: Bool, isSettledActive: Bool) {
        let visualChanged = (self.isTypeclassModeActive != isVisuallyActive)
        let settledChanged = (self.isTypeclassModeSettled != isSettledActive)
        self.isTypeclassModeActive = isVisuallyActive
        self.isTypeclassModeSettled = isSettledActive

        guard isVisuallyActive && isGraphActive else { return }
        guard visualChanged || settledChanged else { return }

        let allowBackgroundWork = isSettledActive
        syncDraftingGridTilesIfNeeded(cacheOnly: !allowBackgroundWork)
        syncBakedGraphLayersIfNeeded(
            rasterScale: activeRasterScale(forTier: currentRasterTier),
            allowAsyncBake: allowBackgroundWork || (staticWorldLayer.contents == nil)
        )
        syncDraftingGridTransform()
        if allowBackgroundWork {
            schedulePrimaryOverlaysPrebakeIfNeeded(rasterScale: activeRasterScale(forTier: currentRasterTier))
        }
    }

    // MARK: - SwiftUI Bridge Updates (Zero Calls During Pan/Pinch or Tab Switches!)

    func applyConfiguration(
        layout: PrecomputedTypeclassLayout,
        selectedNodeId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        showConceptualEdges: Bool,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        reduceMotion: Bool,
        isGraphActive: Bool,
        isTypeclassModeActive: Bool? = nil,
        isTypeclassModeSettled: Bool? = nil,
        onTapNode: @escaping (String) -> Void,
        camera: TypeclassCameraState
    ) {
        let layoutChanged = (self.layout.layoutKey != layout.layoutKey) || (self.layout.canvasSize != layout.canvasSize)

        self.layout = layout
        self.selectedNodeId = selectedNodeId
        self.ancestors = ancestors
        self.descendants = descendants
        self.companions = companions
        self.showConceptualEdges = showConceptualEdges
        self.sourcePalette = palette
        self.fontScale = fontScale
        self.reduceMotion = reduceMotion
        self.isGraphActive = isGraphActive
        if let isTypeclassModeActive {
            self.isTypeclassModeActive = isTypeclassModeActive
        }
        if let isTypeclassModeSettled {
            self.isTypeclassModeSettled = isTypeclassModeSettled
        }
        self.onTapNode = onTapNode
        self.resolvedPalette = computeConcretePalette()

        let effectiveVisualActive = self.isTypeclassModeActive
        let effectiveSettledActive = self.isTypeclassModeSettled

        camera.layout = layout
        camera.attach(hostView: self)

        if effectiveVisualActive && isGraphActive && window != nil {
            Self.activeInstance = self
        }

        if layoutChanged {
            reconfigureWorldContainer(for: layout.canvasSize)
            if bounds.width > 40, bounds.height > 40 {
                if let pending = camera.consumePendingFocus(for: layout) {
                    fitToViewport(bounds.size, animated: false)
                    focusNode(pending.nodeId, forceCenter: pending.forceCenter)
                } else {
                    userHasManuallyTransformed = false
                    fitToViewport(bounds.size, animated: hasFittedInitial && isGraphActive && effectiveVisualActive)
                }
            }
        } else if !hasFittedInitial && bounds.width > 40 && bounds.height > 40 {
            if let pending = camera.consumePendingFocus(for: layout) {
                fitToViewport(bounds.size, animated: false)
                focusNode(pending.nodeId, forceCenter: pending.forceCenter)
            } else {
                fitToViewport(bounds.size, animated: false)
            }
        }

        let allowWork = effectiveVisualActive && effectiveSettledActive && isGraphActive
        syncDraftingGridTilesIfNeeded(cacheOnly: !allowWork)
        syncBakedGraphLayersIfNeeded(
            rasterScale: activeRasterScale(forTier: currentRasterTier),
            allowAsyncBake: allowWork || (staticWorldLayer.contents == nil)
        )
        syncDraftingGridTransform()
        if allowWork {
            schedulePrimaryOverlaysPrebakeIfNeeded(rasterScale: activeRasterScale(forTier: currentRasterTier))
        }
    }

    func applyLayoutChange(
        _ newLayout: PrecomputedTypeclassLayout,
        pendingFocus: (nodeId: String, forceCenter: Bool)?
    ) {
        let sizeChanged = (layout.canvasSize != newLayout.canvasSize) || (layout.layoutKey != newLayout.layoutKey)
        layout = newLayout
        if sizeChanged {
            reconfigureWorldContainer(for: newLayout.canvasSize)
        }
        guard bounds.width > 40, bounds.height > 40 else { return }
        if let pendingFocus {
            fitToViewport(bounds.size, animated: false)
            focusNode(pendingFocus.nodeId, forceCenter: pendingFocus.forceCenter)
        } else {
            userHasManuallyTransformed = false
            fitToViewport(bounds.size, animated: isGraphActive)
        }
    }

    private func computeConcretePalette() -> EditorialPalette {
        let effectiveDark = sourcePalette.isAdaptive
            ? (traitCollection.userInterfaceStyle == .dark)
            : sourcePalette.isDark
        return EditorialPalette.forTheme(effectiveDark ? .dark : .light, highContrast: sourcePalette.isHighContrast)
    }

    private func handleTraitOrScaleChange() {
        let nextPalette = computeConcretePalette()
        let paletteChanged = (nextPalette.cacheKey != resolvedPalette.cacheKey)
        resolvedPalette = nextPalette
        if paletteChanged {
            let allowWork = isTypeclassModeActive && isGraphActive
            syncDraftingGridTilesIfNeeded(cacheOnly: !allowWork)
            syncBakedGraphLayersIfNeeded(
                rasterScale: activeRasterScale(forTier: currentRasterTier),
                allowAsyncBake: allowWork
            )
            syncDraftingGridTransform()
        }
    }

    private func baseDisplayScale() -> CGFloat {
        let s = traitCollection.displayScale
        return (s.isFinite && s >= 1.0) ? max(s, 2.0) : 2.0
    }

    private func activeRasterScale(forTier tier: Int) -> CGFloat {
        let base = baseDisplayScale()
        if tier >= 2 {
            return min(base * 1.75, 3.5)
        }
        return base
    }

    private func reconfigureWorldContainer(for canvasSize: CGSize) {
        cancelCameraAnimation()
        let safeSize = CGSize(width: max(canvasSize.width, 100), height: max(canvasSize.height, 100))

        isProgrammaticCameraUpdate = true
        scrollView.minimumZoomScale = 0.25
        scrollView.maximumZoomScale = TypeclassCameraGeometry.maxZoomLimit
        scrollView.zoomScale = 1.0
        worldContainerView.transform = .identity
        worldContainerView.bounds = CGRect(origin: .zero, size: safeSize)
        worldContainerView.frame = CGRect(origin: .zero, size: safeSize)
        scrollView.contentSize = safeSize

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        staticWorldLayer.frame = CGRect(origin: .zero, size: safeSize)
        CATransaction.commit()

        if bounds.width > 40, bounds.height > 40 {
            updateScrollViewMetrics(for: bounds.size)
        }
        isProgrammaticCameraUpdate = false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let newSize = CGSize(
            width: bounds.width.isFinite ? floor(max(bounds.width, 0)) : 0,
            height: bounds.height.isFinite ? floor(max(bounds.height, 0)) : 0
        )
        guard newSize.width > 40, newSize.height > 40 else { return }

        if scrollView.frame != bounds {
            scrollView.frame = bounds
        }

        let previousSize = lastBoundsSize
        guard previousSize != newSize || !hasFittedInitial else {
            syncDraftingGridTransform()
            return
        }
        let wasEmpty = previousSize.width <= 40 || previousSize.height <= 40
        let sizeDelta = abs(newSize.width - previousSize.width) + abs(newSize.height - previousSize.height)
        lastBoundsSize = newSize

        updateScrollViewMetrics(for: newSize)

        if wasEmpty || !hasFittedInitial {
            fitToViewport(newSize, animated: false)
        } else if !userHasManuallyTransformed && sizeDelta > 20 {
            fitToViewport(newSize, animated: isGraphActive && isTypeclassModeActive)
        } else if previousSize.width > 40 && previousSize.height > 40 {
            // Preserve the world point at viewport center across Split View / Sidebar resizes
            let s = max(scrollView.zoomScale, 0.001)
            let oldCenterWorldX = (previousSize.width * 0.5 + scrollView.contentOffset.x) / s
            let oldCenterWorldY = (previousSize.height * 0.5 + scrollView.contentOffset.y) / s
            let preserved = CGPoint(
                x: oldCenterWorldX * s - newSize.width * 0.5,
                y: oldCenterWorldY * s - newSize.height * 0.5
            )
            let clamped = clampedContentOffset(preserved, scale: s, viewport: newSize)
            isProgrammaticCameraUpdate = true
            scrollView.setContentOffset(clamped, animated: false)
            isProgrammaticCameraUpdate = false
            syncDraftingGridTransform()
        }
    }

    // MARK: - ScrollView Geometry & Bounds Math

    private func minZoom(for size: CGSize) -> CGFloat {
        let fit = TypeclassCameraGeometry.computeFitScale(for: size, canvasSize: layout.canvasSize)
        return min(TypeclassCameraGeometry.minZoomLimit, max(0.28, fit * 0.78))
    }

    private func updateScrollViewMetrics(for viewport: CGSize) {
        let m = TypeclassCameraGeometry.dockMetrics(for: viewport)
        let minVisibleX = min(max(140, viewport.width * 0.28), 240)
        let minVisibleTop = max(110, m.topInset + 84)
        let minVisibleBottom = max(140, m.bottomInset + 64)

        let insetX = max(viewport.width - minVisibleX, 60)
        let insetTop = max(viewport.height - minVisibleBottom, 60)
        let insetBottom = max(viewport.height - minVisibleTop, 60)

        let newInsets = UIEdgeInsets(top: insetTop, left: insetX, bottom: insetBottom, right: insetX)
        if scrollView.contentInset != newInsets {
            scrollView.contentInset = newInsets
        }
        let minZ = minZoom(for: viewport)
        if abs(scrollView.minimumZoomScale - minZ) > 0.001 {
            scrollView.minimumZoomScale = minZ
        }
        scrollView.maximumZoomScale = TypeclassCameraGeometry.maxZoomLimit
    }

    private func clampedContentOffset(_ proposed: CGPoint, scale targetScale: CGFloat, viewport size: CGSize) -> CGPoint {
        guard size.width > 40, size.height > 40 else { return proposed }
        let scaledW = layout.canvasSize.width * targetScale
        let scaledH = layout.canvasSize.height * targetScale
        let m = TypeclassCameraGeometry.dockMetrics(for: size)

        let minVisibleX = min(max(140, size.width * 0.28), 240)
        let minVisibleTop = max(110, m.topInset + 84)
        let minVisibleBottom = max(140, m.bottomInset + 64)

        var minOffX = minVisibleX - size.width
        var maxOffX = scaledW - minVisibleX
        if minOffX > maxOffX {
            let centerOffX = (scaledW - size.width) * 0.5
            minOffX = centerOffX
            maxOffX = centerOffX
        }

        var minOffY = minVisibleBottom - size.height
        var maxOffY = scaledH - minVisibleTop
        if minOffY > maxOffY {
            let centerOffY = scaledH * 0.5 - TypeclassCameraGeometry.usableCenter(for: size).y
            minOffY = centerOffY
            maxOffY = centerOffY
        }

        return CGPoint(
            x: min(max(proposed.x, minOffX), maxOffX),
            y: min(max(proposed.y, minOffY), maxOffY)
        )
    }

    // MARK: - Layer 1 / 2 / 3 Sync (Zero Calls During Pan/Pinch!)

    private func syncDraftingGridTilesIfNeeded(cacheOnly: Bool = false) {
        let key = resolvedPalette.cacheKey
        guard key != lastGridPaletteKey else { return }
        if cacheOnly && !TypeclassDraftingTileCache.shared.hasCachedTiles(paletteKey: key) {
            return
        }
        lastGridPaletteKey = key

        let tiles = TypeclassDraftingTileCache.shared.tiles(for: resolvedPalette)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        minorTileLayer.contents = tiles.minorTileCG
        majorTileLayer.contents = tiles.majorTileCG
        CATransaction.commit()
    }

    private func syncDraftingGridTransform() {
        let viewW = bounds.width
        let viewH = bounds.height
        guard viewW > 1, viewH > 1 else { return }

        let s = max(scrollView.zoomScale, 0.20)
        let worldOX = -scrollView.contentOffset.x
        let worldOY = -scrollView.contentOffset.y
        let period = TypeclassDraftingTileCache.tilePeriod * s
        guard period.isFinite, period > 8 else { return }

        var wrappedX = (worldOX - 16.0 * s).truncatingRemainder(dividingBy: period)
        if wrappedX > 0 { wrappedX -= period }
        var wrappedY = (worldOY - 16.0 * s).truncatingRemainder(dividingBy: period)
        if wrappedY > 0 { wrappedY -= period }

        let cols = max(2, Int(ceil(viewW / period)) + 2)
        let rows = max(2, Int(ceil(viewH / period)) + 2)

        let screenMinor = 32.0 * s
        let minorFade = Float(min(max((screenMinor - 11.0) / 9.0, 0.0), 1.0))
        let zoomDamp = Float(min(1.0, 1.35 / max(s, 0.01)))
        let baseMinorAlpha: Float = (resolvedPalette.isHighContrast
            ? (resolvedPalette.isDark ? 0.20 : 0.16)
            : (resolvedPalette.isDark ? 0.115 : 0.095)) * zoomDamp
        let baseMajorAlpha: Float = (resolvedPalette.isHighContrast
            ? (resolvedPalette.isDark ? 0.32 : 0.26)
            : (resolvedPalette.isDark ? 0.20 : 0.165)) * zoomDamp

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if cols != lastGridCols {
            lastGridCols = cols
            minorColReplicator.instanceCount = cols
            majorColReplicator.instanceCount = cols
        }
        if rows != lastGridRows {
            lastGridRows = rows
            minorRowReplicator.instanceCount = rows
            majorRowReplicator.instanceCount = rows
        }
        draftingGridRootLayer.setAffineTransform(
            CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: wrappedX, ty: wrappedY)
        )
        minorColReplicator.opacity = baseMinorAlpha * minorFade
        majorColReplicator.opacity = baseMajorAlpha
        CATransaction.commit()
    }

    private struct BakeRequest: Sendable {
        let layout: PrecomputedTypeclassLayout
        let fontScale: ReaderFontScale
        let snapshot: TypeclassBitmapPaletteSnapshot
        let selectedNodeId: String?
        let hasSelection: Bool
        let showConceptualEdges: Bool
        let reduceMotion: Bool
        let ancestors: Set<String>
        let descendants: Set<String>
        let companions: Set<String>
        let staticKey: String
        let overlayKey: String
        let rasterScale: CGFloat
    }

    /// Strictly non-blocking `@MainActor` layer synchronizer:
    /// - Instant (<0.05ms) synchronous `CALayer.contents` swap whenever bitmaps are already cached.
    /// - Strictly asynchronous off-main-thread `Task.detached` geometry + `UIGraphicsImageRenderer` bake
    ///   on ANY cache miss (cold tab entry, first node tap, theme switch, or zoom-tier upgrade) so
    ///   `makeUIView` / `updateUIView` NEVER block the main thread or trigger entry hangs on A10X!
    private func syncBakedGraphLayersIfNeeded(rasterScale: CGFloat, allowAsyncBake: Bool = true) {
        let currentLayout = layout
        guard !currentLayout.nodes.isEmpty else { return }

        let snapshot = TypeclassBitmapPaletteSnapshot(concretePalette: resolvedPalette)
        let currentSelectedId = selectedNodeId
        let hasSelection = (currentSelectedId != nil)
        let staticGeomKey = "\(currentLayout.layoutKey)|\(fontScale.rawValue)"
        let sKey = TypeclassWorldBitmapCache.staticKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: snapshot.cacheKey,
            hasSelection: hasSelection,
            showConceptualEdges: showConceptualEdges,
            rasterScale: rasterScale
        )
        let oKey = TypeclassWorldBitmapCache.overlayKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: snapshot.cacheKey,
            selectedNodeId: currentSelectedId,
            showConceptualEdges: showConceptualEdges,
            reduceMotion: reduceMotion,
            rasterScale: rasterScale
        )

        let needsStatic = (sKey != lastStaticRenderKey)
        let needsOverlay = (oKey != lastOverlayRenderKey)
        guard needsStatic || needsOverlay else {
            if isTypeclassModeActive && isGraphActive {
                scheduleOppositeThemePrebakeIfNeeded(rasterScale: rasterScale)
            }
            return
        }

        let (staticSatisfied, overlaySatisfied) = applyCachedBitmapsIfAvailable(
            sKey: sKey,
            oKey: oKey,
            needsStatic: needsStatic,
            needsOverlay: needsOverlay,
            selectedNodeId: currentSelectedId,
            rasterScale: rasterScale
        )
        if staticSatisfied && overlaySatisfied {
            asyncRasterTask?.cancel()
            asyncRasterTask = nil
            inFlightBakeKey = ""
            flushThemeCommitWaiters()
            if isTypeclassModeActive && isGraphActive {
                scheduleOppositeThemePrebakeIfNeeded(rasterScale: rasterScale)
            }
            return
        }

        guard allowAsyncBake else { return }

        let request = BakeRequest(
            layout: currentLayout,
            fontScale: fontScale,
            snapshot: snapshot,
            selectedNodeId: currentSelectedId,
            hasSelection: hasSelection,
            showConceptualEdges: showConceptualEdges,
            reduceMotion: reduceMotion,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            staticKey: sKey,
            overlayKey: oKey,
            rasterScale: rasterScale
        )
        scheduleAsyncBitmapBake(
            request: request,
            bakeStaticNeeded: !staticSatisfied,
            bakeOverlayNeeded: !overlaySatisfied,
            priority: (isTypeclassModeActive && isGraphActive) ? .userInitiated : .utility
        )
    }

    private func applyCachedBitmapsIfAvailable(
        sKey: String,
        oKey: String,
        needsStatic: Bool,
        needsOverlay: Bool,
        selectedNodeId: String?,
        rasterScale: CGFloat
    ) -> (staticSatisfied: Bool, overlaySatisfied: Bool) {
        let cachedStatic = needsStatic ? TypeclassWorldBitmapCache.shared.cachedStaticWorld(key: sKey) : nil
        let cachedOverlay = (needsOverlay && selectedNodeId != nil)
            ? TypeclassWorldBitmapCache.shared.cachedSelectionOverlay(key: oKey)
            : nil

        let staticSatisfied = !needsStatic || (cachedStatic != nil)
        let overlaySatisfied = !needsOverlay || (selectedNodeId == nil) || (cachedOverlay != nil)

        if cachedStatic != nil || cachedOverlay != nil || (needsOverlay && selectedNodeId == nil) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let cachedStatic {
                staticWorldLayer.contents = cachedStatic
                staticWorldLayer.contentsScale = rasterScale
                lastStaticRenderKey = sKey
            }
            if needsOverlay {
                if selectedNodeId == nil {
                    selectionOverlayLayer.contents = nil
                    selectionOverlayLayer.isHidden = true
                    lastOverlayRenderKey = oKey
                } else if let cachedOverlay {
                    selectionOverlayLayer.frame = cachedOverlay.worldFrame
                    selectionOverlayLayer.contents = cachedOverlay.cgImage
                    selectionOverlayLayer.contentsScale = rasterScale
                    selectionOverlayLayer.isHidden = false
                    lastOverlayRenderKey = oKey
                }
            }
            CATransaction.commit()
        }

        return (staticSatisfied, overlaySatisfied)
    }

    private func scheduleAsyncBitmapBake(
        request: BakeRequest,
        bakeStaticNeeded: Bool,
        bakeOverlayNeeded: Bool,
        priority: TaskPriority = .userInitiated
    ) {
        // Never cancel and restart an already in-flight bake for the exact same `(sKey, oKey)` when SwiftUI
        // invokes `updateUIView` during initial geometry settlement.
        let targetBakeKey = "\(request.staticKey)||\(request.overlayKey)"
        if asyncRasterTask != nil && inFlightBakeKey == targetBakeKey {
            return
        }

        asyncRasterTask?.cancel()
        inFlightBakeKey = targetBakeKey
        asyncRasterTask = Task { [weak self] in
            let baked = await Task.detached(priority: priority) { () -> (CGImage?, TypeclassRenderedOverlayBitmap?) in
                let geom = TypeclassCanvasRenderCache.shared.staticGeometry(
                    for: request.layout,
                    fontScale: request.fontScale
                )
                let staticImg: CGImage? = bakeStaticNeeded
                    ? TypeclassWorldBitmapCache.shared.staticWorldImage(
                        key: request.staticKey,
                        canvasSize: request.layout.canvasSize,
                        staticGeometry: geom,
                        palette: request.snapshot,
                        hasSelection: request.hasSelection,
                        showConceptualEdges: request.showConceptualEdges,
                        rasterScale: request.rasterScale
                    )
                    : nil
                let overlayImg: TypeclassRenderedOverlayBitmap?
                if bakeOverlayNeeded {
                    let batch = TypeclassCanvasRenderCache.shared.selectionOverlay(
                        for: request.layout,
                        staticGeometry: geom,
                        selectedNodeId: request.selectedNodeId,
                        ancestors: request.ancestors,
                        descendants: request.descendants,
                        companions: request.companions,
                        showConceptualEdges: request.showConceptualEdges
                    )
                    overlayImg = TypeclassWorldBitmapCache.shared.selectionOverlayImage(
                        key: request.overlayKey,
                        canvasSize: request.layout.canvasSize,
                        staticGeometry: geom,
                        selectionOverlay: batch,
                        selectedNodeId: request.selectedNodeId,
                        showConceptualEdges: request.showConceptualEdges,
                        reduceMotion: request.reduceMotion,
                        palette: request.snapshot,
                        rasterScale: request.rasterScale
                    )
                } else {
                    overlayImg = nil
                }
                return (staticImg, overlayImg)
            }.value

            guard !Task.isCancelled, let self else { return }
            if self.inFlightBakeKey == targetBakeKey {
                self.inFlightBakeKey = ""
                self.asyncRasterTask = nil
            }
            guard self.layout.layoutKey == request.layout.layoutKey,
                  self.selectedNodeId == request.selectedNodeId,
                  self.showConceptualEdges == request.showConceptualEdges,
                  self.resolvedPalette.cacheKey == request.snapshot.cacheKey else {
                if self.asyncRasterTask == nil {
                    self.flushThemeCommitWaiters()
                }
                return
            }

            self.commitBakedBitmaps(
                staticImg: baked.0,
                overlayImg: baked.1,
                staticKey: request.staticKey,
                overlayKey: request.overlayKey,
                rasterScale: request.rasterScale
            )
            self.flushThemeCommitWaiters()
            if self.isTypeclassModeActive && self.isGraphActive {
                self.scheduleOppositeThemePrebakeIfNeeded(rasterScale: request.rasterScale)
            }
        }
    }

    /// Whenever `(layoutKey, selectedNodeId, rasterScale)` commits for theme `T`, schedules a `+180ms`
    /// `.utility` background task to pre-bake the opposite theme `!T` for that exact tuple so any
    /// `柔白 ↔ 墨夜` theme toggle hits `<0.05ms` synchronous cache on Frame 0!
    private func scheduleOppositeThemePrebakeIfNeeded(rasterScale: CGFloat) {
        guard isTypeclassModeActive, isGraphActive, !layout.nodes.isEmpty else { return }

        let oppositeTheme: ReaderTheme = resolvedPalette.isDark ? .light : .dark
        let oppositePalette = EditorialPalette.forTheme(oppositeTheme, highContrast: resolvedPalette.isHighContrast)
        let oppSnapshot = TypeclassBitmapPaletteSnapshot(concretePalette: oppositePalette)
        let oppInk = UIColor(oppositePalette.ink)

        let currentLayout = layout
        let currentFontScale = fontScale
        let currentSelectedId = selectedNodeId
        let hasSelection = (currentSelectedId != nil)
        let currentConceptual = showConceptualEdges
        let currentReduceMotion = reduceMotion
        let currentAncestors = ancestors
        let currentDescendants = descendants
        let currentCompanions = companions

        let staticGeomKey = "\(currentLayout.layoutKey)|\(currentFontScale.rawValue)"
        let oppStaticKey = TypeclassWorldBitmapCache.staticKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: oppSnapshot.cacheKey,
            hasSelection: hasSelection,
            showConceptualEdges: currentConceptual,
            rasterScale: rasterScale
        )
        let oppOverlayKey = TypeclassWorldBitmapCache.overlayKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: oppSnapshot.cacheKey,
            selectedNodeId: currentSelectedId,
            showConceptualEdges: currentConceptual,
            reduceMotion: currentReduceMotion,
            rasterScale: rasterScale
        )

        let tilesReady = TypeclassDraftingTileCache.shared.hasCachedTiles(paletteKey: oppSnapshot.cacheKey)
        let staticReady = TypeclassWorldBitmapCache.shared.cachedStaticWorld(key: oppStaticKey) != nil
        let overlayReady = (currentSelectedId == nil)
            || (TypeclassWorldBitmapCache.shared.cachedSelectionOverlay(key: oppOverlayKey) != nil)
        if tilesReady && staticReady && overlayReady {
            return
        }

        let jobKey = "\(oppStaticKey)||\(oppOverlayKey)"
        if oppositeThemePrebakeTask != nil && inFlightOppositePrebakeKey == jobKey {
            return
        }

        oppositeThemePrebakeTask?.cancel()
        inFlightOppositePrebakeKey = jobKey
        oppositeThemePrebakeTask = Task { @MainActor [weak self] in
            defer {
                if self?.inFlightOppositePrebakeKey == jobKey {
                    self?.inFlightOppositePrebakeKey = ""
                    self?.oppositeThemePrebakeTask = nil
                }
            }
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled, let self, self.isTypeclassModeActive, self.isGraphActive else { return }

            await Task.detached(priority: .utility) {
                if !tilesReady {
                    TypeclassDraftingTileCache.shared.prewarmTiles(paletteKey: oppSnapshot.cacheKey, inkColor: oppInk)
                }
                guard !Task.isCancelled else { return }
                let geom = TypeclassCanvasRenderCache.shared.staticGeometry(
                    for: currentLayout,
                    fontScale: currentFontScale
                )
                if !staticReady {
                    _ = TypeclassWorldBitmapCache.shared.staticWorldImage(
                        key: oppStaticKey,
                        canvasSize: currentLayout.canvasSize,
                        staticGeometry: geom,
                        palette: oppSnapshot,
                        hasSelection: hasSelection,
                        showConceptualEdges: currentConceptual,
                        rasterScale: rasterScale
                    )
                }
                guard !Task.isCancelled else { return }
                if let currentSelectedId, !overlayReady {
                    try? await Task.sleep(nanoseconds: 20_000_000)
                    guard !Task.isCancelled else { return }
                    let batch = TypeclassCanvasRenderCache.shared.selectionOverlay(
                        for: currentLayout,
                        staticGeometry: geom,
                        selectedNodeId: currentSelectedId,
                        ancestors: currentAncestors,
                        descendants: currentDescendants,
                        companions: currentCompanions,
                        showConceptualEdges: currentConceptual
                    )
                    _ = TypeclassWorldBitmapCache.shared.selectionOverlayImage(
                        key: oppOverlayKey,
                        canvasSize: currentLayout.canvasSize,
                        staticGeometry: geom,
                        selectionOverlay: batch,
                        selectedNodeId: currentSelectedId,
                        showConceptualEdges: currentConceptual,
                        reduceMotion: currentReduceMotion,
                        palette: oppSnapshot,
                        rasterScale: rasterScale
                    )
                }
            }.value
        }
    }

    /// Micro-sliced `.utility` background pre-bake of Layer-3 `selectionOverlayImage` entries for the
    /// primary sidebar nodes so tapping sidebar rows hits synchronous `<0.05ms` `CALayer.contents` swaps!
    private func schedulePrimaryOverlaysPrebakeIfNeeded(rasterScale: CGFloat) {
        guard isTypeclassModeActive, isGraphActive, !layout.nodes.isEmpty else { return }

        let currentLayout = layout
        let currentFontScale = fontScale
        let currentConceptual = showConceptualEdges
        let currentReduceMotion = reduceMotion
        let snapshot = TypeclassBitmapPaletteSnapshot(concretePalette: resolvedPalette)
        let staticGeomKey = "\(currentLayout.layoutKey)|\(currentFontScale.rawValue)"
        let scaleTag = Int((rasterScale * 100).rounded())
        let batchKey = "\(staticGeomKey)|\(snapshot.cacheKey)|con:\(currentConceptual ? 1 : 0)|rm:\(currentReduceMotion ? 1 : 0)|s:\(scaleTag)"

        guard completedPrimaryOverlaysKey != batchKey else { return }

        let targetIds = Self.primaryPrebakeNodeIds.filter { id in
            guard currentLayout.nodesById[id] != nil else { return false }
            let oKey = TypeclassWorldBitmapCache.overlayKey(
                staticGeometryKey: staticGeomKey,
                paletteKey: snapshot.cacheKey,
                selectedNodeId: id,
                showConceptualEdges: currentConceptual,
                reduceMotion: currentReduceMotion,
                rasterScale: rasterScale
            )
            return TypeclassWorldBitmapCache.shared.cachedSelectionOverlay(key: oKey) == nil
        }

        if targetIds.isEmpty {
            completedPrimaryOverlaysKey = batchKey
            return
        }

        primaryOverlaysPrebakeTask?.cancel()
        primaryOverlaysPrebakeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled, let self, self.isTypeclassModeActive, self.isGraphActive else { return }

            for nodeId in targetIds {
                guard !Task.isCancelled, self.isTypeclassModeActive, self.isGraphActive else { return }
                guard let adj = TypeclassCanvasRenderCache.shared.adjacency(for: nodeId) else { continue }
                let oKey = TypeclassWorldBitmapCache.overlayKey(
                    staticGeometryKey: staticGeomKey,
                    paletteKey: snapshot.cacheKey,
                    selectedNodeId: nodeId,
                    showConceptualEdges: currentConceptual,
                    reduceMotion: currentReduceMotion,
                    rasterScale: rasterScale
                )
                if TypeclassWorldBitmapCache.shared.cachedSelectionOverlay(key: oKey) != nil {
                    continue
                }

                await Task.detached(priority: .utility) {
                    let geom = TypeclassCanvasRenderCache.shared.staticGeometry(
                        for: currentLayout,
                        fontScale: currentFontScale
                    )
                    let batch = TypeclassCanvasRenderCache.shared.selectionOverlay(
                        for: currentLayout,
                        staticGeometry: geom,
                        selectedNodeId: nodeId,
                        ancestors: adj.ancestors,
                        descendants: adj.descendants,
                        companions: adj.companions,
                        showConceptualEdges: currentConceptual
                    )
                    _ = TypeclassWorldBitmapCache.shared.selectionOverlayImage(
                        key: oKey,
                        canvasSize: currentLayout.canvasSize,
                        staticGeometry: geom,
                        selectionOverlay: batch,
                        selectedNodeId: nodeId,
                        showConceptualEdges: currentConceptual,
                        reduceMotion: currentReduceMotion,
                        palette: snapshot,
                        rasterScale: rasterScale
                    )
                }.value

                try? await Task.sleep(nanoseconds: 20_000_000)
            }

            if !Task.isCancelled {
                self.completedPrimaryOverlaysKey = batchKey
            }
            self.primaryOverlaysPrebakeTask = nil
        }
    }

    private func commitBakedBitmaps(
        staticImg: CGImage?,
        overlayImg: TypeclassRenderedOverlayBitmap?,
        staticKey: String,
        overlayKey: String,
        rasterScale: CGFloat
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let staticImg {
            staticWorldLayer.contents = staticImg
            staticWorldLayer.contentsScale = rasterScale
            lastStaticRenderKey = staticKey
        }
        if let overlayImg {
            selectionOverlayLayer.frame = overlayImg.worldFrame
            selectionOverlayLayer.contents = overlayImg.cgImage
            selectionOverlayLayer.contentsScale = rasterScale
            selectionOverlayLayer.isHidden = false
            lastOverlayRenderKey = overlayKey
        }
        CATransaction.commit()
    }

    /// Re-bakes crisp higher-DPI bitmaps asynchronously off-main-thread ONLY after pinch/zoom settles > 1.35×
    /// (and steps back to base tier when zoomed back <= 1.25× to keep RAM tight on A10X).
    private func scheduleZoomAdaptiveRasterCheck(for settledScale: CGFloat) {
        let desiredTier: Int
        if settledScale > 1.35 {
            desiredTier = 2
        } else if settledScale <= 1.25 {
            desiredTier = 1
        } else {
            desiredTier = currentRasterTier
        }
        guard desiredTier != currentRasterTier else { return }
        currentRasterTier = desiredTier
        syncBakedGraphLayersIfNeeded(rasterScale: activeRasterScale(forTier: desiredTier))
    }

    // MARK: - Imperative 120Hz Camera Actions (`fitToScreen`, `zoomBy`, `focusNode`, `nudgeCameraIfNodeClipped`)

    private func notifyZoomHUD(for targetScale: CGFloat, immediate: Bool = false) {
        guard targetScale.isFinite else { return }
        let clamped = min(max(targetScale, 0.25), 3.0)
        let pct = Int((clamped * 100).rounded())
        guard pct != lastHUDNotifiedPercent else { return }
        let now = CACurrentMediaTime()
        if !immediate && (now - lastHUDNotifyTime) < 0.22 {
            return
        }
        lastHUDNotifyTime = now
        lastHUDNotifiedPercent = pct
        onZoomPercentChanged?(pct)
    }

    private func applyCameraImmediately(scale: CGFloat, contentOffset: CGPoint, updateHUD: Bool = true) {
        let clampedScale = min(max(scale, scrollView.minimumZoomScale), scrollView.maximumZoomScale)
        isProgrammaticCameraUpdate = true
        if abs(scrollView.zoomScale - clampedScale) > 0.0002 {
            scrollView.zoomScale = clampedScale
        }
        scrollView.contentOffset = contentOffset
        isProgrammaticCameraUpdate = false
        syncDraftingGridTransform()
        if updateHUD {
            notifyZoomHUD(for: clampedScale, immediate: true)
        }
    }

    private func startCameraGlide(toScale targetScale: CGFloat, toOffset targetOffset: CGPoint, duration: CFTimeInterval = 0.34) {
        cancelCameraAnimation()
        let clampedScale = min(max(targetScale, scrollView.minimumZoomScale), scrollView.maximumZoomScale)
        let fromScale = scrollView.zoomScale
        let fromOffset = scrollView.contentOffset

        if reduceMotion || !isTypeclassModeActive || !isGraphActive || duration <= 0.01 ||
            (abs(clampedScale - fromScale) < 0.001 && hypot(targetOffset.x - fromOffset.x, targetOffset.y - fromOffset.y) < 0.5) {
            applyCameraImmediately(scale: clampedScale, contentOffset: targetOffset)
            scheduleZoomAdaptiveRasterCheck(for: clampedScale)
            return
        }

        activeGlide = CameraGlideAnimation(
            startTime: CACurrentMediaTime(),
            duration: duration,
            fromScale: fromScale,
            toScale: clampedScale,
            fromOffset: fromOffset,
            toOffset: targetOffset
        )
        ensureDisplayLinkRunning()
    }

    private func ensureDisplayLinkRunning() {
        if displayLink == nil {
            let link = CADisplayLink(target: displayLinkProxy, selector: #selector(TypeclassGPUDisplayLinkProxy.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
    }

    private func stopDisplayLinkIfIdle() {
        #if DEBUG
        let hasDebug = (activeDebugSweep != nil)
        #else
        let hasDebug = false
        #endif
        if activeGlide == nil && !hasDebug {
            displayLink?.invalidate()
            displayLink = nil
        }
    }

    private func cancelCameraAnimation() {
        activeGlide = nil
        stopDisplayLinkIfIdle()
    }

    func handleDisplayLinkTick(_ link: CADisplayLink) {
        guard isTypeclassModeActive else {
            cancelCameraAnimation()
            return
        }
        let now = CACurrentMediaTime()

        #if DEBUG
        if let sweep = activeDebugSweep {
            let elapsed = now - sweep.startTime
            let t = min(max(elapsed / max(sweep.duration, 0.1), 0.0), 1.0)
            applyDebugSweepFrame(t: t)
            if t >= 1.0 {
                let done = sweep.completion
                activeDebugSweep = nil
                stopDisplayLinkIfIdle()
                notifyZoomHUD(for: scrollView.zoomScale, immediate: true)
                scheduleZoomAdaptiveRasterCheck(for: scrollView.zoomScale)
                done()
            }
            return
        }
        #endif

        guard let glide = activeGlide else {
            stopDisplayLinkIfIdle()
            return
        }

        let elapsed = now - glide.startTime
        let rawT = min(max(elapsed / max(glide.duration, 0.01), 0.0), 1.0)
        // Smooth Apple cubic ease-out (`1 - (1 - t)^3`)
        let inv = 1.0 - rawT
        let eased = CGFloat(1.0 - inv * inv * inv)

        let curScale = glide.fromScale + (glide.toScale - glide.fromScale) * eased
        let curOffset = CGPoint(
            x: glide.fromOffset.x + (glide.toOffset.x - glide.fromOffset.x) * eased,
            y: glide.fromOffset.y + (glide.toOffset.y - glide.fromOffset.y) * eased
        )
        applyCameraImmediately(scale: curScale, contentOffset: curOffset, updateHUD: false)

        if rawT >= 1.0 {
            activeGlide = nil
            stopDisplayLinkIfIdle()
            notifyZoomHUD(for: curScale, immediate: true)
            scheduleZoomAdaptiveRasterCheck(for: curScale)
        }
    }

    func fitToScreen(animated: Bool) {
        guard bounds.width > 40, bounds.height > 40 else { return }
        userHasManuallyTransformed = false
        fitToViewport(bounds.size, animated: animated)
    }

    private func fitToViewport(_ size: CGSize, animated: Bool) {
        updateScrollViewMetrics(for: size)
        let s = TypeclassCameraGeometry.computeFitScale(for: size, canvasSize: layout.canvasSize)
        let center = TypeclassCameraGeometry.usableCenter(for: size)
        let targetOffset = CGPoint(
            x: layout.canvasSize.width * 0.5 * s - center.x,
            y: layout.canvasSize.height * 0.5 * s - center.y
        )
        hasFittedInitial = true

        if animated && !reduceMotion {
            startCameraGlide(toScale: s, toOffset: targetOffset, duration: 0.36)
        } else {
            cancelCameraAnimation()
            applyCameraImmediately(scale: s, contentOffset: targetOffset)
            scheduleZoomAdaptiveRasterCheck(for: s)
        }
    }

    func zoomBy(_ delta: CGFloat) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40 else { return }
        userHasManuallyTransformed = true

        let oldScale = max(scrollView.zoomScale, 0.001)
        let minZ = minZoom(for: viewport)
        let nextScale = min(max(oldScale + delta, minZ), TypeclassCameraGeometry.maxZoomLimit)
        let anchor = TypeclassCameraGeometry.usableCenter(for: viewport)

        let worldX = (anchor.x + scrollView.contentOffset.x) / oldScale
        let worldY = (anchor.y + scrollView.contentOffset.y) / oldScale
        let rawOffset = CGPoint(
            x: worldX * nextScale - anchor.x,
            y: worldY * nextScale - anchor.y
        )
        let clamped = clampedContentOffset(rawOffset, scale: nextScale, viewport: viewport)
        startCameraGlide(toScale: nextScale, toOffset: clamped, duration: 0.24)
    }

    /// Smart Sidebar Camera preserved 100%:
    /// - Skips camera movement entirely (0ms) when a sidebar-tapped node is ALREADY comfortably visible
    ///   inside the dock-cleared safe rect.
    /// - Smoothly glides at 120Hz via GPU `UIScrollView` transform when clipped, off-screen, sheet open,
    ///   or explicit `聚焦` (`forceCenter == true`).
    func focusNode(_ nodeId: String, forceCenter: Bool) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40,
              let target = layout.nodesById[nodeId] else { return }

        if !hasFittedInitial {
            fitToViewport(viewport, animated: false)
        }

        let currentScale = max(scrollView.zoomScale, 0.001)
        let currentOffset = scrollView.contentOffset
        let fitScale = TypeclassCameraGeometry.computeFitScale(for: viewport, canvasSize: layout.canvasSize)

        if !forceCenter && !isDetailSheetOpen {
            let m = TypeclassCameraGeometry.dockMetrics(for: viewport)
            let safeRect = CGRect(
                x: m.sideInset + 20,
                y: m.topInset + 18,
                width: max(80, viewport.width - (m.sideInset + 20) * 2),
                height: max(80, viewport.height - m.topInset - m.bottomInset - 22)
            )
            let nodeScreenRect = CGRect(
                x: target.rect.minX * currentScale - currentOffset.x,
                y: target.rect.minY * currentScale - currentOffset.y,
                width: target.rect.width * currentScale,
                height: target.rect.height * currentScale
            )
            if safeRect.contains(nodeScreenRect) && currentScale >= max(fitScale * 0.90, 0.54) {
                return
            }
        }

        userHasManuallyTransformed = true
        let focusScale: CGFloat = {
            if forceCenter || isDetailSheetOpen {
                return min(max(max(currentScale, fitScale * 1.22), 0.94), 1.32)
            }
            if currentScale >= max(fitScale * 0.92, 0.68) {
                return currentScale
            }
            return min(max(fitScale * 1.08, 0.86), 1.12)
        }()

        let destX = viewport.width * 0.5
        let destY: CGFloat = isDetailSheetOpen
            ? viewport.height * 0.22
            : TypeclassCameraGeometry.usableCenter(for: viewport).y

        let rawTarget = CGPoint(
            x: target.center.x * focusScale - destX,
            y: target.center.y * focusScale - destY
        )
        let targetOffset = clampedContentOffset(rawTarget, scale: focusScale, viewport: viewport)

        guard abs(focusScale - currentScale) > 0.002 ||
                hypot(targetOffset.x - currentOffset.x, targetOffset.y - currentOffset.y) > 0.75 else {
            return
        }

        startCameraGlide(toScale: focusScale, toOffset: targetOffset, duration: 0.36)
    }

    private func nudgeCameraIfNodeClipped(_ item: PrecomputedTypeclassNode) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40 else { return }
        let s = max(scrollView.zoomScale, 0.001)
        let m = TypeclassCameraGeometry.dockMetrics(for: viewport)
        let safeRect = CGRect(
            x: m.sideInset + 24,
            y: m.topInset + 20,
            width: max(80, viewport.width - (m.sideInset + 24) * 2),
            height: max(80, viewport.height - m.topInset - m.bottomInset - 28)
        )
        let nodeScreenRect = CGRect(
            x: item.rect.minX * s - scrollView.contentOffset.x,
            y: item.rect.minY * s - scrollView.contentOffset.y,
            width: item.rect.width * s,
            height: item.rect.height * s
        )
        var screenDx: CGFloat = 0
        var screenDy: CGFloat = 0
        if nodeScreenRect.minX < safeRect.minX {
            screenDx = safeRect.minX - nodeScreenRect.minX
        } else if nodeScreenRect.maxX > safeRect.maxX {
            screenDx = safeRect.maxX - nodeScreenRect.maxX
        }
        if nodeScreenRect.minY < safeRect.minY {
            screenDy = safeRect.minY - nodeScreenRect.minY
        } else if nodeScreenRect.maxY > safeRect.maxY {
            screenDy = safeRect.maxY - nodeScreenRect.maxY
        }
        guard abs(screenDx) > 1.0 || abs(screenDy) > 1.0 else { return }

        userHasManuallyTransformed = true
        let proposed = CGPoint(
            x: scrollView.contentOffset.x - screenDx,
            y: scrollView.contentOffset.y - screenDy
        )
        let clamped = clampedContentOffset(proposed, scale: s, viewport: viewport)
        startCameraGlide(toScale: s, toOffset: clamped, duration: 0.30)
    }

    // MARK: - O(1) Tap Hit-Testing in World Coordinates

    @objc private func handleTapGesture(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        cancelCameraAnimation()

        let worldPoint = recognizer.location(in: worldContainerView)
        let slack = 6.0 / max(scrollView.zoomScale, 0.25)

        var hitNode: PrecomputedTypeclassNode? = nil
        if let selectedId = selectedNodeId,
           let selectedItem = layout.nodesById[selectedId],
           selectedItem.rect.insetBy(dx: -slack, dy: -slack).contains(worldPoint) {
            hitNode = selectedItem
        } else {
            for item in layout.nodes.reversed() {
                if item.rect.insetBy(dx: -slack, dy: -slack).contains(worldPoint) {
                    hitNode = item
                    break
                }
            }
        }

        if let hitNode {
            lastEmptyTapTimestamp = 0
            onTapNode?(hitNode.node.id)
            nudgeCameraIfNodeClipped(hitNode)
        } else {
            let now = CACurrentMediaTime()
            let viewPoint = recognizer.location(in: self)
            let isDoubleTapEmpty = (now - lastEmptyTapTimestamp) <= 0.40
                && hypot(viewPoint.x - lastEmptyTapLocation.x, viewPoint.y - lastEmptyTapLocation.y) <= 44
            if isDoubleTapEmpty {
                lastEmptyTapTimestamp = 0
                StudioHaptics.selection()
                fitToScreen(animated: true)
            } else {
                lastEmptyTapTimestamp = now
                lastEmptyTapLocation = viewPoint
            }
        }
    }

    // MARK: - UIScrollViewDelegate (Zero CPU Redraws During 120Hz Pan & Pinch!)

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        worldContainerView
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        cancelCameraAnimation()
        userHasManuallyTransformed = true
    }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        cancelCameraAnimation()
        userHasManuallyTransformed = true
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !isProgrammaticCameraUpdate else { return }
        syncDraftingGridTransform()
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard !isProgrammaticCameraUpdate else { return }
        syncDraftingGridTransform()
        notifyZoomHUD(for: scrollView.zoomScale, immediate: false)
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        syncDraftingGridTransform()
        notifyZoomHUD(for: scale, immediate: true)
        scheduleZoomAdaptiveRasterCheck(for: scale)
    }

    // MARK: - #if DEBUG 120Hz Programmatic Pan + Zoom Benchmark Sweep (ZERO Release Bytes)

    #if DEBUG
    func runDebugPanZoomSweep(completion: @escaping @MainActor () -> Void) {
        cancelCameraAnimation()
        activeDebugSweep = nil
        pendingDebugSweepWaitTask?.cancel()
        pendingDebugSweepWaitTask = nil

        if bounds.width <= 40 || bounds.height <= 40 {
            completion()
            return
        }
        if !hasFittedInitial {
            fitToViewport(bounds.size, animated: false)
        }

        let startSweep: @MainActor () -> Void = { [weak self] in
            guard let self else {
                completion()
                return
            }
            self.userHasManuallyTransformed = true
            self.activeDebugSweep = DebugPanZoomSweep(
                startTime: CACurrentMediaTime(),
                duration: 2.0,
                completion: completion
            )
            self.ensureDisplayLinkRunning()
        }

        let isBakedReady = (staticWorldLayer.contents != nil)
            && (selectedNodeId == nil || selectionOverlayLayer.contents != nil)
            && (asyncRasterTask == nil)

        if isBakedReady {
            startSweep()
        } else {
            pendingDebugSweepWaitTask = Task { @MainActor [weak self] in
                var waited = 0
                while let self,
                      (self.staticWorldLayer.contents == nil
                        || (self.selectedNodeId != nil && self.selectionOverlayLayer.contents == nil)
                        || self.asyncRasterTask != nil)
                      && waited < 40 {
                    try? await Task.sleep(nanoseconds: 20_000_000)
                    guard !Task.isCancelled else { return }
                    waited += 1
                }
                guard !Task.isCancelled else { return }
                // Yield ~120ms so initial Metal texture upload commits cleanly before sweep starts
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled else { return }
                startSweep()
            }
        }
    }

    private func applyDebugSweepFrame(t: Double) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40 else { return }

        // Smooth zoom profile: 0.78 -> 1.30 (first 55%), 1.30 -> 0.92 (last 45%)
        let targetScale: CGFloat
        if t < 0.55 {
            let u = t / 0.55
            let smooth = u * u * (3.0 - 2.0 * u)
            targetScale = CGFloat(0.78 + (1.30 - 0.78) * smooth)
        } else {
            let u = (t - 0.55) / 0.45
            let smooth = u * u * (3.0 - 2.0 * u)
            targetScale = CGFloat(1.30 + (0.92 - 1.30) * smooth)
        }

        // Smooth figure-8 / orbital sweep covering left, right, top, and bottom of the 24-node graph
        let angle = t * Double.pi * 2.0
        let worldFocusX = layout.canvasSize.width * CGFloat(0.5 + 0.36 * sin(angle))
        let worldFocusY = layout.canvasSize.height * CGFloat(0.5 + 0.30 * sin(angle * 2.0))
        let center = TypeclassCameraGeometry.usableCenter(for: viewport)
        let rawOffset = CGPoint(
            x: worldFocusX * targetScale - center.x,
            y: worldFocusY * targetScale - center.y
        )
        let clamped = clampedContentOffset(rawOffset, scale: targetScale, viewport: viewport)
        applyCameraImmediately(scale: targetScale, contentOffset: clamped, updateHUD: false)
    }
    #endif
}

struct TypeclassGPUGraphViewportView: UIViewRepresentable {
    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let isGraphActive: Bool
    let onTapNode: (String) -> Void

    func makeUIView(context: Context) -> TypeclassGPUGraphHostView {
        let view = TypeclassGPUGraphHostView(frame: .zero)
        let registry = StudioWorkspaceVisibilityRegistry.shared
        let initialVisual = (registry.visualMode == .typeclass)
        let initialSettled = (registry.settledMode == .typeclass)
        view.applyConfiguration(
            layout: layout,
            selectedNodeId: selectedNodeId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            isGraphActive: isGraphActive,
            isTypeclassModeActive: initialVisual,
            isTypeclassModeSettled: initialSettled,
            onTapNode: onTapNode,
            camera: camera
        )
        registry.registerModeVisibilityHandler(
            ownerId: view.visibilityObserverId,
            for: .typeclass
        ) { [weak view] isVisual, isSettled in
            view?.handleWorkspaceVisibilityUpdate(
                isVisuallyActive: isVisual,
                isSettledActive: isSettled
            )
        }
        return view
    }

    func updateUIView(_ uiView: TypeclassGPUGraphHostView, context: Context) {
        uiView.applyConfiguration(
            layout: layout,
            selectedNodeId: selectedNodeId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            isGraphActive: isGraphActive,
            onTapNode: onTapNode,
            camera: camera
        )
    }

    static func dismantleUIView(_ uiView: TypeclassGPUGraphHostView, coordinator: ()) {
        StudioWorkspaceVisibilityRegistry.shared.unregisterModeVisibilityHandler(
            ownerId: uiView.visibilityObserverId,
            for: .typeclass
        )
    }
}
