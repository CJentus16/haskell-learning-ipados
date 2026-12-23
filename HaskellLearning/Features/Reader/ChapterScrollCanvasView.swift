import QuartzCore
import SwiftUI
import UIKit

// MARK: - Dedicated Persistent Native UICollectionView Monograph Canvas (Locked 120Hz ProMotion)

struct ReaderScrollCanvasView: View {
    let prepared: PreparedChapterContent
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let proseMaxWidth: CGFloat
    let breakoutMaxWidth: CGFloat
    let isRegularWidth: Bool
    let isWideDetail: Bool
    let canShowMediaDiptych: Bool
    let isStandalone: Bool
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let inkScrollBridge: ReaderInkScrollBridge
    let scrollState: ReaderScrollState
    let sectionHighlightState: ReaderSectionHighlightState
    let progressBarController: ReaderProgressBarController
    let scrollBridgeController: ReaderScrollBridgeController
    let transitionController: ReaderChapterTransitionController
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal
    @Binding var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var collectionController = ReaderMonographCollectionController()

    init(
        prepared: PreparedChapterContent,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        proseMaxWidth: CGFloat,
        breakoutMaxWidth: CGFloat,
        isRegularWidth: Bool,
        isWideDetail: Bool,
        canShowMediaDiptych: Bool,
        isStandalone: Bool,
        isDoodleMode: Bool,
        doodleStore: ReaderDoodleStore,
        inkScrollBridge: ReaderInkScrollBridge,
        scrollState: ReaderScrollState,
        sectionHighlightState: ReaderSectionHighlightState,
        progressBarController: ReaderProgressBarController,
        scrollBridgeController: ReaderScrollBridgeController,
        transitionController: ReaderChapterTransitionController,
        actionRouter: ReaderBlockActionRouter,
        scratchpadRefreshSignal: ReaderScratchpadRefreshSignal,
        scrollTargetSectionId: Binding<String?>
    ) {
        self.prepared = prepared
        self.palette = palette
        self.fontScale = fontScale
        self.proseMaxWidth = proseMaxWidth
        self.breakoutMaxWidth = breakoutMaxWidth
        self.isRegularWidth = isRegularWidth
        self.isWideDetail = isWideDetail
        self.canShowMediaDiptych = canShowMediaDiptych
        self.isStandalone = isStandalone
        self.isDoodleMode = isDoodleMode
        self.doodleStore = doodleStore
        self.inkScrollBridge = inkScrollBridge
        self.scrollState = scrollState
        self.sectionHighlightState = sectionHighlightState
        self.progressBarController = progressBarController
        self.scrollBridgeController = scrollBridgeController
        self.transitionController = transitionController
        self.actionRouter = actionRouter
        self.scratchpadRefreshSignal = scratchpadRefreshSignal
        self._scrollTargetSectionId = scrollTargetSectionId
    }

    var body: some View {
        ReaderMonographCollectionViewRepresentable(
            prepared: prepared,
            store: store,
            palette: palette,
            fontScale: fontScale,
            proseMaxWidth: proseMaxWidth,
            breakoutMaxWidth: breakoutMaxWidth,
            isRegularWidth: isRegularWidth,
            isWideDetail: isWideDetail,
            canShowMediaDiptych: canShowMediaDiptych,
            isStandalone: isStandalone,
            isDoodleMode: isDoodleMode,
            reduceMotion: reduceMotion,
            highlightSignature: 0,
            inkScrollBridge: inkScrollBridge,
            scrollState: scrollState,
            sectionHighlightState: sectionHighlightState,
            progressBarController: progressBarController,
            scrollBridgeController: scrollBridgeController,
            actionRouter: actionRouter,
            scratchpadRefreshSignal: scratchpadRefreshSignal,
            collectionController: collectionController
        )
        // Opaque canvas eliminates full-screen alpha-blending over shell backdrop on A10X
        .background(palette.canvas.ignoresSafeArea())
        .modifier(ReaderSoftScrollEdgeModifier())
        .background {
            ReaderSectionPersistenceObserver(
                chapterId: prepared.chapterId,
                sectionsMeta: prepared.sectionsMeta,
                scrollState: scrollState,
                scrollBridgeController: scrollBridgeController
            )
            ReaderHighlightSyncObserver(collectionController: collectionController)
        }
        .overlay {
            ReaderInkOverlayHost(
                isDoodleMode: isDoodleMode,
                doodleStore: doodleStore,
                inkScrollBridge: inkScrollBridge
            )
        }
        .onChange(of: store.readerScrollRequest) { _, request in
            guard !isStandalone,
                  let request,
                  request.chapterId == prepared.chapterId,
                  !request.anchorId.isEmpty else {
                return
            }
            store.consumeReaderScrollRequest(nonce: request.nonce)
            collectionController.scrollToAnchor(request.anchorId, pulseHighlight: true)
        }
        .onChange(of: scrollTargetSectionId) { _, targetId in
            guard let targetId, !targetId.isEmpty else { return }
            collectionController.scrollToAnchor(targetId, pulseHighlight: true)
        }
        .task(id: prepared.chapterId) {
            await restoreInitialLandingPosition()
        }
        .onChange(of: store.debugScrollToCheckpoint) { _, shouldScroll in
            if shouldScroll {
                Task { @MainActor in
                    await consumeDebugScrollToCheckpointIfNeeded()
                }
            }
        }
    }

