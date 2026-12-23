import QuartzCore
import SwiftUI
import UIKit

// MARK: - GPU Snapshot Cross-Dissolve & Subtle Directional Paper-Cadence Drift Controller

@MainActor
final class ReaderChapterTransitionController {
    weak var overlayView: UIView?
    private weak var activeSnapshotView: UIView?
    private weak var activeScrollView: UIScrollView?
    private var activeToken: UInt64 = 0
    private var pendingDirection: CGFloat = 1.0
    private var pendingReduceMotion: Bool = false
    private var isAwaitingReveal: Bool = false
    private var failsafeWorkItem: DispatchWorkItem?
    private var pendingFailsafeCallback: (() -> Void)?

    /// Captures the outgoing Reader `UIScrollView` GPU IOSurface (~0.3ms) and pins it opaquely over the viewport.
    func captureOutgoingSnapshot(
        from scrollView: UIScrollView?,
        direction: CGFloat,
        reduceMotion: Bool,
        onFailsafeComplete: (() -> Void)? = nil
    ) {
        activeToken &+= 1
        let token = activeToken
        pendingDirection = direction
        pendingReduceMotion = reduceMotion
        pendingFailsafeCallback = onFailsafeComplete
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil

        guard let overlayView,
              let scrollView,
              scrollView.window != nil,
              scrollView.bounds.width > 1,
              scrollView.bounds.height > 1 else {
            cancelImmediate()
            onFailsafeComplete?()
            return
        }

        // Cleanly cancel any in-flight animations before taking a crisp snapshot (handles rapid sidebar clicking)
        scrollView.layer.removeAnimation(forKey: "readerChapterFade")
        scrollView.layer.removeAnimation(forKey: "readerChapterDrift")
        if let existing = activeSnapshotView {
            existing.layer.removeAllAnimations()
            existing.removeFromSuperview()
            activeSnapshotView = nil
        }

        guard let snapshot = scrollView.snapshotView(afterScreenUpdates: false) else {
            isAwaitingReveal = false
            onFailsafeComplete?()
            return
        }

        let targetFrame: CGRect
        if let svSuperview = scrollView.superview {
            targetFrame = overlayView.convert(scrollView.frame, from: svSuperview)
        } else {
            targetFrame = overlayView.bounds
        }

        snapshot.frame = targetFrame
        snapshot.alpha = 1.0
        snapshot.transform = .identity
        snapshot.isUserInteractionEnabled = false
        overlayView.addSubview(snapshot)

        activeSnapshotView = snapshot
        activeScrollView = scrollView
        isAwaitingReveal = true

        // Failsafe guarantees an opaque snapshot can never remain stuck even under rapid cancellations
        let failsafe = DispatchWorkItem { [weak self] in
            guard let self, self.activeToken == token, self.isAwaitingReveal else { return }
            let cb = self.pendingFailsafeCallback
            self.pendingFailsafeCallback = nil
            cb?()
            self.revealIncoming()
        }
        failsafeWorkItem = failsafe
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: failsafe)
    }

    /// Lifts the outgoing snapshot and animates both layers purely on the GPU (zero SwiftUI body diffs -> locked 120fps).
    func revealIncoming() {
        guard isAwaitingReveal else { return }
        isAwaitingReveal = false
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil
        pendingFailsafeCallback = nil

        let dir = pendingDirection
        let reduceMotion = pendingReduceMotion
        let snapshot = activeSnapshotView
        let scrollView = activeScrollView
        let revealToken = activeToken

        // Incoming live layer: pure presentation-layer CA animations (model opacity stays 1.0 & transform stays .identity!)
        if let layer = scrollView?.layer {
            layer.removeAnimation(forKey: "readerChapterFade")
            layer.removeAnimation(forKey: "readerChapterDrift")

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = Float(0.0)
            fade.toValue = Float(1.0)
            fade.duration = reduceMotion ? 0.09 : 0.11
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(fade, forKey: "readerChapterFade")

            if !reduceMotion {
                let drift = CABasicAnimation(keyPath: "transform.translation.y")
                drift.fromValue = CGFloat(6.0 * dir)
                drift.toValue = CGFloat(0.0)
                drift.duration = 0.11
                drift.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.add(drift, forKey: "readerChapterDrift")
            }
        }

        guard let snapshot else { return }
        if reduceMotion {
            UIView.animate(
                withDuration: 0.09,
                delay: 0,
                options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]
            ) {
                snapshot.alpha = 0
            } completion: { [weak self, weak snapshot] _ in
                snapshot?.removeFromSuperview()
                if let self, self.activeSnapshotView === snapshot, self.activeToken == revealToken {
                    self.activeSnapshotView = nil
                }
            }
        } else {
            UIView.animate(
                withDuration: 0.11,
                delay: 0,
                options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]
            ) {
                snapshot.alpha = 0
                snapshot.transform = CGAffineTransform(translationX: 0, y: -4.0 * dir)
            } completion: { [weak self, weak snapshot] _ in
                snapshot?.removeFromSuperview()
                if let self, self.activeSnapshotView === snapshot, self.activeToken == revealToken {
                    self.activeSnapshotView = nil
                }
            }
        }
    }

    func cancelImmediate() {
        activeToken &+= 1
        isAwaitingReveal = false
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil
        pendingFailsafeCallback = nil
        activeSnapshotView?.layer.removeAllAnimations()
        activeSnapshotView?.removeFromSuperview()
        activeSnapshotView = nil
        activeScrollView?.layer.removeAnimation(forKey: "readerChapterFade")
        activeScrollView?.layer.removeAnimation(forKey: "readerChapterDrift")
    }
}

