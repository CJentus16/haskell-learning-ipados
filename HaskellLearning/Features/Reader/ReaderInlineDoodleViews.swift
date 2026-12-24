import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// MARK: - Pure UIKit 120Hz Viewport-Culled Persisted Ink Layer (Cached Document-Space CGPaths, Zero Scroll Alloc)

private struct ReaderInkStrokeCacheKey: Hashable {
    let id: UUID
    let pointCount: Int
}

private struct ReaderCGPressureWidthBucket {
    let path: CGPath
    let lineWidth: CGFloat
}

private enum ReaderCachedCGStrokeGeometry {
    case empty
    case singleDot(CGRect)
    case uniform(path: CGPath, lineWidth: CGFloat)
    case pressureBuckets([ReaderCGPressureWidthBucket])
}

/// Non-observable cache holding precomputed document-space immutable `CGPath`s keyed by
/// `(stroke.id, stroke.points.count)` so 120Hz CoreGraphics scrolling allocates 0 paths per frame.
@MainActor
private final class ReaderInkCGPathCache {
    private var entries: [ReaderInkStrokeCacheKey: ReaderCachedCGStrokeGeometry] = [:]
    private var lastChapterId: Int = -1
    private var lastRevision: Int = -1

    func reconcileIfNeeded(chapterId: Int, revision: Int, strokes: [ReaderInkStroke]) {
        if lastChapterId != chapterId {
            entries.removeAll(keepingCapacity: true)
            lastChapterId = chapterId
            lastRevision = revision
            return
        }
        guard lastRevision != revision else { return }
        lastRevision = revision
        if entries.count > strokes.count {
            var liveKeys = Set<ReaderInkStrokeCacheKey>()
            liveKeys.reserveCapacity(strokes.count)
            for stroke in strokes {
                liveKeys.insert(ReaderInkStrokeCacheKey(id: stroke.id, pointCount: stroke.points.count))
            }
            entries = entries.filter { liveKeys.contains($0.key) }
        }
    }

    func geometry(for stroke: ReaderInkStroke) -> ReaderCachedCGStrokeGeometry {
        let key = ReaderInkStrokeCacheKey(id: stroke.id, pointCount: stroke.points.count)
        if let cached = entries[key] {
            return cached
        }
        let built = Self.buildDocumentGeometry(for: stroke)
        entries[key] = built
        return built
    }

