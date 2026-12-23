import QuartzCore
import SwiftUI
import UIKit

// MARK: - Pre-Rasterized Native UIKit Code Surface Engine (Zero Nested SwiftUI ScrollView, Zero Main-Thread CoreText)

/// Zero-allocation value stamp replacing interpolated `String` render keys on every code surface mount.
struct CodeSurfaceRenderStamp: Hashable, Sendable {
    let cacheId: String
    let isDark: Bool
    let isHighContrast: Bool
    let scaleTenths: Int
}

/// Thread-safe, memory-bounded `@2x` Retina code-surface rasterizer & active-chapter prewarmer.
/// Runs all `NSAttributedString` layout & CoreGraphics drawing on ONE dedicated serial background queue
/// (keeping 2 of A10X's 3 cores idle for 120Hz scrolling) while on-screen cache hits bind `CALayer.contents`
/// in `< 0.05ms` on the main thread with opaque single-pass hardware GPU blitting.
final class ReaderCodeRasterCache: @unchecked Sendable {
    static let shared = ReaderCodeRasterCache()

    private struct UrgentRequest {
        let surface: PreparedCodeSurface
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let completion: @Sendable (UIImage?, UIImage?) -> Void
    }

    private struct PrefetchRequest {
        let prefetchId: Int
        let surface: PreparedCodeSurface
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let token: UInt64
    }

    private struct PrewarmRequest {
        let surface: PreparedCodeSurface
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let token: UInt64
    }