struct ReaderChapterTransitionOverlay: UIViewRepresentable {
    let controller: ReaderChapterTransitionController

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        controller.overlayView = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if controller.overlayView !== uiView {
            controller.overlayView = uiView
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        for subview in uiView.subviews {
            subview.layer.removeAllAnimations()
            subview.removeFromSuperview()
        }
    }
}

// MARK: - Pure UIKit CALayer 2pt Progress Bar Controller (Zero SwiftUI Diffs at 120Hz!)

@MainActor
final class ReaderProgressBarController {
    weak var barView: ReaderProgressHairlineUIView?
    private(set) var currentProgress: CGFloat = 0

    func setProgress(_ value: Double) {
        let clamped = CGFloat(min(max(value, 0.0), 1.0))
        guard abs(clamped - currentProgress) >= 0.001
            || (clamped == 0 && currentProgress != 0)
            || (clamped == 1 && currentProgress != 1) else {
            return
        }
        currentProgress = clamped
        barView?.applyProgress(clamped)
    }
}

final class ReaderProgressHairlineUIView: UIView {
    private let trackLayer = CALayer()
    private let fillLayer = CALayer()
    private var progress: CGFloat = 0
    private var canvasUIColor: UIColor = .systemBackground
    private var trackUIColor: UIColor = .separator
    private var fillUIColor: UIColor = .tintColor

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .systemBackground
        isOpaque = true
        layer.isOpaque = true
        trackLayer.isOpaque = true
        fillLayer.isOpaque = true
        layer.addSublayer(trackLayer)
        fillLayer.anchorPoint = CGPoint(x: 0, y: 0.5)
        layer.addSublayer(fillLayer)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: ReaderProgressHairlineUIView, _) in
            self.applyResolvedLayerColors()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            applyResolvedLayerColors()
        }
    }

    func updateColors(canvas: UIColor, track: UIColor, fill: UIColor) {
        canvasUIColor = canvas
        trackUIColor = track
        fillUIColor = fill
        applyResolvedLayerColors()
    }

    private static func opaqueComposite(_ foreground: UIColor, alpha: CGFloat, over background: UIColor) -> CGColor {
        var fr: CGFloat = 0, fg: CGFloat = 0, fb: CGFloat = 0, fa: CGFloat = 1
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 1
        foreground.getRed(&fr, green: &fg, blue: &fb, alpha: &fa)
        background.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let eff = min(max(fa * alpha, 0), 1)
        let inv = 1.0 - eff
        return UIColor(
            red: fr * eff + br * inv,
            green: fg * eff + bg * inv,
            blue: fb * eff + bb * inv,
            alpha: 1.0
        ).cgColor
    }

    private func applyResolvedLayerColors() {
        let resolvedCanvas = canvasUIColor.resolvedColor(with: traitCollection)
        let resolvedTrack = trackUIColor.resolvedColor(with: traitCollection)
        let resolvedFill = fillUIColor.resolvedColor(with: traitCollection)
        backgroundColor = resolvedCanvas
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.backgroundColor = Self.opaqueComposite(resolvedTrack, alpha: 0.55, over: resolvedCanvas)
        fillLayer.backgroundColor = resolvedFill.cgColor
        CATransaction.commit()
    }

    func applyProgress(_ value: CGFloat) {
        progress = value
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fillLayer.isHidden = value <= 0.0005
        fillLayer.transform = CATransform3DMakeScale(max(0.0001, value), 1, 1)
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        fillLayer.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        fillLayer.position = CGPoint(x: 0, y: bounds.midY)
        fillLayer.isHidden = progress <= 0.0005
        fillLayer.transform = CATransform3DMakeScale(max(0.0001, progress), 1, 1)
        CATransaction.commit()
    }
}