    private static func buildDocumentGeometry(for stroke: ReaderInkStroke) -> ReaderCachedCGStrokeGeometry {
        let pts = stroke.points
        guard !pts.isEmpty else { return .empty }

        if pts.count == 1 {
            let p = CGPoint(x: pts[0].dxFromCenter, y: pts[0].contentY)
            let w = stroke.tool == .pen
                ? stroke.baseWidth * (0.68 + 0.55 * pts[0].pressure)
                : stroke.baseWidth
            let r = max(1.1, w * 0.5)
            return .singleDot(CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        }

        if stroke.tool == .pen, let pressureBounds = pressureRangeIfNoticeable(pts) {
            return .pressureBuckets(
                buildPressureQuantizedCGPaths(
                    pts,
                    baseWidth: stroke.baseWidth,
                    minPressure: pressureBounds.min,
                    maxPressure: pressureBounds.max
                )
            )
        }

        return .uniform(
            path: buildDocumentSmoothQuadraticCGPath(pts),
            lineWidth: stroke.baseWidth
        )
    }

    private static func pressureRangeIfNoticeable(_ pts: [ReaderInkPoint]) -> (min: CGFloat, max: CGFloat)? {
        guard pts.count >= 3 else { return nil }
        var lo = pts[0].pressure
        var hi = pts[0].pressure
        for pt in pts {
            if pt.pressure < lo { lo = pt.pressure }
            if pt.pressure > hi { hi = pt.pressure }
        }
        return (hi - lo) > 0.14 ? (lo, hi) : nil
    }

    private static func buildDocumentSmoothQuadraticCGPath(_ pts: [ReaderInkPoint]) -> CGPath {
        let path = CGMutablePath()
        let first = CGPoint(x: pts[0].dxFromCenter, y: pts[0].contentY)
        path.move(to: first)

        if pts.count == 2 {
            path.addLine(to: CGPoint(x: pts[1].dxFromCenter, y: pts[1].contentY))
            return path.copy() ?? path
        }

        let second = CGPoint(x: pts[1].dxFromCenter, y: pts[1].contentY)
        path.addLine(to: CGPoint(x: (first.x + second.x) * 0.5, y: (first.y + second.y) * 0.5))

        for i in 1..<(pts.count - 1) {
            let curr = CGPoint(x: pts[i].dxFromCenter, y: pts[i].contentY)
            let next = CGPoint(x: pts[i + 1].dxFromCenter, y: pts[i + 1].contentY)
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            path.addQuadCurve(to: mid, control: curr)
        }

        let last = CGPoint(x: pts[pts.count - 1].dxFromCenter, y: pts[pts.count - 1].contentY)
        path.addLine(to: last)
        return path.copy() ?? path
    }

    /// Quantizes Apple Pencil pressure-modulated pen segments into 5 immutable `CGPath` width buckets
    /// computed ONCE per stroke, reducing 100–300 per-segment draws per frame down to <= 5 cached draws.
    private static func buildPressureQuantizedCGPaths(
        _ pts: [ReaderInkPoint],
        baseWidth: CGFloat,
        minPressure: CGFloat,
        maxPressure: CGFloat
    ) -> [ReaderCGPressureWidthBucket] {
        let bucketCount = 5
        let bucketPaths = (0..<bucketCount).map { _ in CGMutablePath() }
        var bucketHasSegments = Array(repeating: false, count: bucketCount)
        var bucketLastPoints: [CGPoint?] = Array(repeating: nil, count: bucketCount)
        let span = max(maxPressure - minPressure, 0.001)
        let maxBucketIdx = bucketCount - 1

        @inline(__always)
        func bucketIndex(for pressure: CGFloat) -> Int {
            let t = (pressure - minPressure) / span
            return min(max(Int((t * CGFloat(maxBucketIdx)).rounded()), 0), maxBucketIdx)
        }

        @inline(__always)
        func appendLine(bucket: Int, from: CGPoint, to: CGPoint) {
            if bucketLastPoints[bucket] != from {
                bucketPaths[bucket].move(to: from)
            }
            bucketPaths[bucket].addLine(to: to)
            bucketLastPoints[bucket] = to
            bucketHasSegments[bucket] = true
        }

        @inline(__always)
        func appendQuad(bucket: Int, from: CGPoint, control: CGPoint, to: CGPoint) {
            if bucketLastPoints[bucket] != from {
                bucketPaths[bucket].move(to: from)
            }
            bucketPaths[bucket].addQuadCurve(to: to, control: control)
            bucketLastPoints[bucket] = to
            bucketHasSegments[bucket] = true
        }

        let p0 = CGPoint(x: pts[0].dxFromCenter, y: pts[0].contentY)
        let p1 = CGPoint(x: pts[1].dxFromCenter, y: pts[1].contentY)
        var prevMid = CGPoint(x: (p0.x + p1.x) * 0.5, y: (p0.y + p1.y) * 0.5)

        appendLine(bucket: bucketIndex(for: pts[0].pressure), from: p0, to: prevMid)

        for i in 1..<(pts.count - 1) {
            let curr = CGPoint(x: pts[i].dxFromCenter, y: pts[i].contentY)
            let next = CGPoint(x: pts[i + 1].dxFromCenter, y: pts[i + 1].contentY)
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            appendQuad(bucket: bucketIndex(for: pts[i].pressure), from: prevMid, control: curr, to: mid)
            prevMid = mid
        }

        let lastPt = pts[pts.count - 1]
        let last = CGPoint(x: lastPt.dxFromCenter, y: lastPt.contentY)
        appendLine(bucket: bucketIndex(for: lastPt.pressure), from: prevMid, to: last)

        var result: [ReaderCGPressureWidthBucket] = []
        result.reserveCapacity(bucketCount)
        for idx in 0..<bucketCount where bucketHasSegments[idx] {
            let bucketPressure = minPressure + span * (CGFloat(idx) / CGFloat(maxBucketIdx))
            let width = baseWidth * (0.62 + 0.68 * bucketPressure)
            let frozen = bucketPaths[idx].copy() ?? bucketPaths[idx]
            result.append(ReaderCGPressureWidthBucket(path: frozen, lineWidth: width))
        }
        return result
    }
}

/// Pure UIKit CoreGraphics persisted ink view driven imperatively at 120Hz via `ReaderInkScrollBridge`.
/// Guarantees strictly ZERO SwiftUI `body` evaluations while scrolling even on heavily doodled chapters!
public final class ReaderPersistedInkUIView: UIView {
    private let pathCache = ReaderInkCGPathCache()
    private var strokes: [ReaderInkStroke] = []
    private var chapterId: Int = 0
    private var renderRevision: Int = -1
    private var isInkHidden: Bool = false
    private var currentOffsetY: CGFloat = 0

    private weak var boundScrollBridge: ReaderInkScrollBridge?
    private var scrollListenerToken: UUID?