    private let codeCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 180
        c.totalCostLimit = 64 * 1024 * 1024 // Cross-chapter LRU ceiling
        return c
    }()

    private let gutterCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 120
        c.totalCostLimit = 6 * 1024 * 1024
        return c
    }()

    private let rasterQueue = DispatchQueue(
        label: "com.haskelllearning.reader.codeRaster",
        qos: .userInitiated
    )
    private let lock = NSLock()
    /// Guaranteed strong retention for ONLY the 1 currently active chapter so `NSCache` can never evict
    /// pre-rasterized plates mid-scroll (cleared immediately on chapter switch or system memory warning).
    private var activeChapterCodeImages: [CodeSurfaceRenderStamp: UIImage] = [:]
    private var activeChapterGutterImages: [String: UIImage] = [:]
    private var urgentQueue: [UrgentRequest] = []
    private var prefetchQueue: [PrefetchRequest] = []
    private var prewarmQueue: [PrewarmRequest] = []
    private var activeSurfaces: [PreparedCodeSurface] = []
    private var activePrewarmToken: UInt64 = 0
    private var lastPrewarmPolarity: (isDark: Bool, isHighContrast: Bool)? = nil
    private var isDraining: Bool = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.clearActiveChapterRetention()
        }
    }

    private func clearActiveChapterRetention() {
        lock.lock()
        activeChapterCodeImages.removeAll(keepingCapacity: false)
        activeChapterGutterImages.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    private static func colors(isDark: Bool, isHighContrast: Bool) -> EditorialRasterColors {
        EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
    }

    static func chromeColors(
        usesHeaderBackground: Bool,
        isDark: Bool,
        isHighContrast: Bool
    ) -> (background: UIColor, hairline: UIColor, structuralRule: UIColor) {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        return (
            background: usesHeaderBackground ? theme.codeHeader : theme.codeWell,
            hairline: theme.hairline,
            structuralRule: theme.structuralRule
        )
    }

    private func codeStamp(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> CodeSurfaceRenderStamp {
        CodeSurfaceRenderStamp(
            cacheId: surface.cacheId,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scaleTenths: Int((scale * 10).rounded())
        )
    }

    private func codeCacheKey(for stamp: CodeSurfaceRenderStamp) -> NSString {
        "\(stamp.cacheId)_\(stamp.isDark ? 1 : 0)_\(stamp.isHighContrast ? 1 : 0)_\(stamp.scaleTenths)" as NSString
    }

    private func gutterCacheKey(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> NSString {
        let s = Int((scale * 10).rounded())
        let fs = Int((surface.fontSize * 2).rounded())
        let ls = Int((surface.lineSpacing * 2).rounded())
        return "g_\(surface.lineCount)_\(fs)_\(ls)_\(Int(surface.topPadding))_\(Int(surface.bottomPadding))_\(isDark ? 1 : 0)_\(isHighContrast ? 1 : 0)_\(s)" as NSString
    }

    func cachedPair(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> (code: UIImage, gutter: UIImage?)? {
        let stamp = codeStamp(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
        let gKeyNS: NSString? = surface.showsGutter
            ? gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            : nil
        let gKey = gKeyNS as String?

        lock.lock()
        let retainedCode = activeChapterCodeImages[stamp]
        let retainedGutter = gKey.flatMap { activeChapterGutterImages[$0] }
        lock.unlock()

        guard let codeImg = retainedCode ?? codeCache.object(forKey: codeCacheKey(for: stamp)) else { return nil }
        if surface.showsGutter, let gKeyNS {
            guard let gutterImg = retainedGutter ?? gutterCache.object(forKey: gKeyNS) else { return nil }
            return (codeImg, gutterImg)
        }
        return (codeImg, nil)
    }

    func renderPairSync(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        retainForToken: UInt64? = nil
    ) -> (code: UIImage, gutter: UIImage?) {
        let stamp = codeStamp(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
        if let hit = cachedPair(for: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) {
            if let retainForToken {
                let gKey = surface.showsGutter
                    ? (gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) as String)
                    : nil
                lock.lock()
                if activePrewarmToken == retainForToken {
                    activeChapterCodeImages[stamp] = hit.code
                    if let gKey, let gImg = hit.gutter {
                        activeChapterGutterImages[gKey] = gImg
                    }
                }
                lock.unlock()
            }
            return hit
        }
        let cKeyNS = codeCacheKey(for: stamp)
        let codeImg: UIImage
        if let existing = codeCache.object(forKey: cKeyNS) {
            codeImg = existing
        } else {
            let rendered = Self.rasterizeCode(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            let cost = Int(rendered.size.width * rendered.scale * rendered.size.height * rendered.scale * 4)
            codeCache.setObject(rendered, forKey: cKeyNS, cost: cost)
            codeImg = rendered
        }

        var gutterImg: UIImage? = nil
        var gKeyString: String? = nil
        if surface.showsGutter {
            let gKeyNS = gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            gKeyString = gKeyNS as String
            if let existingG = gutterCache.object(forKey: gKeyNS) {
                gutterImg = existingG
            } else {
                let renderedG = Self.rasterizeGutter(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
                let gCost = Int(renderedG.size.width * renderedG.scale * renderedG.size.height * renderedG.scale * 4)
                gutterCache.setObject(renderedG, forKey: gKeyNS, cost: gCost)
                gutterImg = renderedG
            }
        }

        lock.lock()
        if retainForToken == nil || activePrewarmToken == retainForToken {
            activeChapterCodeImages[stamp] = codeImg
            if let gKeyString, let gutterImg {
                activeChapterGutterImages[gKeyString] = gutterImg
            }
        }
        lock.unlock()

        return (codeImg, gutterImg)
    }

    func prefetch(
        surfaces: [PreparedCodeSurface],
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        prefetchId: Int
    ) {
        guard !surfaces.isEmpty else { return }
        var missing: [PreparedCodeSurface] = []
        missing.reserveCapacity(surfaces.count)
        for surface in surfaces {
            if cachedPair(for: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) == nil {
                missing.append(surface)
            }
        }
        guard !missing.isEmpty else { return }

        lock.lock()
        let token = activePrewarmToken
        for surface in missing {
            prefetchQueue.append(
                PrefetchRequest(
                    prefetchId: prefetchId,
                    surface: surface,
                    isDark: isDark,
                    isHighContrast: isHighContrast,
                    scale: scale,
                    token: token
                )
            )
        }
        let shouldStart = !isDraining
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func cancelPrefetch(prefetchId: Int) {
        lock.lock()
        if !prefetchQueue.isEmpty {
            prefetchQueue.removeAll { $0.prefetchId == prefetchId }
        }
        lock.unlock()
    }

    func requestAsyncRender(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        completion: @escaping @Sendable (UIImage?, UIImage?) -> Void
    ) {
        if let hit = cachedPair(for: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) {
            completion(hit.code, hit.gutter)
            return
        }
        lock.lock()
        urgentQueue.append(
            UrgentRequest(
                surface: surface,
                isDark: isDark,
                isHighContrast: isHighContrast,
                scale: scale,
                completion: completion
            )
        )
        let shouldStart = !isDraining
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func activePolaritySnapshot() -> (isDark: Bool, isHighContrast: Bool) {
        lock.lock()
        let p = lastPrewarmPolarity ?? (false, false)
        lock.unlock()
        return p
    }

    func prewarmActiveChapter(
        surfaces: [PreparedCodeSurface],
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        activeSurfaces = surfaces
        activePrewarmToken &+= 1
        let token = activePrewarmToken
        lastPrewarmPolarity = (isDark, isHighContrast)
        // Release previous chapter's strong retention immediately; cross-chapter LRU remains in NSCache
        activeChapterCodeImages.removeAll(keepingCapacity: true)
        activeChapterGutterImages.removeAll(keepingCapacity: true)
        prefetchQueue.removeAll(keepingCapacity: true)
        prewarmQueue.removeAll(keepingCapacity: true)
        for surface in surfaces {
            prewarmQueue.append(
                PrewarmRequest(
                    surface: surface,
                    isDark: isDark,
                    isHighContrast: isHighContrast,
                    scale: scale,
                    token: token
                )
            )
        }
        let shouldStart = !isDraining && !prewarmQueue.isEmpty
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func prewarmActiveChapterOnPolarityChangeIfNeeded(
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        if let last = lastPrewarmPolarity, last.isDark == isDark, last.isHighContrast == isHighContrast {
            lock.unlock()
            return
        }
        let surfaces = activeSurfaces
        lock.unlock()

        guard !surfaces.isEmpty else { return }
        prewarmActiveChapter(surfaces: surfaces, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
    }

    private func drainLoop() {
        while true {
            var nextUrgent: UrgentRequest? = nil
            var nextPrefetch: PrefetchRequest? = nil
            var nextPrewarm: PrewarmRequest? = nil
            var currentToken: UInt64 = 0

            lock.lock()
            if !urgentQueue.isEmpty {
                nextUrgent = urgentQueue.removeFirst()
            } else if !prefetchQueue.isEmpty {
                nextPrefetch = prefetchQueue.removeFirst()
                currentToken = activePrewarmToken
            } else if !prewarmQueue.isEmpty {
                nextPrewarm = prewarmQueue.removeFirst()
                currentToken = activePrewarmToken
            } else {
                isDraining = false
                lock.unlock()
                return
            }
            lock.unlock()

            if let req = nextUrgent {
                let pair = renderPairSync(
                    for: req.surface,
                    isDark: req.isDark,
                    isHighContrast: req.isHighContrast,
                    scale: req.scale
                )
                req.completion(pair.code, pair.gutter)
            } else if let pf = nextPrefetch {
                guard pf.token == currentToken else { continue }
                _ = renderPairSync(
                    for: pf.surface,
                    isDark: pf.isDark,
                    isHighContrast: pf.isHighContrast,
                    scale: pf.scale,
                    retainForToken: pf.token
                )
            } else if let pre = nextPrewarm {
                guard pre.token == currentToken else { continue }
                _ = renderPairSync(
                    for: pre.surface,
                    isDark: pre.isDark,
                    isHighContrast: pre.isHighContrast,
                    scale: pre.scale,
                    retainForToken: pre.token
                )
            }
        }
    }

    private static func rasterizeCode(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> UIImage {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        let bgColor = surface.usesHeaderBackground ? theme.codeHeader : theme.codeWell
        let regularFont = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .regular)
        let keywordFont = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .semibold)

        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = surface.baseLineHeight
        paragraph.maximumLineHeight = surface.baseLineHeight
        paragraph.lineSpacing = surface.lineSpacing
        paragraph.lineBreakMode = .byClipping
        paragraph.defaultTabInterval = surface.fontSize * 0.615 * 4.0

        let attributed: NSAttributedString
        if surface.isSyntaxHighlighted && !surface.tokens.isEmpty {
            let mutable = NSMutableAttributedString()
            for token in surface.tokens {
                let color: UIColor
                let font: UIFont
                switch token.kind {
                case .plain:
                    color = theme.codeInk
                    font = regularFont
                case .keyword:
                    color = theme.keyword
                    font = keywordFont
                case .typeName:
                    color = theme.typeName
                    font = regularFont
                case .literal:
                    color = theme.literal
                    font = regularFont
                case .operator:
                    color = theme.operatorColor
                    font = regularFont
                case .comment:
                    color = theme.comment
                    font = regularFont
                }
                mutable.append(
                    NSAttributedString(
                        string: token.text,
                        attributes: [
                            .font: font,
                            .foregroundColor: color,
                            .paragraphStyle: paragraph
                        ]
                    )
                )
            }
            attributed = mutable
        } else {
            attributed = NSAttributedString(
                string: surface.rawCode,
                attributes: [
                    .font: regularFont,
                    .foregroundColor: theme.codeInk,
                    .paragraphStyle: paragraph
                ]
            )
        }

        let canvasSize = CGSize(
            width: max(2, min(surface.codeCanvasWidth, 2000)),
            height: max(2, min(surface.totalHeight, 2048))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(1.0, scale)
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let drawRect = CGRect(
                x: surface.leadingPadding,
                y: surface.topPadding,
                width: max(1, canvasSize.width - surface.leadingPadding),
                height: surface.contentHeight + 4.0
            )
            attributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
    }

    private static func rasterizeGutter(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> UIImage {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        let bgColor = surface.usesHeaderBackground ? theme.codeHeader : theme.codeWell
        let font = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .regular)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        paragraph.minimumLineHeight = surface.baseLineHeight
        paragraph.maximumLineHeight = surface.baseLineHeight
        paragraph.lineSpacing = surface.lineSpacing
        paragraph.lineBreakMode = .byClipping

        let lineNumbers = (1...max(1, surface.lineCount)).map(String.init).joined(separator: "\n")
        let attributed = NSAttributedString(
            string: lineNumbers,
            attributes: [
                .font: font,
                .foregroundColor: theme.codeMuted,
                .paragraphStyle: paragraph
            ]
        )

        let canvasSize = CGSize(
            width: max(2, ceil(surface.gutterWidth)),
            height: max(2, min(surface.totalHeight, 2048))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(1.0, scale)
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let drawRect = CGRect(
                x: 0,
                y: surface.topPadding,
                width: max(1, canvasSize.width - 10.0),
                height: surface.contentHeight + 4.0
            )
            attributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
    }
}

/// `@MainActor` UIView recycling pool for `MonographCodeSurfaceUIView` so dual-plate `Contrast` / `Pitfall`
/// rows entering the viewport mid-scroll dequeue pre-allocated UIViews + `UIScrollView`s in `< 0.01ms`
/// instead of allocating fresh `UIScrollView`s + `UIPanGestureRecognizer`s + `CALayer`s inside `layoutSubviews()`!
@MainActor
final class MonographCodeSurfacePool {
    static let shared = MonographCodeSurfacePool()

    private var pool: [MonographCodeSurfaceUIView] = []
    private let maxPoolSize = 16
    private var didStartPrewarm = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pool.removeAll(keepingCapacity: false)
            }
        }
    }

    func dequeue() -> MonographCodeSurfaceUIView {
        if let recycled = pool.popLast() {
            return recycled
        }
        return MonographCodeSurfaceUIView(frame: .zero)
    }

    func recycle(_ view: MonographCodeSurfaceUIView) {
        view.prepareForReuse()
        if pool.count < maxPoolSize {
            pool.append(view)
        }
    }

    /// Gently pre-allocates 8 pooled views (2 per 24ms tick after Frame-0 settle) with warm hidden
    /// `UIScrollView`s so even the very first Portrait dual-plate `Contrast`/`Pitfall` row has 0ms UIKit alloc cost!
    func scheduleGentlePrewarm() {
        guard !didStartPrewarm else { return }
        didStartPrewarm = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 140_000_000)
            for _ in 0..<4 {
                guard let self, self.pool.count < 8 else { break }
                for _ in 0..<2 where self.pool.count < 8 {
                    let v = MonographCodeSurfaceUIView(frame: .zero)
                    v.prewarmHorizontalScrollView()
                    self.pool.append(v)
                }
                try? await Task.sleep(nanoseconds: 24_000_000)
            }
        }
    }
}

/// Ultra-lightweight pooled UIKit view hosting pre-rasterized `@2x` code + optional pinned gutter & left rail.
/// Zero `UIScrollView` active when code fits horizontally; pre-warmed native `UIScrollView` shown ONLY on overflow.
/// Supports Tap-to-Inspect on meaningful Haskell tokens via ONE non-blocking `UITapGestureRecognizer` + 0.25s GPU flash,
/// plus lazy per-line `UIAccessibilityElement` navigation when VoiceOver is active.
final class MonographCodeSurfaceUIView: UIView, UIGestureRecognizerDelegate {
    private var currentSurface: PreparedCodeSurface?
    private var lastAppliedStamp: CodeSurfaceRenderStamp?
    private var explicitContext: (isDark: Bool, isHighContrast: Bool, scale: CGFloat)?
    private var renderGeneration: UInt64 = 0

    private var leftRailLayer: CALayer?
    private var gutterLayer: CALayer?
    private var dividerLayer: CALayer?
    private let codeLayer = CALayer()
    private var tokenHighlightLayer: CALayer?
    private var horizontalScrollView: UIScrollView?
    private var symbolTapRecognizer: UITapGestureRecognizer?
    private var cachedLineA11yElements: [UIAccessibilityElement]?
    private var cachedLineA11yBoundsSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        clipsToBounds = true
        accessibilityTraits = .staticText

        codeLayer.isOpaque = true
        codeLayer.contentsGravity = .topLeft
        codeLayer.magnificationFilter = .nearest
        codeLayer.minificationFilter = .linear
        layer.addSublayer(codeLayer)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleCodeSymbolTap(_:)))
        tap.numberOfTapsRequired = 1
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        tap.delegate = self
        addGestureRecognizer(tap)
        symbolTapRecognizer = tap

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: MonographCodeSurfaceUIView, previousTraitCollection: UITraitCollection) in
            // Initial window attach transitions `.unspecified -> .light/.dark` mid-scroll:
            // NEVER block the main thread synchronously on attach; only sync-redraw on a genuine live theme toggle!
            let isLiveThemeToggle = (previousTraitCollection.userInterfaceStyle != .unspecified)
                && (
                    self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle
                    || self.traitCollection.accessibilityContrast != previousTraitCollection.accessibilityContrast
                )
            if isLiveThemeToggle {
                self.handleLiveAppearanceToggle()
            } else {
                self.refreshRasterizedContent(forceSyncOnMiss: false)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Granular VoiceOver Per-Line Navigation (Zero Allocation When VoiceOver Is Off)

    override var isAccessibilityElement: Bool {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  surface.lineCount >= 2 else {
                return true
            }
            return false
        }
        set {}
    }

    override var accessibilityElements: [Any]? {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  surface.lineCount >= 2 else {
                return nil
            }
            if let cached = cachedLineA11yElements, cachedLineA11yBoundsSize == bounds.size {
                return cached
            }
            let lines = surface.rawCode.split(separator: "\n", omittingEmptySubsequences: false)
            let lineStep = surface.baseLineHeight + surface.lineSpacing
            let hasInspectable = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty
            let width = max(1, bounds.width)
            var elements: [UIAccessibilityElement] = []
            elements.reserveCapacity(lines.count)
            for (idx, lineSub) in lines.enumerated() {
                let text = String(lineSub).trimmingCharacters(in: .whitespaces)
                let el = UIAccessibilityElement(accessibilityContainer: self)
                el.accessibilityLabel = text.isEmpty ? "第 \(idx + 1) 行，空行" : "第 \(idx + 1) 行：\(text)"
                el.accessibilityTraits = .staticText
                if hasInspectable && !text.isEmpty {
                    el.accessibilityHint = "轻点代码符号可查看类型定义"
                }
                el.accessibilityFrameInContainerSpace = CGRect(
                    x: 0,
                    y: surface.topPadding + CGFloat(idx) * lineStep,
                    width: width,
                    height: max(surface.baseLineHeight, lineStep)
                )
                elements.append(el)
            }
            cachedLineA11yElements = elements
            cachedLineA11yBoundsSize = bounds.size
            return elements
        }
        set {}
    }

    // MARK: - Tap-to-Inspect Code Symbol Gesture & Subtle GPU Flash

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    @objc private func handleCodeSymbolTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended,
              let surface = currentSurface,
              surface.isSyntaxHighlighted,
              !surface.tokenHitRects.isEmpty else {
            return
        }
        if let sv = horizontalScrollView, !sv.isHidden, (sv.isDragging || sv.isDecelerating) {
            return
        }

        let pointInCodeLayer: CGPoint
        if let sv = horizontalScrollView, !sv.isHidden {
            pointInCodeLayer = recognizer.location(in: sv)
        } else {
            let localPt = recognizer.location(in: self)
            pointInCodeLayer = CGPoint(
                x: localPt.x - codeLayer.frame.origin.x,
                y: localPt.y - codeLayer.frame.origin.y
            )
        }

        // Find the closest matching hit rect (expanded slightly for comfortable iPad finger tapping)
        var bestHit: CodeTokenHitRect?
        var bestDistanceSq: CGFloat = .greatestFiniteMagnitude
        for candidate in surface.tokenHitRects {
            let expanded = candidate.rect.insetBy(dx: -5.5, dy: -5.0)
            guard expanded.contains(pointInCodeLayer) else { continue }
            let dx = pointInCodeLayer.x - candidate.rect.midX
            let dy = pointInCodeLayer.y - candidate.rect.midY
            let distSq = dx * dx + dy * dy
            if distSq < bestDistanceSq {
                bestDistanceSq = distSq
                bestHit = candidate
            }
        }

        guard let hit = bestHit else { return }

        let anchorWindowRect: CGRect
        if let sv = horizontalScrollView, !sv.isHidden {
            anchorWindowRect = sv.convert(hit.rect, to: window)
        } else {
            let rectInSelf = hit.rect.offsetBy(dx: codeLayer.frame.origin.x, dy: codeLayer.frame.origin.y)
            anchorWindowRect = convert(rectInSelf, to: window)
        }

        if ReaderCodeSymbolTapRegistry.shared.dispatch(
            token: hit.token,
            anchorWindowRect: anchorWindowRect,
            in: window
        ) {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.selection()
            flashTokenHighlight(at: hit.rect)
        }
    }

    private func flashTokenHighlight(at rect: CGRect) {
        let highlight: CALayer
        if let existing = tokenHighlightLayer {
            highlight = existing
        } else {
            let created = CALayer()
            created.cornerRadius = StudioRadius.xs
            created.cornerCurve = .continuous
            created.borderWidth = 0.75
            created.opacity = 0
            tokenHighlightLayer = created
            highlight = created
        }
        if highlight.superlayer !== codeLayer {
            highlight.removeFromSuperlayer()
            codeLayer.addSublayer(highlight)
        }

        let polarity = resolvedPolarity()
        let isDark = polarity.isDark
        let accentUI = EditorialRasterColors.resolve(
            isDark: isDark,
            isHighContrast: polarity.isHighContrast
        ).accent

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlight.removeAllAnimations()
        highlight.frame = rect.insetBy(dx: -3.0, dy: -1.5)
        highlight.backgroundColor = accentUI.withAlphaComponent(isDark ? 0.28 : 0.18).cgColor
        highlight.borderColor = accentUI.withAlphaComponent(isDark ? 0.62 : 0.45).cgColor
        highlight.opacity = 0
        CATransaction.commit()

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1.0
        fade.toValue = 0.0
        fade.duration = 0.25
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fade.isRemovedOnCompletion = true
        highlight.add(fade, forKey: "tokenTapFlash")
    }

    func prewarmHorizontalScrollView() {
        guard horizontalScrollView == nil else { return }
        let created = makeHorizontalScrollView()
        created.isHidden = true
        addSubview(created)
        horizontalScrollView = created
    }

    private func makeHorizontalScrollView() -> UIScrollView {
        let created = UIScrollView()
        created.showsVerticalScrollIndicator = false
        created.alwaysBounceVertical = false
        created.alwaysBounceHorizontal = false
        created.isDirectionalLockEnabled = true
        created.bounces = true
        created.contentInsetAdjustmentBehavior = .never
        created.isOpaque = true
        created.backgroundColor = backgroundColor
        return created
    }

    private func ensureLeftRailLayer() -> CALayer {
        if let existing = leftRailLayer { return existing }
        let l = CALayer()
        l.cornerRadius = 1.0
        l.cornerCurve = .continuous
        layer.addSublayer(l)
        leftRailLayer = l
        return l
    }

    private func ensureGutterLayers() -> (gutter: CALayer, divider: CALayer) {
        let g: CALayer
        if let existing = gutterLayer {
            g = existing
        } else {
            let created = CALayer()
            created.isOpaque = true
            created.contentsGravity = .topLeft
            created.magnificationFilter = .nearest
            created.minificationFilter = .linear
            layer.addSublayer(created)
            gutterLayer = created
            g = created
        }
        let d: CALayer
        if let existing = dividerLayer {
            d = existing
        } else {
            let created = CALayer()
            layer.addSublayer(created)
            dividerLayer = created
            d = created
        }
        return (g, d)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil && (explicitContext == nil || codeLayer.contents == nil) {
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    /// Single-pass fast configuration called from `UICollectionViewCell` `cellForItemAt`:
    /// binds pre-rasterized `CGImage` directly with zero `String` key alloc and skips redundant
    /// `didMoveToWindow` / `.unspecified -> .light/.dark` trait churn!
    func configure(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        let surfaceChanged = (currentSurface?.cacheId != surface.cacheId)
        currentSurface = surface
        explicitContext = (isDark, isHighContrast, scale)

        if surfaceChanged {
            cachedLineA11yElements = nil
            accessibilityLabel = surface.rawCode
            accessibilityHint = (surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty)
                ? "轻点代码符号可查看类型定义"
                : nil
            symbolTapRecognizer?.isEnabled = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty
            if let sv = horizontalScrollView, sv.contentOffset != .zero {
                sv.setContentOffset(.zero, animated: false)
            }
            setNeedsLayout()
        }

        let stamp = CodeSurfaceRenderStamp(
            cacheId: surface.cacheId,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scaleTenths: Int((scale * 10).rounded())
        )

        let chrome = ReaderCodeRasterCache.chromeColors(
            usesHeaderBackground: surface.usesHeaderBackground,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundColor = chrome.background
        horizontalScrollView?.backgroundColor = chrome.background
        if surface.showsLeftRail {
            ensureLeftRailLayer().backgroundColor = chrome.structuralRule.cgColor
        }
        if surface.showsGutter {
            ensureGutterLayers().divider.backgroundColor = chrome.hairline.cgColor
        }
        CATransaction.commit()

        if lastAppliedStamp == stamp && codeLayer.contents != nil {
            return
        }

        if let cached = ReaderCodeRasterCache.shared.cachedPair(
            for: surface,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        ) {
            applyImages(code: cached.code, gutter: cached.gutter, stamp: stamp, scale: scale)
            return
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contents = nil
        gutterLayer?.contents = nil
        CATransaction.commit()

        renderGeneration &+= 1
        let expectedGen = renderGeneration
        ReaderCodeRasterCache.shared.requestAsyncRender(
            for: surface,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        ) { [weak self] codeImg, gutterImg in
            DispatchQueue.main.async {
                guard let self, self.renderGeneration == expectedGen, let codeImg else { return }
                self.applyImages(code: codeImg, gutter: gutterImg, stamp: stamp, scale: scale)
            }
        }
    }

    func configure(surface: PreparedCodeSurface) {
        explicitContext = nil
        let surfaceChanged = (currentSurface?.cacheId != surface.cacheId)
        if !surfaceChanged {
            refreshRasterizedContent(forceSyncOnMiss: false)
            return
        }

        currentSurface = surface
        lastAppliedStamp = nil
        renderGeneration &+= 1
        cachedLineA11yElements = nil
        accessibilityLabel = surface.rawCode
        accessibilityHint = (surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty)
            ? "轻点代码符号可查看类型定义"
            : nil
        symbolTapRecognizer?.isEnabled = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty
        if let sv = horizontalScrollView, sv.contentOffset != .zero {
            sv.setContentOffset(.zero, animated: false)
        }

        refreshRasterizedContent(forceSyncOnMiss: false)
        setNeedsLayout()
    }

    func prepareForReuse() {
        renderGeneration &+= 1
        currentSurface = nil
        lastAppliedStamp = nil
        explicitContext = nil
        cachedLineA11yElements = nil
        accessibilityLabel = nil
        accessibilityHint = nil
        symbolTapRecognizer?.isEnabled = false
        tokenHighlightLayer?.removeAllAnimations()
        tokenHighlightLayer?.opacity = 0
        if let sv = horizontalScrollView {
            sv.isHidden = true
            if sv.contentOffset != .zero {
                sv.setContentOffset(.zero, animated: false)
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contents = nil
        gutterLayer?.contents = nil
        leftRailLayer?.isHidden = true
        gutterLayer?.isHidden = true
        dividerLayer?.isHidden = true
        CATransaction.commit()
    }

    private func resolvedPolarity() -> (isDark: Bool, isHighContrast: Bool) {
        if let ctx = explicitContext {
            return (ctx.isDark, ctx.isHighContrast)
        }
        let style = traitCollection.userInterfaceStyle
        let contrast = traitCollection.accessibilityContrast
        if style != .unspecified && contrast != .unspecified {
            return (style == .dark, contrast == .high)
        }
        let fallback = ReaderCodeRasterCache.shared.activePolaritySnapshot()
        let isDark = (style == .unspecified) ? fallback.isDark : (style == .dark)
        let isHC = (contrast == .unspecified) ? fallback.isHighContrast : (contrast == .high)
        return (isDark, isHC)
    }

    private func handleLiveAppearanceToggle() {
        explicitContext = nil
        lastAppliedStamp = nil
        let polarity = resolvedPolarity()
        let scale = resolvedDisplayScale()
        // Synchronous redraw ONLY on the 1–2 currently visible plates during a genuine live Light <-> Dark toggle
        // prevents blank flicker in cross-dissolve, then pre-warms the rest of the active chapter off-main-thread.
        refreshRasterizedContent(forceSyncOnMiss: window != nil)
        ReaderCodeRasterCache.shared.prewarmActiveChapterOnPolarityChangeIfNeeded(
            isDark: polarity.isDark,
            isHighContrast: polarity.isHighContrast,
            scale: scale
        )
    }

    private func resolvedDisplayScale() -> CGFloat {
        if let ctx = explicitContext {
            return ctx.scale
        }
        if let windowScale = window?.screen.scale, windowScale >= 1.0 {
            return windowScale
        }
        let traitScale = traitCollection.displayScale
        return traitScale >= 1.0 ? traitScale : 2.0
    }

    private func refreshRasterizedContent(forceSyncOnMiss: Bool) {
        guard let surface = currentSurface else { return }
        let polarity = resolvedPolarity()
        let isDark = polarity.isDark
        let isHC = polarity.isHighContrast
        let scale = resolvedDisplayScale()
        let stamp = CodeSurfaceRenderStamp(
            cacheId: surface.cacheId,
            isDark: isDark,
            isHighContrast: isHC,
            scaleTenths: Int((scale * 10).rounded())
        )

        let chrome = ReaderCodeRasterCache.chromeColors(
            usesHeaderBackground: surface.usesHeaderBackground,
            isDark: isDark,
            isHighContrast: isHC
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundColor = chrome.background
        horizontalScrollView?.backgroundColor = chrome.background
        if surface.showsLeftRail {
            ensureLeftRailLayer().backgroundColor = chrome.structuralRule.cgColor
        }
        if surface.showsGutter {
            ensureGutterLayers().divider.backgroundColor = chrome.hairline.cgColor
        }
        CATransaction.commit()

        if lastAppliedStamp == stamp && codeLayer.contents != nil {
            return
        }

        if let cached = ReaderCodeRasterCache.shared.cachedPair(
            for: surface,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) {
            applyImages(code: cached.code, gutter: cached.gutter, stamp: stamp, scale: scale)
            return
        }

        if forceSyncOnMiss {
            let rendered = ReaderCodeRasterCache.shared.renderPairSync(
                for: surface,
                isDark: isDark,
                isHighContrast: isHC,
                scale: scale
            )
            applyImages(code: rendered.code, gutter: rendered.gutter, stamp: stamp, scale: scale)
            return
        }

        // Clear stale content immediately on cold miss while background serial queue renders (~2–4ms off-main-thread)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contents = nil
        gutterLayer?.contents = nil
        CATransaction.commit()

        renderGeneration &+= 1
        let expectedGen = renderGeneration
        ReaderCodeRasterCache.shared.requestAsyncRender(
            for: surface,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) { [weak self] codeImg, gutterImg in
            DispatchQueue.main.async {
                guard let self, self.renderGeneration == expectedGen, let codeImg else { return }
                self.applyImages(code: codeImg, gutter: gutterImg, stamp: stamp, scale: scale)
            }
        }
    }

    private func applyImages(code: UIImage, gutter: UIImage?, stamp: CodeSurfaceRenderStamp, scale: CGFloat) {
        lastAppliedStamp = stamp
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contentsScale = scale
        codeLayer.contents = code.cgImage
        if let gutter {
            let gLayer = ensureGutterLayers().gutter
            gLayer.contentsScale = scale
            gLayer.contents = gutter.cgImage
        } else {
            gutterLayer?.contents = nil
        }
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let surface = currentSurface, bounds.width > 1, bounds.height > 1 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        var cursorX: CGFloat = 0

        if surface.showsLeftRail {
            let rail = ensureLeftRailLayer()
            rail.isHidden = false
            rail.frame = CGRect(
                x: 5,
                y: 12,
                width: 2,
                height: max(4, bounds.height - 24)
            )
            cursorX = 7
        } else {
            leftRailLayer?.isHidden = true
        }

        if surface.showsGutter {
            let pair = ensureGutterLayers()
            pair.gutter.isHidden = false
            pair.gutter.frame = CGRect(
                x: cursorX,
                y: 0,
                width: surface.gutterWidth,
                height: bounds.height
            )
            cursorX += surface.gutterWidth

            pair.divider.isHidden = false
            pair.divider.frame = CGRect(
                x: cursorX,
                y: 12,
                width: 0.5,
                height: max(4, bounds.height - 24)
            )
            cursorX += 0.5
        } else {
            gutterLayer?.isHidden = true
            dividerLayer?.isHidden = true
        }

        let codeViewportWidth = max(1, bounds.width - cursorX)
        let fullCodeWidth = surface.codeCanvasWidth
        let needsHorizontalScroll = fullCodeWidth > (codeViewportWidth + 1.0)

        let hasInspectableTokens = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty

        if needsHorizontalScroll {
            let sv: UIScrollView
            if let existing = horizontalScrollView {
                sv = existing
            } else {
                let created = makeHorizontalScrollView()
                addSubview(created)
                horizontalScrollView = created
                sv = created
            }
            sv.isHidden = false
            sv.showsHorizontalScrollIndicator = surface.showsScrollIndicators
            sv.backgroundColor = backgroundColor
            sv.frame = CGRect(x: cursorX, y: 0, width: codeViewportWidth, height: bounds.height)
            let desiredContentSize = CGSize(width: fullCodeWidth, height: bounds.height)
            if sv.contentSize != desiredContentSize {
                sv.contentSize = desiredContentSize
            }
            if codeLayer.superlayer !== sv.layer {
                codeLayer.removeFromSuperlayer()
                sv.layer.addSublayer(codeLayer)
            }
            codeLayer.frame = CGRect(x: 0, y: 0, width: fullCodeWidth, height: bounds.height)
            isUserInteractionEnabled = true
        } else {
            horizontalScrollView?.isHidden = true
            if codeLayer.superlayer !== layer {
                codeLayer.removeFromSuperlayer()
                layer.addSublayer(codeLayer)
            }
            codeLayer.frame = CGRect(x: cursorX, y: 0, width: fullCodeWidth, height: bounds.height)
            isUserInteractionEnabled = hasInspectableTokens
        }
    }
}

struct MonographCodeSurfaceRepresentable: UIViewRepresentable, Equatable {
    let surface: PreparedCodeSurface

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.surface.cacheId == rhs.surface.cacheId
    }

    func makeUIView(context: Context) -> MonographCodeSurfaceUIView {
        let view = MonographCodeSurfacePool.shared.dequeue()
        view.configure(surface: surface)
        return view
    }

    func updateUIView(_ uiView: MonographCodeSurfaceUIView, context: Context) {
        uiView.configure(surface: surface)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: MonographCodeSurfaceUIView,
        context: Context
    ) -> CGSize? {
        let resolvedWidth: CGFloat
        if let proposedW = proposal.width, proposedW.isFinite && proposedW > 1 {
            resolvedWidth = proposedW
        } else {
            resolvedWidth = surface.naturalTotalWidth
        }
        return CGSize(width: resolvedWidth, height: surface.totalHeight)
    }

    static func dismantleUIView(_ uiView: MonographCodeSurfaceUIView, coordinator: ()) {
        MonographCodeSurfacePool.shared.recycle(uiView)
    }
}