// MARK: - Native UIKit UIScrollView 120Hz Observer Bridge (iPadOS 17.0+ Native, Zero SwiftUI Diff)

@MainActor
final class ReaderScrollBridgeController {
    weak var currentScrollView: UIScrollView?
    var isSuppressingScrollCallbacks: Bool = false
    var isInitialPositionRestoreComplete: Bool = false
    var pendingPreExpandContentHeight: CGFloat? = nil
    var onSyncNow: (() -> Void)?
    var onResetBuckets: (() -> Void)?

    func scrollToTop(animated: Bool = false) {
        guard let sv = currentScrollView else { return }
        let targetY = -sv.adjustedContentInset.top
        if abs(sv.contentOffset.y - targetY) > 0.5 || sv.isDecelerating {
            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: targetY), animated: animated)
        }
    }

    func beginUpwardHeightCompensation() {
        guard let sv = currentScrollView, sv.contentSize.height > 10 else { return }
        pendingPreExpandContentHeight = sv.contentSize.height
    }

    func resetTrackingBuckets() {
        pendingPreExpandContentHeight = nil
        onResetBuckets?()
    }

    func syncNow() {
        onSyncNow?()
    }
}

struct ReaderScrollViewBridge: UIViewRepresentable {
    let controller: ReaderScrollBridgeController
    let progressBarController: ReaderProgressBarController
    let scrollState: ReaderScrollState
    let inkScrollBridge: ReaderInkScrollBridge
    let actionRouter: ReaderBlockActionRouter
    let totalSections: Int
    let sectionFractions: [Double]
    let deferredBoundaryY: CGFloat
    let hasDeferredPrefix: Bool
    let deferredTailBoundaryY: CGFloat
    let hasDeferredTail: Bool
    let isDoodleMode: Bool
    let canvasUIColor: UIColor
    let onActiveScrollingChanged: (Bool) -> Void
    let onRequestExpandDeferredPrefix: (CGFloat) -> Void
    let onRequestExpandDeferredTail: () -> Void
    let onScrollViewWidthMeasured: (CGFloat) -> Void

    func makeUIView(context: Context) -> BridgeProbeView {
        let view = BridgeProbeView(
            controller: controller,
            progressBarController: progressBarController,
            scrollState: scrollState,
            inkScrollBridge: inkScrollBridge,
            actionRouter: actionRouter
        )
        view.updateConfiguration(
            totalSections: totalSections,
            sectionFractions: sectionFractions,
            deferredBoundaryY: deferredBoundaryY,
            hasDeferredPrefix: hasDeferredPrefix,
            deferredTailBoundaryY: deferredTailBoundaryY,
            hasDeferredTail: hasDeferredTail,
            isDoodleMode: isDoodleMode,
            canvasUIColor: canvasUIColor,
            onActiveScrollingChanged: onActiveScrollingChanged,
            onRequestExpandDeferredPrefix: onRequestExpandDeferredPrefix,
            onRequestExpandDeferredTail: onRequestExpandDeferredTail,
            onScrollViewWidthMeasured: onScrollViewWidthMeasured
        )
        return view
    }

    func updateUIView(_ uiView: BridgeProbeView, context: Context) {
        uiView.updateConfiguration(
            totalSections: totalSections,
            sectionFractions: sectionFractions,
            deferredBoundaryY: deferredBoundaryY,
            hasDeferredPrefix: hasDeferredPrefix,
            deferredTailBoundaryY: deferredTailBoundaryY,
            hasDeferredTail: hasDeferredTail,
            isDoodleMode: isDoodleMode,
            canvasUIColor: canvasUIColor,
            onActiveScrollingChanged: onActiveScrollingChanged,
            onRequestExpandDeferredPrefix: onRequestExpandDeferredPrefix,
            onRequestExpandDeferredTail: onRequestExpandDeferredTail,
            onScrollViewWidthMeasured: onScrollViewWidthMeasured
        )
        uiView.attachToEnclosingScrollViewIfNeeded()
    }