    // Static precomputed CGColors for curated presets (zero Color->UIColor bridging per stroke at 120Hz)
    private static let blackPenLight = UIColor(red: 0x18 / 255.0, green: 0x1B / 255.0, blue: 0x22 / 255.0, alpha: 0.92).cgColor
    private static let blackPenDark = UIColor(red: 0xF0 / 255.0, green: 0xF2 / 255.0, blue: 0xF7 / 255.0, alpha: 0.92).cgColor
    private static let blackHighlighterLight = UIColor(red: 0x18 / 255.0, green: 0x1B / 255.0, blue: 0x22 / 255.0, alpha: 0.18).cgColor
    private static let blackHighlighterDark = UIColor(red: 0xF0 / 255.0, green: 0xF2 / 255.0, blue: 0xF7 / 255.0, alpha: 0.24).cgColor
    private static let redPenLight = UIColor(red: 0xC8 / 255.0, green: 0x37 / 255.0, blue: 0x37 / 255.0, alpha: 0.95).cgColor
    private static let redPenDark = UIColor(red: 0xF0 / 255.0, green: 0x68 / 255.0, blue: 0x68 / 255.0, alpha: 0.95).cgColor
    private static let redHighlighterLight = UIColor(red: 0xC8 / 255.0, green: 0x37 / 255.0, blue: 0x37 / 255.0, alpha: 0.24).cgColor
    private static let redHighlighterDark = UIColor(red: 0xF0 / 255.0, green: 0x68 / 255.0, blue: 0x68 / 255.0, alpha: 0.26).cgColor

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
        clearsContextBeforeDrawing = true
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: ReaderPersistedInkUIView, _) in
            if !self.strokes.isEmpty && !self.isInkHidden {
                self.setNeedsDisplay()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func bind(scrollBridge: ReaderInkScrollBridge) {
        if boundScrollBridge === scrollBridge, scrollListenerToken != nil {
            if currentOffsetY != scrollBridge.contentOffsetY {
                handleImperativeScroll(offsetY: scrollBridge.contentOffsetY)
            }
            return
        }
        detachScrollListener()
        boundScrollBridge = scrollBridge
        currentOffsetY = scrollBridge.contentOffsetY
        scrollListenerToken = scrollBridge.addImperativeScrollListener { [weak self] offsetY, _, _ in
            self?.handleImperativeScroll(offsetY: offsetY)
        }
    }

    func detachScrollListener() {
        if let token = scrollListenerToken, let bridge = boundScrollBridge {
            bridge.removeImperativeScrollListener(token)
        }
        scrollListenerToken = nil
        boundScrollBridge = nil
    }

    func updateContent(
        chapterId: Int,
        revision: Int,
        strokes: [ReaderInkStroke],
        isInkHidden: Bool
    ) {
        let changed = self.chapterId != chapterId
            || self.renderRevision != revision
            || self.isInkHidden != isInkHidden
        guard changed else { return }

        self.chapterId = chapterId
        self.renderRevision = revision
        self.strokes = strokes
        self.isInkHidden = isInkHidden
        pathCache.reconcileIfNeeded(chapterId: chapterId, revision: revision, strokes: strokes)
        setNeedsDisplay()
    }

    private func handleImperativeScroll(offsetY: CGFloat) {
        guard currentOffsetY != offsetY else { return }
        currentOffsetY = offsetY
        guard !strokes.isEmpty && !isInkHidden else { return }
        setNeedsDisplay()
    }

    public override func draw(_ rect: CGRect) {
        guard !isInkHidden, !strokes.isEmpty, let ctx = UIGraphicsGetCurrentContext() else { return }

        let scrollY = currentOffsetY
        let minVisibleY = scrollY - 100
        let maxVisibleY = scrollY + bounds.height + 100
        let centerX = bounds.width * 0.5

        ctx.saveGState()
        ctx.translateBy(x: centerX, y: -scrollY)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Pass 1: Translucent highlighters underneath prose annotations
        for stroke in strokes where stroke.tool == .highlighter {
            guard stroke.maxY >= minVisibleY && stroke.minY <= maxVisibleY else { continue }
            drawCachedStroke(
                stroke,
                geometry: pathCache.geometry(for: stroke),
                in: ctx
            )
        }

        // Pass 2: Crisp pen ink on top
        for stroke in strokes where stroke.tool == .pen {
            guard stroke.maxY >= minVisibleY && stroke.minY <= maxVisibleY else { continue }
            drawCachedStroke(
                stroke,
                geometry: pathCache.geometry(for: stroke),
                in: ctx
            )
        }

        ctx.restoreGState()
    }

    private func resolvedCGColor(for stroke: ReaderInkStroke) -> CGColor {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let isHighlighter = stroke.tool == .highlighter
        switch stroke.colorId {
        case .black:
            if isHighlighter {
                return isDark ? Self.blackHighlighterDark : Self.blackHighlighterLight
            }
            return isDark ? Self.blackPenDark : Self.blackPenLight
        case .red:
            if isHighlighter {
                return isDark ? Self.redHighlighterDark : Self.redHighlighterLight
            }
            return isDark ? Self.redPenDark : Self.redPenLight
        case .custom:
            let hex = stroke.customHex ?? ReaderDoodleInkColor.defaultCustomHex
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            let alpha: CGFloat = isHighlighter ? 0.26 : 0.95
            return UIColor(red: r, green: g, blue: b, alpha: alpha).cgColor
        }
    }

    private func drawCachedStroke(
        _ stroke: ReaderInkStroke,
        geometry: ReaderCachedCGStrokeGeometry,
        in ctx: CGContext
    ) {
        let cgColor = resolvedCGColor(for: stroke)
        switch geometry {
        case .empty:
            return
        case .singleDot(let dotRect):
            ctx.setFillColor(cgColor)
            ctx.fillEllipse(in: dotRect)
        case .uniform(let path, let lineWidth):
            ctx.setStrokeColor(cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.addPath(path)
            ctx.strokePath()
        case .pressureBuckets(let buckets):
            ctx.setStrokeColor(cgColor)
            for bucket in buckets {
                ctx.setLineWidth(bucket.lineWidth)
                ctx.addPath(bucket.path)
                ctx.strokePath()
            }
        }
    }
}

private struct ReaderPersistedInkRepresentable: UIViewRepresentable {
    let chapterId: Int
    let revision: Int
    let strokes: [ReaderInkStroke]
    let isInkHidden: Bool
    let scrollBridge: ReaderInkScrollBridge

    func makeUIView(context: Context) -> ReaderPersistedInkUIView {
        let view = ReaderPersistedInkUIView(frame: .zero)
        view.bind(scrollBridge: scrollBridge)
        view.updateContent(
            chapterId: chapterId,
            revision: revision,
            strokes: strokes,
            isInkHidden: isInkHidden
        )
        return view
    }

    func updateUIView(_ uiView: ReaderPersistedInkUIView, context: Context) {
        uiView.bind(scrollBridge: scrollBridge)
        uiView.updateContent(
            chapterId: chapterId,
            revision: revision,
            strokes: strokes,
            isInkHidden: isInkHidden
        )
    }

    static func dismantleUIView(_ uiView: ReaderPersistedInkUIView, coordinator: ()) {
        uiView.detachScrollListener()
    }
}

/// Viewport-sized pure UIKit CoreGraphics ink layer overlaid on the Reader ScrollView with `.allowsHitTesting(false)`.
/// Short-circuits completely when empty/hidden and receives 120Hz scroll updates imperatively (0 SwiftUI body diffs!).
public struct ReaderPersistedInkLayer: View {
    public let doodleStore: ReaderDoodleStore
    public let scrollBridge: ReaderInkScrollBridge
    public let isDark: Bool

    public init(doodleStore: ReaderDoodleStore, scrollBridge: ReaderInkScrollBridge, isDark: Bool = false) {
        self.doodleStore = doodleStore
        self.scrollBridge = scrollBridge
        self.isDark = isDark
    }

    public var body: some View {
        if doodleStore.hasStrokes && !doodleStore.isInkHidden {
            ReaderPersistedInkRepresentable(
                chapterId: doodleStore.chapterId,
                revision: doodleStore.renderRevision,
                strokes: doodleStore.strokes,
                isInkHidden: doodleStore.isInkHidden,
                scrollBridge: scrollBridge
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - 120fps Viewport-Sized Live Inline Drawing Capture Overlay (Apple Pencil + Finger)

/// Mounted ONLY while `isDoodleMode == true`. Strictly viewport-sized (zero giant UIScrollView RAM allocation).
/// Supports simultaneous Apple Pencil drawing even when finger input is toggled to `翻页` (scroll) mode!
public struct ReaderLiveDoodleOverlay: UIViewRepresentable {
    public let doodleStore: ReaderDoodleStore
    public let scrollBridge: ReaderInkScrollBridge
    public let isDark: Bool
    public let tool: ReaderDoodleTool
    public let colorId: ReaderDoodleInkColor
    public let customHex: UInt32
    public let allowsFingerDrawing: Bool

    public init(
        doodleStore: ReaderDoodleStore,
        scrollBridge: ReaderInkScrollBridge,
        isDark: Bool = false,
        tool: ReaderDoodleTool,
        colorId: ReaderDoodleInkColor,
        customHex: UInt32 = ReaderDoodleInkColor.defaultCustomHex,
        allowsFingerDrawing: Bool
    ) {
        self.doodleStore = doodleStore
        self.scrollBridge = scrollBridge
        self.isDark = isDark
        self.tool = tool
        self.colorId = colorId
        self.customHex = customHex
        self.allowsFingerDrawing = allowsFingerDrawing
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(doodleStore: doodleStore)
    }

    public func makeUIView(context: Context) -> ReaderLiveDoodleUIView {
        let view = ReaderLiveDoodleUIView(doodleStore: doodleStore, scrollBridge: scrollBridge)
        view.activeTool = tool
        view.activeColor = colorId
        view.activeCustomHex = customHex
        view.allowsFingerDrawing = allowsFingerDrawing

        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = context.coordinator
        view.addInteraction(pencilInteraction)

        return view
    }

    public func updateUIView(_ uiView: ReaderLiveDoodleUIView, context: Context) {
        context.coordinator.doodleStore = doodleStore
        if uiView.activeTool != tool {
            uiView.activeTool = tool
        }
        if uiView.activeColor != colorId {
            uiView.activeColor = colorId
        }
        if uiView.activeCustomHex != customHex {
            uiView.activeCustomHex = customHex
        }
        if uiView.allowsFingerDrawing != allowsFingerDrawing {
            uiView.allowsFingerDrawing = allowsFingerDrawing
        }
        uiView.syncPencilPassiveGestureAttachment()
    }

    public static func dismantleUIView(_ uiView: ReaderLiveDoodleUIView, coordinator: Coordinator) {
        uiView.teardown()
    }

    public final class Coordinator: NSObject, UIPencilInteractionDelegate {
        var doodleStore: ReaderDoodleStore

        init(doodleStore: ReaderDoodleStore) {
            self.doodleStore = doodleStore
        }

        public func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                StudioHaptics.selection()
                self.doodleStore.togglePenAndEraser()
            }
        }
    }
}

/// Pencil-only gesture recognizer attached to the container view ONLY while finger input is in `翻页` scroll mode,
/// letting fingers scroll SwiftUI's `ScrollView` natively while Apple Pencil immediately writes on the chapter!
private final class PencilOnlyDoodleGestureRecognizer: UIGestureRecognizer {
    weak var targetCanvasView: ReaderLiveDoodleUIView?
    var bottomDockExclusionHeight: CGFloat = 96

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        cancelsTouchesInView = true
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            state = .failed
            return
        }
        let loc = touch.location(in: canvas)
        if loc.y >= canvas.bounds.height - bottomDockExclusionHeight {
            state = .failed
            return
        }
        state = .began
        canvas.handleExternalTouchBegan(touch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            return
        }
        state = .changed
        canvas.handleExternalTouchMoved(touch, event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first(where: { $0.type == .pencil }),
              let canvas = targetCanvasView else {
            state = .ended
            return
        }
        canvas.handleExternalTouchEnded(touch, event: event)
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        targetCanvasView?.handleExternalTouchCancelled()
        state = .cancelled
    }
}

/// Lightweight 120Hz CoreGraphics live-stroke drawing view (renders ONLY the active in-progress stroke).
public final class ReaderLiveDoodleUIView: UIView, UIGestureRecognizerDelegate {
    private let doodleStore: ReaderDoodleStore
    private let scrollBridge: ReaderInkScrollBridge

    private var effectiveIsDark: Bool {
        traitCollection.userInterfaceStyle == .dark
    }
    var activeTool: ReaderDoodleTool = .pen
    var activeColor: ReaderDoodleInkColor = .black
    var activeCustomHex: UInt32 = ReaderDoodleInkColor.defaultCustomHex
    var allowsFingerDrawing: Bool = true {
        didSet {
            isUserInteractionEnabled = allowsFingerDrawing
            syncPencilPassiveGestureAttachment()
        }
    }

    private var activeTouch: UITouch?
    private var activeStrokeTool: ReaderDoodleTool = .pen
    private var activeStrokeColor: ReaderDoodleInkColor = .black
    private var activeStrokeCustomHex: UInt32?
    private var activeStrokeWidth: CGFloat = 2.4
    private var activePoints: [ReaderInkPoint] = []
    private var lastViewportPoint: CGPoint?
    private var eraserReticlePoint: CGPoint?

    private weak var attachedPencilHostView: UIView?
    private var passivePencilRecognizer: PencilOnlyDoodleGestureRecognizer?

    init(doodleStore: ReaderDoodleStore, scrollBridge: ReaderInkScrollBridge) {
        self.doodleStore = doodleStore
        self.scrollBridge = scrollBridge
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        contentMode = .redraw
        isUserInteractionEnabled = true
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: ReaderLiveDoodleUIView, _) in
            self.setNeedsDisplay()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            syncPencilPassiveGestureAttachment()
        } else {
            detachPassivePencilRecognizer()
        }
    }

    public override func willMove(toSuperview newSuperview: UIView?) {
        super.willMove(toSuperview: newSuperview)
        if newSuperview == nil {
            detachPassivePencilRecognizer()
        }
    }

    func teardown() {
        cancelActiveInput()
        detachPassivePencilRecognizer()
    }

    func syncPencilPassiveGestureAttachment() {
        if allowsFingerDrawing {
            detachPassivePencilRecognizer()
            return
        }
        guard let host = superview else { return }
        if attachedPencilHostView === host && passivePencilRecognizer != nil {
            return
        }
        detachPassivePencilRecognizer()
        let recognizer = PencilOnlyDoodleGestureRecognizer(target: nil, action: nil)
        recognizer.targetCanvasView = self
        recognizer.delegate = self
        host.addGestureRecognizer(recognizer)
        attachedPencilHostView = host
        passivePencilRecognizer = recognizer
    }

    private func detachPassivePencilRecognizer() {
        if let recognizer = passivePencilRecognizer, let host = attachedPencilHostView {
            host.removeGestureRecognizer(recognizer)
        }
        passivePencilRecognizer?.targetCanvasView = nil
        passivePencilRecognizer = nil
        attachedPencilHostView = nil
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        false
    }

    // MARK: - Direct Touch Handling (书写 Mode: Finger + Apple Pencil)

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil else { return }
        guard let touch = touches.first(where: { $0.type == .pencil || allowsFingerDrawing }) else { return }
        activeTouch = touch
        beginInput(with: touch, event: event)
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        continueInput(with: touch, event: event)
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        continueInput(with: touch, event: event)
        finishInput()
        activeTouch = nil
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        cancelActiveInput()
        activeTouch = nil
    }

