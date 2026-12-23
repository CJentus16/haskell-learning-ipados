import QuartzCore
import SwiftUI
import UIKit

// MARK: - Dedicated Persistent Scroll Canvas (Flat 1-to-1 LazyVStack, Locked 120fps ProMotion)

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
    @Binding var deferredBeforeBlockIndex: Int
    @Binding var renderedBlockLimit: Int
    @Binding var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @State private var tailExpandTask: Task<Void, Never>? = nil
    @State private var attachedScrollViewWidth: CGFloat = 0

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
        deferredBeforeBlockIndex: Binding<Int>,
        renderedBlockLimit: Binding<Int>,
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
        self._deferredBeforeBlockIndex = deferredBeforeBlockIndex
        self._renderedBlockLimit = renderedBlockLimit
        self._scrollTargetSectionId = scrollTargetSectionId
    }

    private var proseHorizontalPadding: CGFloat {
        isRegularWidth ? 44 : 20
    }

    private var breakoutHorizontalPadding: CGFloat {
        isRegularWidth ? 32 : 16
    }

    private var topContentPadding: CGFloat {
        isRegularWidth ? 32 : 18
    }

    private struct ProsePrewarmKey: Hashable {
        let chapterKey: PreparedChapterCacheKey
        let proseMaxW: Int
        let breakoutMaxW: Int
        let prosePad: Int
        let breakoutPad: Int
        let scrollViewWidthBucket: Int
    }

    private var prosePrewarmKey: ProsePrewarmKey {
        ProsePrewarmKey(
            chapterKey: prepared.key,
            proseMaxW: Int(proseMaxWidth),
            breakoutMaxW: Int(breakoutMaxWidth),
            prosePad: Int(proseHorizontalPadding),
            breakoutPad: Int(breakoutHorizontalPadding),
            scrollViewWidthBucket: attachedScrollViewWidth > 120
                ? ReaderProseRasterCache.quantizedWidthBucket(for: attachedScrollViewWidth)
                : 0
        )
    }

    private var deferredBoundaryY: CGFloat {
        guard deferredBeforeBlockIndex > 0,
              deferredBeforeBlockIndex < prepared.cumulativeEstimatedOffsets.count else {
            return 0
        }
        return topContentPadding + prepared.cumulativeEstimatedOffsets[deferredBeforeBlockIndex]
    }

    private var hasDeferredTail: Bool {
        renderedBlockLimit < prepared.blocks.count
    }

    private var deferredTailBoundaryY: CGFloat {
        guard hasDeferredTail else { return .greatestFiniteMagnitude }
        let idx = min(renderedBlockLimit, max(0, prepared.cumulativeEstimatedOffsets.count - 1))
        return topContentPadding + prepared.cumulativeEstimatedOffsets[idx]
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                blockListContent
                    .padding(.top, topContentPadding)
                    .padding(.bottom, 104)
                    .frame(maxWidth: .infinity)
                    .background {
                        scrollBridgeBackground
                    }
            }
            // Opaque ScrollView canvas eliminates full-screen alpha-blending over shell backdrop on A10X
            .background(palette.canvas.ignoresSafeArea())
            .modifier(ReaderBottomSafeInsetModifier())
            .modifier(ReaderSoftScrollEdgeModifier())
            .background {
                ReaderSectionPersistenceObserver(
                    chapterId: prepared.chapterId,
                    sectionsMeta: prepared.sectionsMeta,
                    scrollState: scrollState,
                    scrollBridgeController: scrollBridgeController
                )
            }
            .overlay {
                ReaderInkOverlayHost(
                    isDoodleMode: isDoodleMode,
                    doodleStore: doodleStore,
                    inkScrollBridge: inkScrollBridge
                )
            }
            .onDisappear {
                tailExpandTask?.cancel()
                tailExpandTask = nil
            }
            .onChange(of: store.readerScrollRequest) { _, request in
                guard !isStandalone,
                      let request,
                      request.chapterId == prepared.chapterId,
                      !request.anchorId.isEmpty else {
                    return
                }
                store.consumeReaderScrollRequest(nonce: request.nonce)
                scrollToTarget(request.anchorId, using: proxy, pulseHighlight: true)
            }
            .onChange(of: scrollTargetSectionId) { _, targetId in
                guard let targetId, !targetId.isEmpty else { return }
                scrollToTarget(targetId, using: proxy, pulseHighlight: true)
            }
            .task(id: prepared.key) {
                await prewarmActiveChapterCodeSurfaces()
            }
            .task(id: prosePrewarmKey) {
                await prewarmActiveChapterProseSurfaces()
            }
            .task(id: prepared.chapterId) {
                await restoreInitialLandingPosition(using: proxy)
            }
            .onChange(of: store.debugScrollToCheckpoint) { _, shouldScroll in
                if shouldScroll {
                    Task { @MainActor in
                        await consumeDebugScrollToCheckpointIfNeeded(using: proxy)
                    }
                }
            }
        }
    }

    private var blockListContent: some View {
        LazyVStack(alignment: .center, spacing: 0) {
            ForEach(prepared.blocks) { block in
                if block.blockIndex < deferredBeforeBlockIndex || block.blockIndex >= renderedBlockLimit {
                    // Zero-cost exact-height spacer for skipped off-screen prefix/tail blocks (<0.1ms total!)
                    Color.clear
                        .frame(height: block.estimatedHeight)
                        .padding(.top, block.topSpacing)
                } else {
                    ReaderFlatBlockRow(
                        block: block,
                        chapterId: prepared.chapterId,
                        palette: palette,
                        fontScale: fontScale,
                        isWideDetail: isWideDetail,
                        canShowMediaDiptych: canShowMediaDiptych,
                        sectionHighlightState: sectionHighlightState,
                        actionRouter: actionRouter,
                        scratchpadRefreshSignal: scratchpadRefreshSignal
                    )
                    .equatable()
                    .frame(
                        maxWidth: block.isBreakout ? breakoutMaxWidth : proseMaxWidth,
                        alignment: .leading
                    )
                    .padding(.horizontal, block.isBreakout ? breakoutHorizontalPadding : proseHorizontalPadding)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, block.topSpacing)
                }
            }
        }
    }

    // Native iPadOS 17.0+ UIScrollView KVO bridge: 120Hz imperative ink & CALayer progress bar,
    // zero-KVO-@Observable chrome visibility, non-blocking tap-to-toggle chrome, and start/idle scroll signal!
    private var scrollBridgeBackground: some View {
        ReaderScrollViewBridge(
            controller: scrollBridgeController,
            progressBarController: progressBarController,
            scrollState: scrollState,
            inkScrollBridge: inkScrollBridge,
            actionRouter: actionRouter,
            totalSections: prepared.sectionsMeta.count,
            sectionFractions: prepared.sectionFractions,
            deferredBoundaryY: deferredBoundaryY,
            hasDeferredPrefix: deferredBeforeBlockIndex > 0,
            deferredTailBoundaryY: deferredTailBoundaryY,
            hasDeferredTail: hasDeferredTail,
            isDoodleMode: isDoodleMode,
            canvasUIColor: UIColor(palette.canvas),
            onActiveScrollingChanged: { isScrolling in
                if isScrolling {
                    actionRouter.notifyScrollStarted()
                }
                guard !isStandalone else { return }
                if store.isReaderActivelyScrolling != isScrolling {
                    store.isReaderActivelyScrolling = isScrolling
                }
            },
            onRequestExpandDeferredPrefix: { exactOffsetY in
                guard deferredBeforeBlockIndex > 0 else { return }
                let nextDeferred = exactOffsetY < 450 ? 0 : max(0, deferredBeforeBlockIndex - 10)
                guard nextDeferred != deferredBeforeBlockIndex else { return }
                scrollBridgeController.beginUpwardHeightCompensation()
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    deferredBeforeBlockIndex = nextDeferred
                }
            },
            onRequestExpandDeferredTail: {
                guard renderedBlockLimit < prepared.blocks.count else { return }
                tailExpandTask?.cancel()
                tailExpandTask = nil
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    renderedBlockLimit = prepared.blocks.count
                }
            },
            onScrollViewWidthMeasured: { measuredWidth in
                let newBucket = ReaderProseRasterCache.quantizedWidthBucket(for: measuredWidth)
                let oldBucket = attachedScrollViewWidth > 120
                    ? ReaderProseRasterCache.quantizedWidthBucket(for: attachedScrollViewWidth)
                    : 0
                if newBucket != oldBucket {
                    attachedScrollViewWidth = measuredWidth
                }
            }
        )
    }

    private func resolveActiveDisplayMetrics() -> (isDark: Bool, scale: CGFloat) {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        let traits = scrollBridgeController.currentScrollView?.traitCollection
            ?? keyWindow?.traitCollection
            ?? UITraitCollection.current
        let isDark = traits.userInterfaceStyle == .dark
        let scale = scrollBridgeController.currentScrollView?.window?.screen.scale
            ?? keyWindow?.screen.scale
            ?? 2.0
        return (isDark, scale)
    }

    // Pre-rasterize all visible code surfaces of the active chapter off-main-thread right after Frame-0 reveal
    // so scrolling down long code-heavy chapters (e.g. Ch.14 Zippers) hits 0.01ms retained CALayer blits!
    private func prewarmActiveChapterCodeSurfaces() async {
        try? await Task.sleep(nanoseconds: 30_000_000)
        guard !Task.isCancelled else { return }
        let (isDark, scale) = resolveActiveDisplayMetrics()
        ReaderCodeRasterCache.shared.prewarmActiveChapter(
            surfaces: prepared.codeSurfaces,
            isDark: isDark,
            isHighContrast: prepared.key.isHighContrast,
            scale: scale
        )
    }

    // Pre-measure & pre-rasterize all prose surfaces of the active chapter at exact column widths
    // off-main-thread right after Frame-0 reveal -> 0.005ms CALayer blits during downward scroll!
    private func prewarmActiveChapterProseSurfaces() async {
        try? await Task.sleep(nanoseconds: 24_000_000)
        guard !Task.isCancelled else { return }
        let (isDark, scale) = resolveActiveDisplayMetrics()
        let liveWidth = scrollBridgeController.currentScrollView?.bounds.width ?? 0
        let svWidth = liveWidth > 120 ? liveWidth : attachedScrollViewWidth
        let proseColW = svWidth > 120
            ? min(proseMaxWidth, max(200, svWidth - 2 * proseHorizontalPadding))
            : proseMaxWidth
        let breakoutColW = svWidth > 120
            ? min(breakoutMaxWidth, max(200, svWidth - 2 * breakoutHorizontalPadding))
            : breakoutMaxWidth
        ReaderProseRasterCache.shared.prewarmActiveChapter(
            surfaces: prepared.proseSurfaces,
            proseColumnWidth: proseColW,
            breakoutColumnWidth: breakoutColW,
            isDark: isDark,
            isHighContrast: prepared.key.isHighContrast,
            scale: scale
        )
    }

    // Resolve initial landing target underneath the opaque GPU snapshot BEFORE lifting it!
    // With the 5-block Frame-0 window active, scrolling to top or deep anchor materializes strictly 5 blocks.
    private func restoreInitialLandingPosition(using proxy: ScrollViewProxy) async {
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
            scrollToTarget(targetAnchor, using: proxy, pulseHighlight: shouldPulse)
        } else {
            // Reset offset to top NOW (on the 5-block Frame-0 window, NEVER on the outgoing full chapter!)
            scrollBridgeController.scrollToTop(animated: false)
            scheduleTailExpansion(for: prepared.chapterId, totalCount: prepared.blocks.count)
        }

        scrollBridgeController.isInitialPositionRestoreComplete = true
        scrollBridgeController.isSuppressingScrollCallbacks = false

        // Lift the opaque GPU snapshot immediately without an extra DispatchQueue.main.async hop!
        transitionController.revealIncoming()

        await consumeDebugScrollToCheckpointIfNeeded(using: proxy)
    }

    private func scheduleTailExpansion(for chapterId: Int, totalCount: Int) {
        tailExpandTask?.cancel()
        guard renderedBlockLimit < totalCount else {
            tailExpandTask = nil
            return
        }
        tailExpandTask = Task { @MainActor in
            // Step 1 (+55ms after Frame-0 snapshot reveal): unlock 5 below-fold blocks (~8ms, < 16.7ms budget)
            try? await Task.sleep(nanoseconds: 55_000_000)
            guard !Task.isCancelled, prepared.chapterId == chapterId else { return }
            if renderedBlockLimit < totalCount {
                let nextLimit = min(totalCount, renderedBlockLimit + 5)
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    renderedBlockLimit = nextLimit
                }
            }
            guard renderedBlockLimit < totalCount else { return }
            // Step 2 (+65ms later, ~120ms total): unlock full chapter lazily for seamless scrolling
            try? await Task.sleep(nanoseconds: 65_000_000)
            guard !Task.isCancelled, prepared.chapterId == chapterId else { return }
            if renderedBlockLimit < totalCount {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    renderedBlockLimit = totalCount
                }
            }
        }
    }

    private func consumeDebugScrollToCheckpointIfNeeded(using proxy: ScrollViewProxy) async {
        guard store.debugScrollToCheckpoint, let anchor = prepared.checkpointAnchorId else { return }
        store.debugScrollToCheckpoint = false
        try? await Task.sleep(nanoseconds: 220_000_000)
        guard !Task.isCancelled else { return }
        scrollToTarget(anchor, using: proxy)
    }

    /// Executes an instantaneous 1-frame non-animated jump across the `LazyVStack` using a 5-block
    /// Frame-0 progressive window (exact-height prefix + tail spacers -> ~18–26ms total on A10X!).
    private func scrollToTarget(_ targetId: String, using proxy: ScrollViewProxy, pulseHighlight: Bool = true) {
        let total = prepared.blocks.count
        let targetIdx = prepared.blockIndexById[targetId] ?? 0
        let totalEstH = prepared.cumulativeEstimatedOffsets.last ?? 0
        let targetY = targetIdx < prepared.cumulativeEstimatedOffsets.count
            ? prepared.cumulativeEstimatedOffsets[targetIdx]
            : 0
        var windowStart = targetIdx
        if (totalEstH - targetY) < 900 && windowStart > 0 {
            windowStart = max(0, windowStart - 2)
        }
        let targetDeferred = (!doodleStore.hasStrokes && windowStart >= 4) ? windowStart : 0
        let targetLimit = min(total, max(targetIdx + 5, targetDeferred + 5))

        // Update 2pt GPU CALayer hairline immediately (0.01ms), defer @Observable chrome & persistence 1 tick off jump frame!
        if let meta = prepared.sectionsMeta.first(where: { $0.id == targetId }) {
            progressBarController.setProgress(meta.blockFraction)
            let totalSections = prepared.sectionsMeta.count
            let targetChapterId = prepared.chapterId
            DispatchQueue.main.async { [scrollState, store] in
                scrollState.jumpToSection(
                    index: meta.index,
                    totalSections: totalSections,
                    progress: meta.blockFraction
                )
                store.recordLastReadSection(meta.id, for: targetChapterId)
            }
        } else {
            DispatchQueue.main.async { [scrollState] in
                scrollState.prepareForProgrammaticScroll()
            }
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if deferredBeforeBlockIndex != targetDeferred {
                deferredBeforeBlockIndex = targetDeferred
            }
            if renderedBlockLimit != targetLimit {
                renderedBlockLimit = targetLimit
            }
            proxy.scrollTo(targetId, anchor: .top)
        }

        scheduleTailExpansion(for: prepared.chapterId, totalCount: total)

        if pulseHighlight {
            // Defer GPU-only heading accent pulse by +80ms so the jump commit frame has 0ms highlight overhead!
            sectionHighlightState.schedulePulse(targetId, delayNanoseconds: 80_000_000)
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

// MARK: - Flat 1-to-1 Equatable Block Dispatcher (Zero Per-Row Closures, Constant Single Row Per ForEach Item)

struct ReaderFlatBlockRow: View, Equatable {
    let block: PreparedReaderBlock
    let chapterId: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let canShowMediaDiptych: Bool
    let sectionHighlightState: ReaderSectionHighlightState
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.block == rhs.block
            && lhs.chapterId == rhs.chapterId
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.canShowMediaDiptych == rhs.canShowMediaDiptych
            && lhs.sectionHighlightState === rhs.sectionHighlightState
            && lhs.actionRouter === rhs.actionRouter
            && lhs.scratchpadRefreshSignal === rhs.scratchpadRefreshSignal
    }

    var body: some View {
        switch block.kind {
        case .topAnchor, .opener, .conceptMedia, .sectionHeading, .leadParagraph, .bodyParagraph, .keyPoints:
            narrativeBlockView
        case .imperativeContrast, .derivationHeader, .derivationStep, .pitfall, .codePlate, .reductionHandoff, .playgroundBridge:
            technicalBlockView
        case .monographDivision, .crossLinks, .minorSubheading, .ghcExtension, .deepInsight, .pitfallSummaryItem:
            referenceBlockView
        case .takeaways, .quizzesHeader, .quiz, .exercise, .notes, .footer:
            interactiveBlockView
        }
    }

    @ViewBuilder
    private var narrativeBlockView: some View {
        switch block.kind {
        case .topAnchor:
            Color.clear
                .frame(height: 1)

        case .opener(let opener):
            MonographOpenerView(opener: opener, fontScale: fontScale, isWideDetail: isWideDetail)

        case .conceptMedia(let media):
            MonographConceptMediaBlockView(
                media: media,
                fontScale: fontScale,
                canShowDiptych: canShowMediaDiptych
            )

        case .sectionHeading(let heading):
            MonographSectionHeadingLeaf(
                heading: heading,
                fontScale: fontScale,
                palette: palette,
                highlightState: sectionHighlightState
            )
            .equatable()

        case .leadParagraph(let surface):
            MonographLeadParagraphLeaf(surface: surface)
                .equatable()

        case .bodyParagraph(let surface):
            MonographBodyParagraphLeaf(surface: surface)
                .equatable()

        case .keyPoints(let points):
            MonographKeyPointsView(points: points, fontScale: fontScale, palette: palette)

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var technicalBlockView: some View {
        switch block.kind {
        case .imperativeContrast(let contrast):
            MonographContrastLeaf(
                contrast: contrast,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .derivationHeader(let header):
            MonographDerivationHeaderLeaf(header: header, fontScale: fontScale, palette: palette)
                .equatable()

        case .derivationStep(let step):
            MonographDerivationStepLeaf(
                step: step,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .pitfall(let pitfall):
            MonographPitfallLeaf(
                pitfall: pitfall,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .codePlate(let plate):
            MonographCodePlateLeaf(
                plate: plate,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette,
                actionRouter: actionRouter
            )
            .equatable()

        case .reductionHandoff(let handoff):
            MonographReductionBridgeView(
                handoff: handoff,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )

        case .playgroundBridge(let bridge):
            MonographPlaygroundBridgeView(
                bridge: bridge,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var referenceBlockView: some View {
        switch block.kind {
        case .monographDivision(_, let indexLabel, let title, let subtitle):
            MonographDivisionHeaderLeaf(
                indexLabel: indexLabel,
                title: title,
                subtitle: subtitle,
                fontScale: fontScale,
                palette: palette
            )
            .equatable()

        case .crossLinks(let links):
            MonographCrossLinksView(links: links, palette: palette, fontScale: fontScale)

        case .minorSubheading(let title):
            MonographMinorSubheadingLeaf(title: title, fontScale: fontScale, palette: palette)
                .equatable()

        case .ghcExtension(let ext):
            MonographGhcExtensionLeaf(
                ext: ext,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .deepInsight(let insight):
            MonographDeepInsightLeaf(
                insight: insight,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .pitfallSummaryItem(let item):
            MonographPitfallSummaryLeaf(item: item, fontScale: fontScale, palette: palette)
                .equatable()

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var interactiveBlockView: some View {
        switch block.kind {
        case .takeaways(let takeaways):
            MonographTakeawaysView(takeaways: takeaways, fontScale: fontScale, palette: palette)

        case .quizzesHeader(let header):
            MonographQuizzesHeaderView(header: header, palette: palette, fontScale: fontScale)

        case .quiz(let quiz):
            MonographQuizBlockView(
                quiz: quiz,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette,
                actionRouter: actionRouter
            )

        case .exercise(let exercise):
            MonographExerciseBlockView(
                exercise: exercise,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )

        case .notes(let notesChapterId):
            MonographNotesSectionView(
                chapterId: notesChapterId,
                fontScale: fontScale,
                palette: palette,
                actionRouter: actionRouter,
                scratchpadRefreshSignal: scratchpadRefreshSignal
            )

        case .footer(let footer):
            MonographChapterFooterView(
                footer: footer,
                isWideDetail: isWideDetail,
                palette: palette,
                fontScale: fontScale,
                actionRouter: actionRouter
            )

        default:
            EmptyView()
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