    static func dismantleUIView(_ uiView: BridgeProbeView, coordinator: ()) {
        uiView.detach(unregisterWindowRouter: true)
    }

    final class BridgeProbeView: UIView, UIGestureRecognizerDelegate {
        private let controller: ReaderScrollBridgeController
        private let progressBarController: ReaderProgressBarController
        private let scrollState: ReaderScrollState
        private let inkScrollBridge: ReaderInkScrollBridge
        private let actionRouter: ReaderBlockActionRouter
        private var registeredWindowId: ObjectIdentifier?

        private weak var observedScrollView: UIScrollView?
        private var observations: [NSKeyValueObservation] = []
        private var chromeTapRecognizer: UITapGestureRecognizer?

        private var totalSections: Int = 0
        private var sectionFractions: [Double] = []
        private var deferredBoundaryY: CGFloat = 0
        private var hasDeferredPrefix: Bool = false
        private var deferredTailBoundaryY: CGFloat = 0
        private var hasDeferredTail: Bool = false
        private var isDoodleMode: Bool = false
        private var canvasUIColor: UIColor = .systemBackground
        private var onActiveScrollingChanged: ((Bool) -> Void)?
        private var onRequestExpandDeferredPrefix: ((CGFloat) -> Void)?
        private var onRequestExpandDeferredTail: (() -> Void)?
        private var onScrollViewWidthMeasured: ((CGFloat) -> Void)?
        private var lastReportedViewportWidth: CGFloat = 0

        // Strictly plain non-`@Observable` state -> ZERO `@Observable` reads/writes inside KVO `contentOffset`!
        private var lastTrackedOffsetY: CGFloat = 0
        private var hasRecordedInitialOffset: Bool = false
        private var accumulatedDeltaY: CGFloat = 0
        private var latestProgress: Double = 0
        private var latestSectionIndex: Int = 0
        private var desiredChromeVisible: Bool = true
        private var isChromeSyncEnqueued: Bool = false
        private var isPrefixExpandEnqueued: Bool = false
        private var isTailExpandEnqueued: Bool = false
        private var lastActiveScrollOffsetY: CGFloat = 0
        private var lastScrollEventTimestamp: CFTimeInterval = 0
        private var lastExpandRequestTimestamp: CFTimeInterval = 0
        private var isLocallyScrolling: Bool = false
        private var isIdleCheckScheduled: Bool = false