    // MARK: - External Apple Pencil Gesture Forwarding (翻页 Mode: Finger Scrolls + Pencil Draws)

    func handleExternalTouchBegan(_ touch: UITouch, event: UIEvent) {
        activeTouch = touch
        beginInput(with: touch, event: event)
    }

    func handleExternalTouchMoved(_ touch: UITouch, event: UIEvent) {
        continueInput(with: touch, event: event)
    }

    func handleExternalTouchEnded(_ touch: UITouch, event: UIEvent) {
        continueInput(with: touch, event: event)
        finishInput()
        activeTouch = nil
    }

    func handleExternalTouchCancelled() {
        cancelActiveInput()
        activeTouch = nil
    }

    // MARK: - Unified 120Hz Stroke Pipeline

    private func beginInput(with touch: UITouch, event: UIEvent?) {
        let loc = touch.location(in: self)
        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY

        activeStrokeTool = activeTool
        activeStrokeColor = activeColor
        activeStrokeCustomHex = activeColor == .custom ? activeCustomHex : nil
        activeStrokeWidth = activeTool.defaultWidth

        if activeStrokeTool == .eraser {
            doodleStore.beginEraseGesture()
            eraserReticlePoint = loc
            let dx = loc.x - centerX
            let contentY = loc.y + scrollY
            if doodleStore.eraseStrokes(nearDx: dx, contentY: contentY, radius: activeStrokeWidth * 0.85) {
                StudioHaptics.tap()
            }
            setNeedsDisplay()
            return
        }

        let pressure = normalizedPressure(for: touch)
        activePoints.removeAll(keepingCapacity: true)
        activePoints.append(ReaderInkPoint(dxFromCenter: loc.x - centerX, contentY: loc.y + scrollY, pressure: pressure))
        lastViewportPoint = loc
        setNeedsDisplay()
    }