    // Resolve initial landing target underneath the opaque GPU snapshot BEFORE lifting it!
    // With O(1) precomputed `ReaderMonographLayout`, jumping to top or any deep section takes <2ms!
    private func restoreInitialLandingPosition() async {
        var resolvedAnchor: String? = nil
        var shouldPulse = false

        if !isStandalone,
           let req = store.readerScrollRequest,
           req.chapterId == prepared.chapterId,
           !req.anchorId.isEmpty {
            store.consumeReaderScrollRequest(nonce: req.nonce)
            resolvedAnchor = req.anchorId
            shouldPulse = true
        } else if let legacyTarget = scrollTargetSectionId ?? (!isStandalone ? store.pendingScrollSectionId : nil),
                  !legacyTarget.isEmpty {
            if !isStandalone && store.pendingScrollSectionId == legacyTarget {
                store.pendingScrollSectionId = nil
            }
            resolvedAnchor = legacyTarget
            shouldPulse = true
        } else if let savedSectionId = store.lastReadSectionId(for: prepared.chapterId),
                  let savedMeta = prepared.sectionsMeta.first(where: { $0.id == savedSectionId }),
                  savedMeta.index > 0 {
            resolvedAnchor = savedSectionId
            shouldPulse = false
        }

        if let targetAnchor = resolvedAnchor {
            collectionController.scrollToAnchor(targetAnchor, pulseHighlight: shouldPulse)
        } else {
            collectionController.scrollToTop(animated: false)
        }

        scrollBridgeController.isInitialPositionRestoreComplete = true
        scrollBridgeController.isSuppressingScrollCallbacks = false

        // Lift the opaque GPU snapshot immediately without an extra DispatchQueue.main.async hop!
        transitionController.revealIncoming()

        await consumeDebugScrollToCheckpointIfNeeded()
    }

    private func consumeDebugScrollToCheckpointIfNeeded() async {
        guard store.debugScrollToCheckpoint, let anchor = prepared.checkpointAnchorId else { return }
        store.debugScrollToCheckpoint = false
        try? await Task.sleep(nanoseconds: 220_000_000)
        guard !Task.isCancelled else { return }
        collectionController.scrollToAnchor(anchor, pulseHighlight: true)
    }
}

/// Zero-layout isolated observer that syncs visible pure-UIKit `ReaderKeyPointsCell`s whenever
/// `store.savedHighlightKeys` changes externally (e.g. from Folio Pill), without waking `ReaderScrollCanvasView.body`.
private struct ReaderHighlightSyncObserver: View {
    let collectionController: ReaderMonographCollectionController
    @Environment(AppStateStore.self) private var store

    var body: some View {
        let count = store.savedHighlightKeys.count
        let hash = store.savedHighlightKeys.hashValue
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: count) { _, _ in
                collectionController.syncVisibleKeyPointsHighlights()
            }
            .onChange(of: hash) { _, _ in
                collectionController.syncVisibleKeyPointsHighlights()
            }
    }
}

/// Zero-layout isolated leaf observer for debounced `lastReadSectionIdByChapter` persistence.
/// Observes ONLY `scrollState.settledSectionIndex` (updated on 240ms idle / jumps) so 0 wakeups happen during active scroll!
struct ReaderSectionPersistenceObserver: View {
    let chapterId: Int
    let sectionsMeta: [PreparedSectionMeta]
    let scrollState: ReaderScrollState
    let scrollBridgeController: ReaderScrollBridgeController