        init(
            controller: ReaderScrollBridgeController,
            progressBarController: ReaderProgressBarController,
            scrollState: ReaderScrollState,
            inkScrollBridge: ReaderInkScrollBridge,
            actionRouter: ReaderBlockActionRouter
        ) {
            self.controller = controller
            self.progressBarController = progressBarController
            self.scrollState = scrollState
            self.inkScrollBridge = inkScrollBridge
            self.actionRouter = actionRouter
            super.init(frame: .zero)
            isHidden = true
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            if superview != nil {
                attachToEnclosingScrollViewIfNeeded()
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            syncWindowTapRouterRegistration()
            if window != nil {
                attachToEnclosingScrollViewIfNeeded()
            } else {
                stopActiveScrollIfNeeded()
            }
        }

        private func syncWindowTapRouterRegistration() {
            if let activeWindow = window {
                let winId = ObjectIdentifier(activeWindow)
                if registeredWindowId != winId {
                    if let oldId = registeredWindowId {
                        ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                    }
                    ReaderCodeSymbolTapRegistry.shared.register(router: actionRouter, for: activeWindow)
                    registeredWindowId = winId
                }
            } else if let oldId = registeredWindowId {
                ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                registeredWindowId = nil
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if observedScrollView == nil && window != nil {
                attachToEnclosingScrollViewIfNeeded()
            }
        }

        func updateConfiguration(
            totalSections: Int,
            sectionFractions: [Double],
            deferredBoundaryY: CGFloat,
            hasDeferredPrefix: Bool,
            deferredTailBoundaryY: CGFloat,
            hasDeferredTail: Bool,
            isDoodleMode: Bool,
            canvasUIColor: UIColor,
            onActiveScrollingChanged: @escaping (Bool) -> Void,
            onRequestExpandDeferredPrefix: @escaping (CGFloat) -> Void,
            onRequestExpandDeferredTail: @escaping () -> Void,
            onScrollViewWidthMeasured: @escaping (CGFloat) -> Void
        ) {
            self.totalSections = totalSections
            self.sectionFractions = sectionFractions
            self.deferredBoundaryY = deferredBoundaryY
            self.hasDeferredPrefix = hasDeferredPrefix
            self.deferredTailBoundaryY = deferredTailBoundaryY
            self.hasDeferredTail = hasDeferredTail
            self.isDoodleMode = isDoodleMode
            self.canvasUIColor = canvasUIColor
            self.onActiveScrollingChanged = onActiveScrollingChanged
            self.onRequestExpandDeferredPrefix = onRequestExpandDeferredPrefix
            self.onRequestExpandDeferredTail = onRequestExpandDeferredTail
            self.onScrollViewWidthMeasured = onScrollViewWidthMeasured
            if let sv = observedScrollView {
                sv.backgroundColor = canvasUIColor
                sv.isOpaque = true
            }
        }

        func attachToEnclosingScrollViewIfNeeded() {
            syncWindowTapRouterRegistration()
            guard let found = findEnclosingScrollView() else { return }
            if observedScrollView === found {
                found.backgroundColor = canvasUIColor
                found.isOpaque = true
                return
            }

            detach(unregisterWindowRouter: false)
            observedScrollView = found
            found.backgroundColor = canvasUIColor
            found.isOpaque = true

            controller.currentScrollView = found
            controller.onSyncNow = { [weak self] in
                self?.syncMetricsNow()
            }
            controller.onResetBuckets = { [weak self] in
                self?.resetBuckets()
            }

            // Lightweight 120Hz KVO on offset, contentSize, and bounds (ZERO @Observable mutations inside KVO!)
            let offsetObs = found.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: true, isContentSizeChange: false)
                }
            }
            let sizeObs = found.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: false, isContentSizeChange: true)
                }
            }
            let boundsObs = found.observe(\.bounds, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: false, isContentSizeChange: false)
                }
            }
            observations = [offsetObs, sizeObs, boundsObs]

            // Non-blocking single-tap recognizer replaces outer LazyVStack `.contentShape(Rectangle()).onTapGesture`
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
            tap.numberOfTapsRequired = 1
            tap.cancelsTouchesInView = false
            tap.delaysTouchesBegan = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            found.addGestureRecognizer(tap)
            chromeTapRecognizer = tap

            reportViewportWidthIfNeeded(found.bounds.width)
            syncMetricsNow()
        }

        private func reportViewportWidthIfNeeded(_ width: CGFloat) {
            guard width > 120, abs(width - lastReportedViewportWidth) >= 2 else { return }
            lastReportedViewportWidth = width
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.onScrollViewWidthMeasured?(width)
            }
        }

        func detach(unregisterWindowRouter: Bool = true) {
            stopActiveScrollIfNeeded()
            if unregisterWindowRouter, let oldId = registeredWindowId {
                ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                registeredWindowId = nil
            }
            for obs in observations {
                obs.invalidate()
            }
            observations.removeAll()

            if let tap = chromeTapRecognizer, let sv = observedScrollView {
                sv.removeGestureRecognizer(tap)
            }
            chromeTapRecognizer?.delegate = nil
            chromeTapRecognizer = nil

            if controller.currentScrollView === observedScrollView {
                controller.currentScrollView = nil
                controller.onSyncNow = nil
                controller.onResetBuckets = nil
            }
            observedScrollView = nil
        }

        private func findEnclosingScrollView() -> UIScrollView? {
            var current = superview
            while let candidate = current {
                if let sv = candidate as? UIScrollView {
                    return sv
                }
                current = candidate.superview
            }
            return nil
        }

        private func resetBuckets() {
            lastTrackedOffsetY = 0
            hasRecordedInitialOffset = false
            accumulatedDeltaY = 0
            latestProgress = 0
            latestSectionIndex = 0
            desiredChromeVisible = true
            isChromeSyncEnqueued = false
            isPrefixExpandEnqueued = false
            isTailExpandEnqueued = false
            lastActiveScrollOffsetY = 0
        }

        private func syncMetricsNow() {
            handleObservedScroll(isOffsetChange: false, isContentSizeChange: false)
            scrollState.syncIdleMetrics(progress: latestProgress, sectionIndex: latestSectionIndex)
        }

        private func enqueueChromeVisibilityFlush() {
            guard !isChromeSyncEnqueued else { return }
            isChromeSyncEnqueued = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isChromeSyncEnqueued = false
                guard !self.controller.isSuppressingScrollCallbacks else { return }
                if self.desiredChromeVisible {
                    // Pure GPU fade-in of permanently-mounted folio pill (0 Text/popover work mid-scroll!)
                    self.scrollState.showReadingChromeOnly()
                } else {
                    self.scrollState.hideReadingChrome()
                }
            }
        }

        private func handleObservedScroll(isOffsetChange: Bool, isContentSizeChange: Bool) {
            guard let sv = observedScrollView else { return }

            // Compensate upward scroll offset cleanly when deferred prefix blocks materialize above viewport
            if isContentSizeChange, let preHeight = controller.pendingPreExpandContentHeight {
                let deltaH = sv.contentSize.height - preHeight
                if abs(deltaH) > 0.5 {
                    controller.pendingPreExpandContentHeight = nil
                    let minY = -sv.adjustedContentInset.top
                    sv.contentOffset.y = max(minY, sv.contentOffset.y + deltaH)
                }
            }

            let topInset = sv.adjustedContentInset.top
            let bottomInset = sv.adjustedContentInset.bottom
            let viewportW = sv.bounds.width
            let viewportH = sv.bounds.height
            let contentH = sv.contentSize.height
            let exactOffsetY = sv.contentOffset.y + topInset

            if !isOffsetChange && !isContentSizeChange {
                reportViewportWidthIfNeeded(viewportW)
            }

            // 1. Imperative 120Hz ink notification (zero SwiftUI body diff!)
            inkScrollBridge.notifyImperativeScroll(
                offsetY: exactOffsetY,
                viewportWidth: viewportW,
                viewportHeight: viewportH
            )

            guard !controller.isSuppressingScrollCallbacks else { return }
            guard viewportH > 10 && contentH > 10 else { return }

            // 2. Imperative 120Hz GPU CALayer progress hairline (zero SwiftUI body diff!)
            let visibleHeight = max(1, viewportH - topInset - bottomInset)
            let maxOffset = max(1, contentH - visibleHeight)
            let clampedOffset = min(max(exactOffsetY, 0), maxOffset)
            let clampedProgress = min(max(Double(clampedOffset / maxOffset), 0.0), 1.0)
            progressBarController.setProgress(clampedProgress)

            let sectionIdx = ReaderScrollState.resolveSectionIndex(
                for: clampedProgress,
                totalSections: totalSections,
                sectionFractions: sectionFractions
            )
            latestProgress = clampedProgress
            latestSectionIndex = sectionIdx

            // 3. Upward/downward deferred window expansion (always dispatched async off KVO!)
            if isOffsetChange && hasDeferredPrefix && !isPrefixExpandEnqueued && exactOffsetY < deferredBoundaryY + 520 {
                let now = CACurrentMediaTime()
                if (now - lastExpandRequestTimestamp) > 0.08 {
                    lastExpandRequestTimestamp = now
                    isPrefixExpandEnqueued = true
                    let targetOffset = exactOffsetY
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        self.isPrefixExpandEnqueued = false
                        self.onRequestExpandDeferredPrefix?(targetOffset)
                    }
                }
            }

            if isOffsetChange && hasDeferredTail && !isTailExpandEnqueued && (exactOffsetY + viewportH) > deferredTailBoundaryY - 520 {
                isTailExpandEnqueued = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.isTailExpandEnqueued = false
                    self.onRequestExpandDeferredTail?()
                }
            }

            // 4. Strictly ZERO `@Observable` reads or writes inside KVO `contentOffset`!
            //    Chrome hide/show transitions are coalesced onto `DispatchQueue.main.async` strictly as 1-shot
            //    pure-GPU opacity/offset flips; exact section/progress metrics flush ONCE on 240ms scroll idle!
            if !hasRecordedInitialOffset {
                lastTrackedOffsetY = clampedOffset
                hasRecordedInitialOffset = true
                accumulatedDeltaY = 0
            } else if isOffsetChange {
                let stepDelta = clampedOffset - lastTrackedOffsetY
                lastTrackedOffsetY = clampedOffset

                if stepDelta > 0 {
                    if accumulatedDeltaY < 0 { accumulatedDeltaY = 0 }
                    accumulatedDeltaY += stepDelta
                    if accumulatedDeltaY > 24 && clampedOffset > 30 {
                        accumulatedDeltaY = 0
                        if desiredChromeVisible {
                            desiredChromeVisible = false
                            enqueueChromeVisibilityFlush()
                        }
                    }
                } else if stepDelta < 0 {
                    if accumulatedDeltaY > 0 { accumulatedDeltaY = 0 }
                    accumulatedDeltaY += stepDelta
                    if accumulatedDeltaY < -44 {
                        accumulatedDeltaY = 0
                        if !desiredChromeVisible {
                            desiredChromeVisible = true
                            enqueueChromeVisibilityFlush()
                        }
                    }
                }
            }

            // 5. Active-scroll transition signal (1-shot async on start & 240ms idle end — NEVER sync in KVO!)
            if isOffsetChange && abs(exactOffsetY - lastActiveScrollOffsetY) >= 1.5 {
                lastActiveScrollOffsetY = exactOffsetY
                lastScrollEventTimestamp = CACurrentMediaTime()
                if !isLocallyScrolling {
                    isLocallyScrolling = true
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.isLocallyScrolling else { return }
                        self.onActiveScrollingChanged?(true)
                    }
                    scheduleIdleCheckIfNeeded()
                }
            }
        }

        private func scheduleIdleCheckIfNeeded() {
            guard !isIdleCheckScheduled else { return }
            isIdleCheckScheduled = true
            let elapsed = CACurrentMediaTime() - lastScrollEventTimestamp
            let delay = max(0.02, 0.24 - elapsed)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.isIdleCheckScheduled = false
                guard self.isLocallyScrolling else { return }
                let sinceLast = CACurrentMediaTime() - self.lastScrollEventTimestamp
                if sinceLast >= 0.23 {
                    self.isLocallyScrolling = false
                    self.onActiveScrollingChanged?(false)
                    // At top/bottom edge on rest, reveal folio pill cleanly; flush exact progress & section ONCE!
                    if self.latestProgress < 0.02 || self.latestProgress > 0.96 {
                        self.desiredChromeVisible = true
                    }
                    self.scrollState.syncOnScrollIdle(
                        progress: self.latestProgress,
                        sectionIndex: self.latestSectionIndex,
                        ensureChromeVisible: self.desiredChromeVisible
                    )
                } else {
                    self.scheduleIdleCheckIfNeeded()
                }
            }
        }

        private func stopActiveScrollIfNeeded() {
            if isLocallyScrolling {
                isLocallyScrolling = false
                onActiveScrollingChanged?(false)
            }
        }

        // MARK: - Non-Blocking Chrome Toggle Tap Delegate

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard !isDoodleMode, let sv = observedScrollView else { return false }
            if sv.isDragging || sv.isDecelerating {
                return false
            }

            var current = touch.view
            while let view = current, view !== sv {
                if view is UIControl || view is UITextInput {
                    return false
                }
                if let nestedScroll = view as? UIScrollView, nestedScroll !== sv {
                    return false
                }
                let className = NSStringFromClass(type(of: view))
                if className.hasPrefix("AV") {
                    return false
                }
                current = view.superview
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // Never block SwiftUI Buttons, horizontal code scrolls, or UIScrollView pan/bounce
            true
        }

        @objc private func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended,
                  !isDoodleMode,
                  let sv = observedScrollView,
                  !sv.isDragging,
                  !sv.isDecelerating else {
                return
            }
            guard (CACurrentMediaTime() - lastScrollEventTimestamp) > 0.14 else { return }

            // Defer 1 micro-tick so any SwiftUI Button action on the same touch cycle marks `ReaderInteractiveTapGate`
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      !self.isDoodleMode,
                      !ReaderInteractiveTapGate.wasRecentlyHandled,
                      (CACurrentMediaTime() - self.lastScrollEventTimestamp) > 0.14 else {
                    return
                }
                if !self.scrollState.isReadingChromeVisible {
                    self.desiredChromeVisible = true
                    self.scrollState.syncSnapshot(
                        progress: self.latestProgress,
                        sectionIndex: self.latestSectionIndex,
                        showChrome: true
                    )
                } else {
                    self.desiredChromeVisible = false
                    self.scrollState.hideReadingChrome()
                }
            }
        }
    }
}