    private func continueInput(with touch: UITouch, event: UIEvent?) {
        let samples = event?.coalescedTouches(for: touch) ?? [touch]
        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY

        if activeStrokeTool == .eraser {
            var didErase = false
            for sample in samples {
                let loc = sample.location(in: self)
                eraserReticlePoint = loc
                if doodleStore.eraseStrokes(
                    nearDx: loc.x - centerX,
                    contentY: loc.y + scrollY,
                    radius: activeStrokeWidth * 0.85
                ) {
                    didErase = true
                }
            }
            if didErase {
                StudioHaptics.tap()
            }
            setNeedsDisplay()
            return
        }

        var appended = false
        for sample in samples {
            let loc = sample.location(in: self)
            if let prev = lastViewportPoint {
                let dx = loc.x - prev.x
                let dy = loc.y - prev.y
                if (dx * dx + dy * dy) < 4.0 {
                    continue
                }
            }
            let pressure = normalizedPressure(for: sample)
            activePoints.append(ReaderInkPoint(dxFromCenter: loc.x - centerX, contentY: loc.y + scrollY, pressure: pressure))
            lastViewportPoint = loc
            appended = true
        }

        if appended {
            setNeedsDisplay()
        }
    }

    private func finishInput() {
        if activeStrokeTool == .eraser {
            doodleStore.endEraseGesture()
            eraserReticlePoint = nil
            setNeedsDisplay()
            return
        }

        if !activePoints.isEmpty {
            let committed = ReaderInkStroke(
                tool: activeStrokeTool,
                colorId: activeStrokeColor,
                customHex: activeStrokeCustomHex,
                baseWidth: activeStrokeWidth,
                points: activePoints
            )
            activePoints.removeAll(keepingCapacity: true)
            lastViewportPoint = nil
            setNeedsDisplay()
            doodleStore.appendStroke(committed)
        } else {
            lastViewportPoint = nil
        }
    }