    @Environment(AppStateStore.self) private var store
    @State private var debounceTask: Task<Void, Never>? = nil
    @State private var pendingSectionId: String? = nil

    var body: some View {
        let currentIndex = scrollState.settledSectionIndex
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: chapterId) { oldChapterId, _ in
                debounceTask?.cancel()
                debounceTask = nil
                if scrollBridgeController.isInitialPositionRestoreComplete, let pendingSectionId {
                    store.recordLastReadSection(pendingSectionId, for: oldChapterId)
                }
                pendingSectionId = nil
            }
            .onChange(of: currentIndex) { _, newIndex in
                guard scrollBridgeController.isInitialPositionRestoreComplete,
                      sectionsMeta.indices.contains(newIndex) else { return }
                let sectionId = sectionsMeta[newIndex].id
                pendingSectionId = sectionId
                debounceTask?.cancel()
                let targetChapterId = chapterId
                debounceTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    guard !Task.isCancelled else { return }
                    store.recordLastReadSection(sectionId, for: targetChapterId)
                    if pendingSectionId == sectionId {
                        pendingSectionId = nil
                    }
                }
            }
            .onDisappear {
                debounceTask?.cancel()
                debounceTask = nil
                if scrollBridgeController.isInitialPositionRestoreComplete, let pendingSectionId {
                    store.recordLastReadSection(pendingSectionId, for: chapterId)
                }
                pendingSectionId = nil
            }
    }
}

/// Isolated ink overlay host: returns EmptyView (0 ZStack / 0 `.clipped()` offscreen mask) when
/// doodle mode is OFF and chapter has no visible ink strokes. UIKit views resolve Light/Dark natively via traits!
private struct ReaderInkOverlayHost: View {
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let inkScrollBridge: ReaderInkScrollBridge

    var body: some View {
        let showPersisted = doodleStore.hasStrokes && !doodleStore.isInkHidden
        if isDoodleMode || showPersisted {
            ZStack {
                if showPersisted {
                    ReaderPersistedInkLayer(
                        doodleStore: doodleStore,
                        scrollBridge: inkScrollBridge
                    )
                }

                if isDoodleMode {
                    ReaderLiveDoodleOverlay(
                        doodleStore: doodleStore,
                        scrollBridge: inkScrollBridge,
                        tool: doodleStore.selectedTool,
                        colorId: doodleStore.selectedColor,
                        customHex: doodleStore.customColorHex,
                        allowsFingerDrawing: doodleStore.allowsFingerDrawing
                    )
                    .accessibilityLabel("精读正文实时涂鸦层")
                }
            }
            .clipped()
        }
    }
}

// MARK: - Top 2pt Pure-UIKit CALayer Progress Hairline (Zero SwiftUI Diff During 120Hz Scroll!)

private struct ReaderProgressHairlineRepresentable: UIViewRepresentable {
    let controller: ReaderProgressBarController
    let canvasUIColor: UIColor
    let trackUIColor: UIColor
    let fillUIColor: UIColor

    func makeUIView(context: Context) -> ReaderProgressHairlineUIView {
        let view = ReaderProgressHairlineUIView(frame: .zero)
        view.updateColors(canvas: canvasUIColor, track: trackUIColor, fill: fillUIColor)
        controller.barView = view
        view.applyProgress(controller.currentProgress)
        return view
    }

    func updateUIView(_ uiView: ReaderProgressHairlineUIView, context: Context) {
        if controller.barView !== uiView {
            controller.barView = uiView
        }
        uiView.updateColors(canvas: canvasUIColor, track: trackUIColor, fill: fillUIColor)
        uiView.applyProgress(controller.currentProgress)
    }

    static func dismantleUIView(_ uiView: ReaderProgressHairlineUIView, coordinator: ()) {}
}

struct ReaderProgressHairlineView: View {
    let controller: ReaderProgressBarController
    let canvasUIColor: UIColor
    let trackUIColor: UIColor
    let fillUIColor: UIColor

    var body: some View {
        ReaderProgressHairlineRepresentable(
            controller: controller,
            canvasUIColor: canvasUIColor,
            trackUIColor: trackUIColor,
            fillUIColor: fillUIColor
        )
        .frame(height: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