    private func cancelActiveInput() {
        if activeStrokeTool == .eraser {
            doodleStore.endEraseGesture()
        }
        activePoints.removeAll(keepingCapacity: true)
        lastViewportPoint = nil
        eraserReticlePoint = nil
        setNeedsDisplay()
    }

    private func normalizedPressure(for touch: UITouch) -> CGFloat {
        if touch.type == .pencil && touch.maximumPossibleForce > 0 {
            let normalized = touch.force / touch.maximumPossibleForce
            return min(max(normalized, 0.25), 1.0)
        }
        return 0.62
    }

    // MARK: - Zero-Latency CoreGraphics Live Stroke Draw

    public override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        if let reticle = eraserReticlePoint {
            let r: CGFloat = activeStrokeWidth * 0.72
            let circleRect = CGRect(x: reticle.x - r, y: reticle.y - r, width: r * 2, height: r * 2)
            ctx.saveGState()
            let isDark = effectiveIsDark
            let strokeUIColor = isDark
                ? UIColor.white.withAlphaComponent(0.65)
                : UIColor.black.withAlphaComponent(0.45)
            let fillUIColor = isDark
                ? UIColor.white.withAlphaComponent(0.10)
                : UIColor.black.withAlphaComponent(0.06)
            ctx.setFillColor(fillUIColor.cgColor)
            ctx.fillEllipse(in: circleRect)
            ctx.setStrokeColor(strokeUIColor.cgColor)
            ctx.setLineWidth(1.25)
            ctx.strokeEllipse(in: circleRect)
            ctx.restoreGState()
            return
        }

        guard !activePoints.isEmpty else { return }

        let centerX = bounds.width * 0.5
        let scrollY = scrollBridge.contentOffsetY
        let uiColor = activeStrokeColor.strokeUIColor(
            for: activeStrokeTool,
            isDark: effectiveIsDark,
            customHex: activeStrokeCustomHex
        )

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(uiColor.cgColor)
        ctx.setFillColor(uiColor.cgColor)

        if activePoints.count == 1 {
            let p = CGPoint(x: centerX + activePoints[0].dxFromCenter, y: activePoints[0].contentY - scrollY)
            let r = max(1.1, activeStrokeWidth * 0.5)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            ctx.restoreGState()
            return
        }

        ctx.setLineWidth(activeStrokeWidth)
        let first = CGPoint(x: centerX + activePoints[0].dxFromCenter, y: activePoints[0].contentY - scrollY)
        ctx.move(to: first)

        if activePoints.count == 2 {
            let second = CGPoint(x: centerX + activePoints[1].dxFromCenter, y: activePoints[1].contentY - scrollY)
            ctx.addLine(to: second)
            ctx.strokePath()
            ctx.restoreGState()
            return
        }

        let second = CGPoint(x: centerX + activePoints[1].dxFromCenter, y: activePoints[1].contentY - scrollY)
        ctx.addLine(to: CGPoint(x: (first.x + second.x) * 0.5, y: (first.y + second.y) * 0.5))

        for i in 1..<(activePoints.count - 1) {
            let curr = CGPoint(x: centerX + activePoints[i].dxFromCenter, y: activePoints[i].contentY - scrollY)
            let next = CGPoint(x: centerX + activePoints[i + 1].dxFromCenter, y: activePoints[i + 1].contentY - scrollY)
            let mid = CGPoint(x: (curr.x + next.x) * 0.5, y: (curr.y + next.y) * 0.5)
            ctx.addQuadCurve(to: mid, control: curr)
        }

        let last = CGPoint(
            x: centerX + activePoints[activePoints.count - 1].dxFromCenter,
            y: activePoints[activePoints.count - 1].contentY - scrollY
        )
        ctx.addLine(to: last)
        ctx.strokePath()
        ctx.restoreGState()
    }
}

// MARK: - WeChat Read-Style Minimal Floating Doodle Dock

/// Translucent floating capsule dock displayed at the bottom of the Reader while inline doodle mode is active.
/// Replaces `AppleBooksReadingFolioPill` cleanly with `[钢笔 | 荧光笔 | 橡皮] · [黑/红 + 自选色] · [手绘/翻页] · [撤销 | 重做 | 清空] · [完成]`.
public struct ReaderDoodleFloatingDock: View {
    public let doodleStore: ReaderDoodleStore
    public let chapterNumber: String
    public let onDone: () -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showClearConfirmation: Bool = false

    public init(
        doodleStore: ReaderDoodleStore,
        chapterNumber: String,
        onDone: @escaping () -> Void
    ) {
        self.doodleStore = doodleStore
        self.chapterNumber = chapterNumber
        self.onDone = onDone
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [
                    palette.canvas.opacity(0),
                    palette.canvas.opacity(0.92)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            ViewThatFits(in: .horizontal) {
                dockCapsuleSurface(
                    HStack(spacing: 6) {
                        toolPickerGroup
                        dockDivider
                        colorPaletteGroup
                        dockDivider
                        handInputToggleButton
                        dockDivider
                        historyControlsGroup
                        finishButton
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 2)
                )

                dockCompactPanelSurface(
                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            toolPickerGroup
                            dockDivider
                            colorPaletteGroup
                        }
                        HStack(spacing: 6) {
                            handInputToggleButton
                            dockDivider
                            historyControlsGroup
                            finishButton
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                )
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
    }

    // 1. Tools: 钢笔 | 荧光笔 | 橡皮
    private var toolPickerGroup: some View {
        HStack(spacing: 2) {
            ForEach(ReaderDoodleTool.allCases) { tool in
                let isSelected = doodleStore.selectedTool == tool
                Button {
                    StudioHaptics.selection()
                    doodleStore.selectedTool = tool
                } label: {
                    Image(systemName: tool.systemImage)
                        .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(
                            isSelected
                                ? (tool == .eraser ? palette.vermilion : palette.accent)
                                : palette.secondaryInk
                        )
                        .frame(width: 38, height: 34)
                        .background {
                            Capsule()
                                .fill(
                                    isSelected
                                        ? (tool == .eraser ? palette.vermilionTint : palette.accentTint)
                                        : Color.clear
                                )
                        }
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityLabel(tool.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    // 2. 2 Curated Default Swatches (黑色 + 红色) + Native Custom ColorPicker
    private var colorPaletteGroup: some View {
        HStack(spacing: 2) {
            let effectiveTool = doodleStore.selectedTool == .eraser
                ? doodleStore.lastInkingTool
                : doodleStore.selectedTool
            ForEach(ReaderDoodleInkColor.defaultPresets) { color in
                let isSelected = doodleStore.selectedTool != .eraser && doodleStore.selectedColor == color
                let dotColor = color.adaptiveSwatchColor(for: effectiveTool)
                Button {
                    StudioHaptics.selection()
                    doodleStore.selectColor(color)
                } label: {
                    ZStack {
                        if isSelected {
                            Circle()
                                .strokeBorder(palette.ink.opacity(0.72), lineWidth: 1.5)
                                .frame(width: 24, height: 24)
                        }
                        Circle()
                            .fill(dotColor)
                            .frame(width: isSelected ? 16 : 18, height: isSelected ? 16 : 18)
                            .overlay {
                                Circle()
                                    .strokeBorder(palette.hairline, lineWidth: 0.5)
                            }
                    }
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .opacity(doodleStore.selectedTool == .eraser ? 0.45 : 1.0)
                .accessibilityLabel(color.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            customColorSwatch
        }
    }

    // 3. Hand Input Toggle: 手绘 <-> 翻页 (Apple Pencil ALWAYS draws!)
    private var handInputToggleButton: some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                doodleStore.allowsFingerDrawing.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: doodleStore.allowsFingerDrawing ? "hand.draw" : "hand.point.up.left")
                    .font(.system(size: 12.5, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)
                if !isCompactWidth {
                    Text(doodleStore.allowsFingerDrawing ? "书写" : "翻页")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(doodleStore.allowsFingerDrawing ? palette.ink : palette.accent)
            .padding(.horizontal, isCompactWidth ? 10 : 10)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: 34)
            .background {
                Capsule()
                    .fill(doodleStore.allowsFingerDrawing ? palette.linen : palette.accentTint)
            }
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel(doodleStore.allowsFingerDrawing ? "当前手指书写，轻点切换为手指翻页" : "当前手指翻页，Apple Pencil 仍可直接书写")
    }

    // 4. Undo, Redo & Clear
    private var historyControlsGroup: some View {
        HStack(spacing: 0) {
            Button {
                StudioHaptics.tap()
                doodleStore.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(doodleStore.canUndo ? palette.ink : palette.mutedInk.opacity(0.38))
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .disabled(!doodleStore.canUndo)
            .hoverEffect(.highlight)
            .accessibilityLabel("撤销上一笔")

            Button {
                StudioHaptics.tap()
                doodleStore.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(doodleStore.canRedo ? palette.ink : palette.mutedInk.opacity(0.38))
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .disabled(!doodleStore.canRedo)
            .hoverEffect(.highlight)
            .accessibilityLabel("重做上一笔")

            Button {
                StudioHaptics.tap()
                showClearConfirmation = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(doodleStore.hasStrokes ? palette.vermilion : palette.mutedInk.opacity(0.38))
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .disabled(!doodleStore.hasStrokes)
            .hoverEffect(.highlight)
            .accessibilityLabel("清空本章涂鸦")
            .confirmationDialog(
                "清空第 \(chapterNumber) 章全部涂鸦？",
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("清空全部涂鸦", role: .destructive) {
                    StudioHaptics.tap()
                    doodleStore.clearAll()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    // 5. Primary Finish Pill
    private var finishButton: some View {
        Button {
            StudioHaptics.tap()
            doodleStore.flushSaveNow()
            onDone()
        } label: {
            Text("完成")
                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.accentForeground)
                .padding(.horizontal, 14)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: 34)
                .background(palette.accent, in: Capsule())
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .accessibilityLabel("完成")
        .accessibilityHint("保存当前涂鸦并返回正常精读模式")
    }

    @ViewBuilder
    private func dockCapsuleSurface<Content: View>(_ content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .background(
                    Color(uiColor: UIColor { traits in
                        let isDark = traits.userInterfaceStyle == .dark
                        return EditorialRasterColors
                            .resolve(isDark: isDark, isHighContrast: false)
                            .elevatedSurface
                            .withAlphaComponent(isDark ? 0.62 : 0.76)
                    }),
                    in: Capsule()
                )
                .glassEffect(.regular.interactive(), in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                }
        } else {
            // Sculpted 100% opaque surface on iPadOS 17–25: zero CABackdropLayer blur & zero alpha-blending over scrolling prose
            content
                .background {
                    Capsule()
                        .fill(palette.elevatedSurface)
                }
                .overlay {
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                }
                .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
        }
    }

    @ViewBuilder
    private func dockCompactPanelSurface<Content: View>(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: StudioRadius.lg)
        if #available(iOS 26.0, *) {
            content
                .background(
                    Color(uiColor: UIColor { traits in
                        let isDark = traits.userInterfaceStyle == .dark
                        return EditorialRasterColors
                            .resolve(isDark: isDark, isHighContrast: false)
                            .elevatedSurface
                            .withAlphaComponent(isDark ? 0.62 : 0.76)
                    }),
                    in: shape
                )
                .glassEffect(.regular.interactive(), in: shape)
                .overlay {
                    shape
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                }
        } else {
            content
                .background {
                    shape
                        .fill(palette.elevatedSurface)
                }
                .overlay {
                    shape
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                }
                .studioTopHighlight(cornerRadius: StudioRadius.lg, palette: palette)
        }
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { doodleStore.customColor },
            set: { newColor in
                doodleStore.selectCustomColor(newColor)
            }
        )
    }

    private var customColorSwatch: some View {
        let isCustomSelected = doodleStore.selectedTool != .eraser && doodleStore.selectedColor == .custom
        return ZStack {
            if isCustomSelected {
                Circle()
                    .strokeBorder(palette.ink.opacity(0.72), lineWidth: 1.5)
                    .frame(width: 28, height: 28)
                    .allowsHitTesting(false)
            }

            ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                .labelsHidden()
                .scaleEffect(0.90)
                .accessibilityLabel("自选颜色")
                .accessibilityValue(isCustomSelected ? "已选中" : "未选中")
                .accessibilityHint("打开系统取色器自定义涂鸦颜色")
                .accessibilityAddTraits(isCustomSelected ? .isSelected : [])
        }
        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
        .contentShape(Rectangle())
        .opacity(doodleStore.selectedTool == .eraser ? 0.45 : 1.0)
    }

    private var dockDivider: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(width: 0.5, height: 18)
            .accessibilityHidden(true)
    }
}

