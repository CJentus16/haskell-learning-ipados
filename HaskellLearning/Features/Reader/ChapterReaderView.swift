import QuartzCore
import SwiftUI
import UIKit

// MARK: - Chapter Reader View (120fps Swiss-Japanese Mathematical Monograph)

public struct ChapterReaderView: View {
    private let chapterIdOverride: Int?
    @Binding private var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var studioFontScale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var standaloneChapterId: Int?
    @State private var showLocalScratchpad: Bool = false
    @State private var inspectedSymbol: ReaderSymbolInspectionResult? = nil
    @State private var inspectedSymbolAnchorWindowRect: CGRect = .zero

    // WeChat Read-style inline doodle mode & isolated 120fps imperative bridges
    @State private var isDoodleMode: Bool = false
    @State private var doodleStore = ReaderDoodleStore()
    @State private var inkScrollBridge = ReaderInkScrollBridge()

    // Isolated scroll, landing-highlight, UIKit scroll bridge, GPU transition, action router & scratchpad refresh signal:
    // NEVER observed inside `ChapterReaderView.body` during 120Hz scroll!
    @State private var scrollState = ReaderScrollState()
    @State private var sectionHighlightState = ReaderSectionHighlightState()
    @State private var progressBarController = ReaderProgressBarController()
    @State private var scrollBridgeController = ReaderScrollBridgeController()
    @State private var transitionController = ReaderChapterTransitionController()
    @State private var blockActionRouter = ReaderBlockActionRouter()
    @State private var scratchpadRefreshSignal = ReaderScratchpadRefreshSignal()
    @State private var displayContentBox = ReaderDisplayContentBox()
    @State private var frameZeroBox = ReaderFrameZeroWindowBox()

    // Quantized viewport metrics (rounded to 20pt buckets so zero layout churn)
    @State private var quantizedViewportWidth: CGFloat = 960

    // Pre-rendered off-main-thread chapter blocks, progressive Frame-0 window bounds, calm prewarm & delayed cold-loader guard
    @State private var preparedContent: PreparedChapterContent? = nil
    @State private var deferredBeforeBlockIndex: Int = 0
    @State private var renderedBlockLimit: Int = Int.max
    @State private var prewarmTask: Task<Void, Never>? = nil
    @State private var coldLoaderDelayTask: Task<Void, Never>? = nil
    @State private var showDelayedColdLoader: Bool = false

    public init(
        chapterIdOverride: Int? = nil,
        scrollTargetSectionId: Binding<String?> = .constant(nil)
    ) {
        self.chapterIdOverride = chapterIdOverride
        self._scrollTargetSectionId = scrollTargetSectionId
        self._standaloneChapterId = State(initialValue: chapterIdOverride)
    }

    public init(selectedSectionId: Binding<String?>) {
        self.init(chapterIdOverride: nil, scrollTargetSectionId: selectedSectionId)
    }

    private var effectiveChapterId: Int {
        standaloneChapterId ?? chapterIdOverride ?? store.activeChapterId
    }

    private var activeChapter: Chapter? {
        repository.chapter(id: effectiveChapterId)
    }

    private var preparationKey: PreparedChapterCacheKey {
        PreparedChapterCacheKey(
            chapterId: effectiveChapterId,
            isHighContrast: palette.isHighContrast,
            fontScale: studioFontScale,
            dynamicTypeBucket: ReaderFontScale.dynamicTypeBucket(for: dynamicTypeSize)
        )
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var isWideDetail: Bool {
        quantizedViewportWidth >= 740
    }

    private var canShowMediaDiptych: Bool {
        quantizedViewportWidth >= 780
    }

    private var proseMaxWidth: CGFloat {
        EditorialMetrics.adaptiveReadingWidth(for: quantizedViewportWidth)
    }

    private var breakoutMaxWidth: CGFloat {
        min(proseMaxWidth + 116, EditorialMetrics.breakoutMaxWidth)
    }

    public var body: some View {
        let activePrepared = resolvedPreparedContent

        ZStack(alignment: .top) {
            // Opaque paper canvas backing ensures 0.24s GPU chapter transitions never alpha-blend over the shell backdrop on A10X
            palette.canvas.ignoresSafeArea()

            readerStageContent(activePrepared: activePrepared)

            // Pure-UIKit GPU snapshot overlay for locked-120fps chapter cross-dissolve & subtle directional drift
            ReaderChapterTransitionOverlay(controller: transitionController)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // Delayed cold-build loader: ONLY appears if a rare uncached chapter build genuinely exceeds 140ms
            if showDelayedColdLoader {
                EditorialLottieLoadingView(
                    chapterNumber: activeChapter?.formattedNumber ?? String(format: "%02d", effectiveChapterId),
                    subtitle: activeChapter?.title
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.opacity(0.94).ignoresSafeArea())
                .transition(.opacity)
            }

            topProgressBarVeil
            bottomFloatingControl(activePrepared: activePrepared)
            symbolInspectorOverlay
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            (proxy.size.width / 20.0).rounded() * 20.0
        } action: { width in
            if width > 0 && abs(quantizedViewportWidth - width) >= 20 {
                quantizedViewportWidth = width
            }
        }
        .toolbar {
            ReaderDoodleToolbarContent(
                isStandalone: chapterIdOverride != nil,
                hasActiveChapter: activeChapter != nil,
                isDoodleMode: isDoodleMode,
                doodleStore: doodleStore,
                onToggleDoodle: { toggleDoodleMode() }
            )
        }
        .sheet(isPresented: $showLocalScratchpad) {
            PencilScratchpadView(chapterId: effectiveChapterId)
                .presentationDetents([.large])
        }
        .task(id: preparationKey) {
            await prepareChapterContent(for: preparationKey)
        }
        .onChange(of: preparationKey) { _, newKey in
            syncWarmFrameZeroStateIfNeeded(for: newKey)
        }
        .onAppear {
            handleReaderAppear()
        }
        .onDisappear {
            handleReaderDisappear()
        }
        .background {
            lifecycleGuards
        }
        .onChange(of: quantizedViewportWidth) { _, _ in
            dismissSymbolInspector()
        }
        .onChange(of: studioFontScale) { _, _ in
            dismissSymbolInspector()
        }
        .onChange(of: effectiveChapterId) { _, _ in
            handleChapterChangeCleanup()
        }
        .onChange(of: showLocalScratchpad) { _, isPresented in
            if !isPresented {
                scratchpadRefreshSignal.refreshNonce &+= 1
            }
        }
    }

    @ViewBuilder
    private func readerStageContent(activePrepared: PreparedChapterContent?) -> some View {
        if let prepared = activePrepared {
            let usesFrameZeroWindow = (frameZeroBox.chapterId == prepared.chapterId && preparedContent?.chapterId != prepared.chapterId)
            let deferredBeforeBinding = Binding<Int>(
                get: { usesFrameZeroWindow ? frameZeroBox.windowStart : deferredBeforeBlockIndex },
                set: { newValue in
                    frameZeroBox.windowStart = newValue
                    deferredBeforeBlockIndex = newValue
                }
            )
            let renderedLimitBinding = Binding<Int>(
                get: { usesFrameZeroWindow ? frameZeroBox.windowEnd : renderedBlockLimit },
                set: { newValue in
                    frameZeroBox.windowEnd = newValue
                    renderedBlockLimit = newValue
                }
            )
            // Persistent SINGLE ReaderScrollCanvasView (zero `.id(prepared.chapterId)` UIScrollView teardown!)
            ReaderScrollCanvasView(
                prepared: prepared,
                palette: palette,
                fontScale: studioFontScale,
                proseMaxWidth: proseMaxWidth,
                breakoutMaxWidth: breakoutMaxWidth,
                isRegularWidth: isRegularWidth,
                isWideDetail: isWideDetail,
                canShowMediaDiptych: canShowMediaDiptych,
                isStandalone: chapterIdOverride != nil,
                isDoodleMode: isDoodleMode,
                doodleStore: doodleStore,
                inkScrollBridge: inkScrollBridge,
                scrollState: scrollState,
                sectionHighlightState: sectionHighlightState,
                progressBarController: progressBarController,
                scrollBridgeController: scrollBridgeController,
                transitionController: transitionController,
                actionRouter: blockActionRouter,
                scratchpadRefreshSignal: scratchpadRefreshSignal,
                deferredBeforeBlockIndex: deferredBeforeBinding,
                renderedBlockLimit: renderedLimitBinding,
                scrollTargetSectionId: $scrollTargetSectionId
            )
        } else if !repository.isCoreLoaded || activeChapter != nil {
            EditorialLottieLoadingView(
                chapterNumber: activeChapter?.formattedNumber ?? String(format: "%02d", effectiveChapterId),
                subtitle: activeChapter?.title
            )
        } else {
            VStack(spacing: 14) {
                Image(systemName: "book.closed")
                    .font(.largeTitle)
                    .foregroundStyle(palette.mutedInk)
                Text("未找到第 \(effectiveChapterId) 章内容")
                    .font(EditorialFonts.scaledHeading(studioFontScale))
                    .foregroundStyle(palette.ink)
                Button("返回第 01 章") {
                    navigateToChapter(1)
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // Opaque top backing + opaque 2pt pure-UIKit CALayer progress hairline.
    // On iPadOS < 26, omits the 14pt full-width alpha-blended LinearGradient veil over scrolling prose
    // (replaces with a crisp 0.5pt hairline) to preserve locked 120fps on A10X GPUs.
    private var topProgressBarVeil: some View {
        VStack(spacing: 0) {
            ReaderProgressHairlineView(
                controller: progressBarController,
                canvasUIColor: UIColor(palette.canvas),
                trackUIColor: UIColor(palette.hairline),
                fillUIColor: UIColor(palette.accent)
            )
            .background(palette.canvas, ignoresSafeAreaEdges: .top)

            if #available(iOS 26.0, *) {
                LinearGradient(
                    colors: [palette.canvas, palette.canvas.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 14)
            } else {
                Rectangle()
                    .fill(palette.hairline.opacity(0.45))
                    .frame(height: 0.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // Bottom Floating Control: WeChat Read Doodle Dock when active, otherwise trailing-docked Folio Pill
    @ViewBuilder
    private func bottomFloatingControl(activePrepared: PreparedChapterContent?) -> some View {
        if isDoodleMode {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ReaderDoodleFloatingDock(
                    doodleStore: doodleStore,
                    chapterNumber: activePrepared?.formattedNumber
                        ?? activeChapter?.formattedNumber
                        ?? String(format: "%02d", effectiveChapterId),
                    onDone: { exitDoodleMode() }
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let prepared = activePrepared, !prepared.sectionsMeta.isEmpty {
            AppleBooksReadingFolioPill(
                prepared: prepared,
                scrollState: scrollState,
                doodleStore: doodleStore,
                fontScale: studioFontScale,
                onJumpToAnchor: { anchorId, sectionIdx in
                    if let sectionIdx {
                        scrollState.jumpToSection(index: sectionIdx, totalSections: prepared.sectionsMeta.count)
                    }
                    triggerScrollToAnchor(anchorId, chapterId: prepared.chapterId)
                },
                onJumpToChapterAnchor: { targetChapterId, anchorId in
                    navigateToChapter(targetChapterId, anchorId: anchorId)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }

    // Anchored Tap-to-Inspect Symbol Inspector Card (positioned below/above tapped code line with caret)
    @ViewBuilder
    private var symbolInspectorOverlay: some View {
        if let inspected = inspectedSymbol, !isDoodleMode {
            ReaderAnchoredSymbolInspectorOverlay(
                result: inspected,
                anchorWindowRect: inspectedSymbolAnchorWindowRect,
                fontScale: studioFontScale,
                onDismiss: { dismissSymbolInspector() },
                onOpenHackageCurated: { curatedId in
                    dismissSymbolInspectorImmediateForModeJump()
                    performAtomicExternalJump {
                        store.jumpToHackageCurated(id: curatedId)
                    }
                },
                onOpenHackageIndexSignature: { indexSig in
                    dismissSymbolInspectorImmediateForModeJump()
                    performAtomicExternalJump {
                        store.jumpToHackageIndexSignature(indexSig)
                    }
                },
                onOpenHackageQuery: { query in
                    dismissSymbolInspectorImmediateForModeJump()
                    performAtomicExternalJump {
                        store.jumpToHackage(query: query)
                    }
                },
                onOpenTypeclass: { typeclassId in
                    dismissSymbolInspectorImmediateForModeJump()
                    performAtomicExternalJump {
                        store.jumpToTypeclass(typeclassId)
                    }
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .zIndex(25)
        }
    }

    @ViewBuilder
    private var lifecycleGuards: some View {
        if chapterIdOverride == nil {
            WorkspaceActiveModeGuard(owningMode: .reader) {
                transitionController.cancelImmediate()
                scrollBridgeController.isSuppressingScrollCallbacks = false
                if inspectedSymbol != nil {
                    dismissSymbolInspectorImmediateForModeJump()
                }
                if isDoodleMode {
                    exitDoodleMode()
                }
            }
        }
        if inspectedSymbol != nil {
            ReaderSymbolInspectorScrollGuard {
                dismissSymbolInspector()
            }
        }
    }

    private func handleReaderAppear() {
        syncActionRouter()
        doodleStore.load(chapterId: effectiveChapterId, deferred: true)
        ReaderTypeMetadataPrewarmer.prewarmOnce()
        MonographCodeSurfacePool.shared.scheduleGentlePrewarm()
        MonographProseSurfacePool.shared.scheduleGentlePrewarm()
        // Pre-decode our custom Lottie loader asset off-main-thread so rare slow cold switches render cleanly
        if LottieCache.shared.cachedAnimation(named: "chapter_loading_lambda") == nil {
            Task.detached(priority: .utility) {
                _ = LottieCache.shared.animation(named: "chapter_loading_lambda")
            }
        }
    }

    private func handleReaderDisappear() {
        prewarmTask?.cancel()
        prewarmTask = nil
        coldLoaderDelayTask?.cancel()
        coldLoaderDelayTask = nil
        showDelayedColdLoader = false
        transitionController.cancelImmediate()
        scrollBridgeController.isSuppressingScrollCallbacks = false
        if chapterIdOverride == nil && store.isReaderActivelyScrolling {
            store.isReaderActivelyScrolling = false
        }
        if inspectedSymbol != nil {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
        }
        doodleStore.cancelPendingWork()
        sectionHighlightState.reset()
    }

    private func handleChapterChangeCleanup() {
        prewarmTask?.cancel()
        syncActionRouter()
        if inspectedSymbol != nil {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
        }
        if isDoodleMode {
            exitDoodleMode()
        }
    }

    /// Resolves rendered chapter content in strictly ONE pass for warm cache hits (both same-chapter
    /// typography updates AND warm cross-chapter switches — zero `.task(id:)` extra turn!).
    /// - Warm cross-chapter hits capture the outgoing GPU snapshot and compute the 5-block Frame-0 window
    ///   synchronously on Frame 0 (strictly non-`@Observable` controller/box writes inside `body`).
    /// - Cold cache misses keep returning the outgoing chapter until `prepareChapterContent` finishes off-main-thread.
    private var resolvedPreparedContent: PreparedChapterContent? {
        if let preparedContent, preparedContent.key == preparationKey {
            displayContentBox.lastDisplayed = preparedContent
            return preparedContent
        }
        let currentDisplayed = displayContentBox.lastDisplayed ?? preparedContent
        if let cached = ReaderChapterPreparationCache.shared.get(preparationKey) {
            if let oldChapterId = currentDisplayed?.chapterId, oldChapterId != cached.chapterId {
                let direction: CGFloat = cached.chapterId >= oldChapterId ? 1.0 : -1.0
                let landingAnchor = pendingLandingAnchor(for: cached)
                let window = frameZeroWindow(for: cached, landingAnchor: landingAnchor)

                frameZeroBox.chapterId = cached.chapterId
                frameZeroBox.windowStart = window.start
                frameZeroBox.windowEnd = window.end

                scrollBridgeController.isSuppressingScrollCallbacks = true
                scrollBridgeController.isInitialPositionRestoreComplete = false
                scrollBridgeController.resetTrackingBuckets()
                transitionController.captureOutgoingSnapshot(
                    from: scrollBridgeController.currentScrollView,
                    direction: direction,
                    reduceMotion: reduceMotion,
                    onFailsafeComplete: { [weak scrollBridgeController] in
                        scrollBridgeController?.isSuppressingScrollCallbacks = false
                        scrollBridgeController?.isInitialPositionRestoreComplete = true
                    }
                )
                progressBarController.setProgress(0)
            }
            displayContentBox.lastDisplayed = cached
            return cached
        }
        return currentDisplayed
    }

    private func syncWarmFrameZeroStateIfNeeded(for key: PreparedChapterCacheKey) {
        guard let displayed = displayContentBox.lastDisplayed,
              displayed.key == key,
              preparedContent?.key != key else {
            return
        }
        let isCrossChapter = (preparedContent != nil && preparedContent?.chapterId != displayed.chapterId)
        if isCrossChapter {
            scrollState.reset()
            inkScrollBridge.reset()
            sectionHighlightState.reset()
            doodleStore.load(chapterId: displayed.chapterId, deferred: !isDoodleMode)
        }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if frameZeroBox.chapterId == displayed.chapterId {
                deferredBeforeBlockIndex = frameZeroBox.windowStart
                renderedBlockLimit = frameZeroBox.windowEnd
            }
            preparedContent = displayed
        }
    }

    // MARK: - Off-Main-Thread Chapter Preparation (LRU-48 Theme-Invariant Cache + Multi-Scale & Full-Book Prewarm)

    private func makeSnapshot(
        for chapter: Chapter,
        isHighContrast: Bool,
        fontScale targetScale: ReaderFontScale,
        dynamicTypeSize targetDynamicTypeSize: DynamicTypeSize
    ) -> PreparedChapterBuilder.Snapshot {
        let knowledge = repository.knowledge(forChapter: chapter.id)
        let prevChapter = repository.chapter(id: chapter.id - 1).map { ($0.id, $0.formattedNumber, $0.title) }
        let nextChapter = repository.chapter(id: chapter.id + 1).map { ($0.id, $0.formattedNumber, $0.title) }

        var neededReductionIds = Set<String>()
        for section in chapter.sections {
            if let rid = section.embedReduction {
                neededReductionIds.insert(rid)
            }
        }
        if let knowledge {
            for rid in knowledge.relatedReductionIds {
                neededReductionIds.insert(rid)
            }
        }

        var reductionsById: [String: ReductionScenario] = [:]
        reductionsById.reserveCapacity(neededReductionIds.count)
        for rid in neededReductionIds {
            if let scenario = repository.reductionScenario(id: rid) {
                reductionsById[rid] = scenario
            }
        }

        let hackageItems = repository.hackageSignatures(for: chapter.hackageRefs)
        let conceptMediaItems: [PreparedConceptMediaItem] = repository
            .chapterConceptAnimations(forChapter: chapter.id)
            .filter { $0.isVideo && !$0.isMastheadOrChromeAsset && $0.resourceName != "lambda_masthead_pulse" }
            .map { item in
                PreparedConceptMediaItem(
                    id: item.id,
                    item: item,
                    mediaURL: repository.mediaURL(forResource: item.resourceName)
                )
            }

        return PreparedChapterBuilder.Snapshot(
            chapter: chapter,
            knowledge: knowledge,
            conceptMediaItems: conceptMediaItems,
            previousChapter: prevChapter,
            nextChapter: nextChapter,
            reductionsById: reductionsById,
            hackageItems: hackageItems,
            isHighContrast: isHighContrast,
            fontScale: targetScale,
            dynamicTypeSize: targetDynamicTypeSize
        )
    }

    private func prepareChapterContent(for key: PreparedChapterCacheKey) async {
        coldLoaderDelayTask?.cancel()
        coldLoaderDelayTask = nil
        if showDelayedColdLoader {
            showDelayedColdLoader = false
        }

        if let hit = ReaderChapterPreparationCache.shared.get(key) {
            // If `resolvedPreparedContent` ALREADY rendered this exact warm key synchronously on Frame 1
            // (e.g. same-chapter font scale or high-contrast switch), skip `@State preparedContent` mutation
            // to guarantee strictly 1 layout pass instead of a double relayout!
            if displayContentBox.lastDisplayed?.key != hit.key {
                commitPreparedContent(hit, skipOutgoingSnapshot: false)
            }
            scheduleBackgroundPrewarm(
                around: key.chapterId,
                isHighContrast: key.isHighContrast,
                fontScale: key.fontScale
            )
            return
        }

        guard let chapter = repository.chapter(id: key.chapterId) else {
            transitionController.cancelImmediate()
            scrollBridgeController.isSuppressingScrollCallbacks = false
            displayContentBox.lastDisplayed = nil
            preparedContent = nil
            return
        }

        let isCrossChapterColdBuild = (preparedContent != nil && preparedContent?.chapterId != key.chapterId)
        if isCrossChapterColdBuild {
            // Keep outgoing chapter visible; ONLY overlay Lottie spinner if cold build genuinely exceeds 140ms
            coldLoaderDelayTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 140_000_000)
                guard !Task.isCancelled else { return }
                if !showDelayedColdLoader {
                    withAnimation(.easeOut(duration: 0.14)) {
                        showDelayedColdLoader = true
                    }
                }
            }
        }

        let snapshot = makeSnapshot(
            for: chapter,
            isHighContrast: key.isHighContrast,
            fontScale: key.fontScale,
            dynamicTypeSize: dynamicTypeSize
        )
        let built = await Task.detached(priority: .userInitiated) {
            PreparedChapterBuilder.build(from: snapshot)
        }.value

        coldLoaderDelayTask?.cancel()
        coldLoaderDelayTask = nil

        guard !Task.isCancelled else {
            if showDelayedColdLoader {
                showDelayedColdLoader = false
            }
            return
        }

        ReaderChapterPreparationCache.shared.set(built, for: key)
        if preparationKey == key {
            let loaderWasVisible = showDelayedColdLoader
            if loaderWasVisible {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    showDelayedColdLoader = false
                }
            }
            commitPreparedContent(built, skipOutgoingSnapshot: loaderWasVisible)
            scheduleBackgroundPrewarm(
                around: key.chapterId,
                isHighContrast: key.isHighContrast,
                fontScale: key.fontScale
            )
        }
    }

    private func pendingLandingAnchor(for next: PreparedChapterContent) -> String? {
        if chapterIdOverride == nil,
           let req = store.readerScrollRequest,
           req.chapterId == next.chapterId,
           !req.anchorId.isEmpty {
            return req.anchorId
        }
        if let legacy = scrollTargetSectionId ?? (chapterIdOverride == nil ? store.pendingScrollSectionId : nil),
           !legacy.isEmpty {
            return legacy
        }
        if let savedSectionId = store.lastReadSectionId(for: next.chapterId),
           let savedMeta = next.sectionsMeta.first(where: { $0.id == savedSectionId }),
           savedMeta.index > 0 {
            return savedSectionId
        }
        return nil
    }

    /// Computes the exact Frame-0 progressive block window (`[start, end)`) that fills 100% of the iPad
    /// viewport above the fold while bounding initial `LazyVStack` materialization to strictly 5 blocks (`~20–30ms`!).
    private func frameZeroWindow(
        for next: PreparedChapterContent,
        landingAnchor: String?
    ) -> (start: Int, end: Int) {
        let total = next.blocks.count
        guard total > 0 else { return (0, 0) }

        guard let anchor = landingAnchor,
              let targetIdx = next.blockIndexById[anchor] else {
            // Top of chapter: blocks 0..<5 (topAnchor + opener + 3 blocks ~= 960–1150pt > full viewport)
            return (0, min(total, 5))
        }

        let totalEstH = next.cumulativeEstimatedOffsets.last ?? 0
        let targetY = targetIdx < next.cumulativeEstimatedOffsets.count
            ? next.cumulativeEstimatedOffsets[targetIdx]
            : 0
        var windowStart = targetIdx
        if (totalEstH - targetY) < 900 && windowStart > 0 {
            windowStart = max(0, windowStart - 2)
        }
        let start = (!doodleStore.hasStrokes && windowStart >= 4) ? windowStart : 0
        let end = min(total, max(targetIdx + 5, start + 5))
        return (start, end)
    }

    private func commitPreparedContent(_ next: PreparedChapterContent, skipOutgoingSnapshot: Bool) {
        let previousChapterId = (displayContentBox.lastDisplayed ?? preparedContent)?.chapterId

        // Initial cold mount or same-chapter typography/contrast refresh: zero scroll reset, zero chapter transition
        guard let oldId = previousChapterId, oldId != next.chapterId else {
            displayContentBox.lastDisplayed = next
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                preparedContent = next
            }
            return
        }

        // Cross-chapter switch: capture GPU snapshot BEFORE mutating content!
        // NOTE: NEVER call `scrollBridgeController.scrollToTop` synchronously here before SwiftUI commits
        // the new chapter's 5-block Frame-0 window — otherwise UIKit forces immediate full materialization
        // of the outgoing/prefetched `LazyVStack` (~82ms inside `_setContentOffset:`)!
        let direction: CGFloat = next.chapterId >= oldId ? 1.0 : -1.0
        let landingAnchor = pendingLandingAnchor(for: next)
        let window = frameZeroWindow(for: next, landingAnchor: landingAnchor)

        scrollBridgeController.isSuppressingScrollCallbacks = true
        scrollBridgeController.isInitialPositionRestoreComplete = false

        if !skipOutgoingSnapshot {
            transitionController.captureOutgoingSnapshot(
                from: scrollBridgeController.currentScrollView,
                direction: direction,
                reduceMotion: reduceMotion,
                onFailsafeComplete: { [weak scrollBridgeController] in
                    scrollBridgeController?.isSuppressingScrollCallbacks = false
                    scrollBridgeController?.isInitialPositionRestoreComplete = true
                }
            )
        }

        progressBarController.setProgress(0)
        scrollState.reset()
        inkScrollBridge.reset()
        sectionHighlightState.reset()
        scrollBridgeController.resetTrackingBuckets()
        // Zero-cost cached/deferred doodle load (0 synchronous disk I/O and 0 @Observable churn on undoodled chapters!)
        doodleStore.load(chapterId: next.chapterId, deferred: !isDoodleMode)

        displayContentBox.lastDisplayed = next
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            deferredBeforeBlockIndex = window.start
            renderedBlockLimit = window.end
            preparedContent = next
        }
    }

    /// Calmly prewarms:
    /// 1. Active chapter's other 2 `ReaderFontScale` entries (0ms `A-`/`A+` cache hit, zero Wave-2 double relayout)
    /// 2. All remaining 19 chapters in the book for the active `fontScale` (`[current+1, current-1, ...rest]`)
    /// Pauses automatically while `store.isReaderActivelyScrolling` or `store.isAppearancePopoverPresented` is true.
    private func scheduleBackgroundPrewarm(
        around chapterId: Int,
        isHighContrast: Bool,
        fontScale targetScale: ReaderFontScale
    ) {
        prewarmTask?.cancel()

        let allChapterIds = repository.chapters.isEmpty
            ? Array(1...20)
            : repository.chapters.map(\.id)

        // Phase 1: Other 2 font scales for active chapter
        var workQueue: [(chapterId: Int, fontScale: ReaderFontScale)] = []
        workQueue.reserveCapacity(allChapterIds.count + 2)
        for otherScale in ReaderFontScale.allCases where otherScale != targetScale {
            workQueue.append((chapterId: chapterId, fontScale: otherScale))
        }

        // Phase 2: Remaining chapters prioritized by proximity ([+1, -1, +2, -2, ...])
        let remainingIds = allChapterIds
            .filter { $0 != chapterId }
            .sorted { lhs, rhs in
                let dl = abs(lhs - chapterId)
                let dr = abs(rhs - chapterId)
                if dl != dr { return dl < dr }
                return lhs > rhs // prefer +1 before -1
            }
        for id in remainingIds {
            workQueue.append((chapterId: id, fontScale: targetScale))
        }

        prewarmTask = Task(priority: .utility) { @MainActor in
            // Let active chapter & transition settle completely before background prewarm begins
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled else { return }

            for item in workQueue {
                guard !Task.isCancelled else { return }

                // Pause calmly while user is actively scrolling or interacting with Settings
                while store.isReaderActivelyScrolling || store.isAppearancePopoverPresented {
                    try? await Task.sleep(nanoseconds: 160_000_000)
                    guard !Task.isCancelled else { return }
                }

                let itemKey = PreparedChapterCacheKey(
                    chapterId: item.chapterId,
                    isHighContrast: isHighContrast,
                    fontScale: item.fontScale,
                    dynamicTypeBucket: ReaderFontScale.dynamicTypeBucket(for: dynamicTypeSize)
                )
                if ReaderChapterPreparationCache.shared.contains(itemKey) {
                    continue
                }
                guard let targetChapter = repository.chapter(id: item.chapterId) else {
                    continue
                }

                let snapshot = makeSnapshot(
                    for: targetChapter,
                    isHighContrast: isHighContrast,
                    fontScale: item.fontScale,
                    dynamicTypeSize: dynamicTypeSize
                )
                let built = await Task.detached(priority: .utility) {
                    PreparedChapterBuilder.build(from: snapshot)
                }.value

                guard !Task.isCancelled else { return }
                ReaderChapterPreparationCache.shared.set(built, for: itemKey)

                // Yield cleanly between items so main thread & thermal budget stay quiet on A10X
                try? await Task.sleep(nanoseconds: 25_000_000)
            }
        }
    }

    // MARK: - Helpers

    private func syncActionRouter() {
        blockActionRouter.onOpenScratchpad = { chId in
            openScratchpad(for: chId)
        }
        blockActionRouter.onNavigateChapter = { targetId in
            navigateToChapter(targetId)
        }
        blockActionRouter.onScrollToAnchor = { chId, anchorId in
            triggerScrollToAnchor(anchorId, chapterId: chId)
        }
        blockActionRouter.onLookupTypeQuery = { query in
            dismissSymbolInspectorImmediateForModeJump()
            performAtomicExternalJump {
                store.jumpToHackage(query: query)
            }
        }
        blockActionRouter.onInspectCodeSymbol = { rawToken, anchorWindowRect in
            guard !isDoodleMode else { return false }
            guard let result = repository.lookupSymbolForTap(rawToken) else { return false }
            ReaderInteractiveTapGate.markHandled()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                inspectedSymbolAnchorWindowRect = anchorWindowRect
                inspectedSymbol = result
            }
            return true
        }
        blockActionRouter.onScrollStarted = {
            dismissSymbolInspector()
        }
    }

    private func dismissSymbolInspector() {
        guard inspectedSymbol != nil else { return }
        EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
        }
    }

    private func dismissSymbolInspectorImmediateForModeJump() {
        transitionController.cancelImmediate()
        scrollBridgeController.isSuppressingScrollCallbacks = false
        guard inspectedSymbol != nil else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
        }
    }

    private func performAtomicExternalJump(_ action: () -> Void) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            action()
        }
    }

    private func toggleDoodleMode() {
        StudioHaptics.selection()
        if isDoodleMode {
            exitDoodleMode()
        } else {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
            dismissStudioKeyboard()
            doodleStore.load(chapterId: effectiveChapterId)
            doodleStore.isInkHidden = false
            isDoodleMode = true
        }
    }

    private func exitDoodleMode() {
        doodleStore.flushSaveNow()
        isDoodleMode = false
    }

    private func triggerScrollToAnchor(_ anchorId: String, chapterId: Int? = nil) {
        let targetChapterId = chapterId ?? effectiveChapterId
        if chapterIdOverride == nil {
            store.requestReaderScroll(chapterId: targetChapterId, anchorId: anchorId)
        } else {
            if scrollTargetSectionId == anchorId {
                scrollTargetSectionId = nil
                Task { @MainActor in
                    scrollTargetSectionId = anchorId
                }
            } else {
                scrollTargetSectionId = anchorId
            }
        }
    }

    private func openScratchpad(for chapterId: Int) {
        dismissStudioKeyboard()
        if chapterIdOverride != nil {
            showLocalScratchpad = true
        } else {
            store.activeChapterId = chapterId
            store.showScratchpad = true
        }
    }

    private func navigateToChapter(_ targetId: Int, anchorId: String? = nil) {
        let maxChapterId = max(repository.chapters.last?.id ?? 20, 1)
        let clamped = min(max(targetId, 1), maxChapterId)
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if chapterIdOverride != nil {
                standaloneChapterId = clamped
                scrollTargetSectionId = anchorId
            } else if let anchorId, !anchorId.isEmpty {
                store.jumpToSection(chapterId: clamped, sectionId: anchorId)
            } else {
                store.jumpToChapter(clamped)
            }
        }
    }
}

/// Off-main-thread one-shot Swift generic metadata pre-warmer: forces `libswiftCore`'s thread-safe
/// `TypeDecoder::decodeMangledType` cache to resolve all Reader leaf `View.Body` opaque types ONCE
/// right after Reader opens, eliminating 35–65ms first-scroll-in metadata decode spikes on A10X!
private enum ReaderTypeMetadataPrewarmer {
    private final class StateBox: @unchecked Sendable {
        let lock = NSLock()
        var started = false
    }

    private static let state = StateBox()

    static func prewarmOnce() {
        state.lock.lock()
        if state.started {
            state.lock.unlock()
            return
        }
        state.started = true
        state.lock.unlock()

        Task.detached(priority: .userInitiated) {
            let types: [Any.Type] = [
                ReaderFlatBlockRow.Body.self,
                MonographOpenerView.Body.self,
                MonographEpigraphBlockView.Body.self,
                MonographObjectivesIndexView.Body.self,
                MonographConceptMediaBlockView.Body.self,
                MonographSectionHeadingLeaf.Body.self,
                MonographLeadParagraphLeaf.Body.self,
                MonographBodyParagraphLeaf.Body.self,
                MonographProseSurfaceRepresentable.self,
                MonographCodeSurfaceRepresentable.self,
                MonographKeyPointsView.Body.self,
                MonographKeyPointsHighlightPill.Body.self,
                MonographKeyPointRow.Body.self,
                MonographCodePlateLeaf.Body.self,
                MonographContrastLeaf.Body.self,
                MonographContrastPaneLeaf.Body.self,
                MonographDerivationHeaderLeaf.Body.self,
                MonographDerivationStepLeaf.Body.self,
                MonographPitfallLeaf.Body.self,
                MonographPitfallCodeStripLeaf.Body.self,
                MonographReductionBridgeView.Body.self,
                MonographPlaygroundBridgeView.Body.self,
                MonographDivisionHeaderLeaf.Body.self,
                MonographMinorSubheadingLeaf.Body.self,
                MonographCrossLinksView.Body.self,
                ReaderLightweightCrossLinkPill.Body.self,
                ReaderLightweightDisclosureChip.Body.self,
                ReaderLightweightResetButton.Body.self,
                StudioBookmarkButton.Body.self,
                MonographGhcExtensionLeaf.Body.self,
                MonographDeepInsightLeaf.Body.self,
                MonographPitfallSummaryLeaf.Body.self,
                MonographTakeawaysView.Body.self,
                MonographQuizzesHeaderView.Body.self,
                MonographQuizBlockView.Body.self,
                MonographQuizHeaderLeaf.Body.self,
                MonographQuizOptionRow.Body.self,
                MonographQuizHintLeaf.Body.self,
                MonographQuizDebriefLeaf.Body.self,
                MonographExerciseBlockView.Body.self,
                MonographExerciseDisclosuresLeaf.Body.self,
                MonographExercisePracticeLeaf.Body.self,
                ReaderSymbolInspectorCard.Body.self,
                MonographNotesSectionView.Body.self,
                MonographChapterFooterView.Body.self,
                MonographFooterPreviewLeaf.Body.self,
                MonographFooterSpreadCell.Body.self,
                ReaderSegmentedProgressStrip.Body.self,
                EditorialBadge.Body.self,
                HairlineDivider.Body.self
            ]
            // `String(reflecting:)` forces `libswiftCore::TypeDecoder::decodeMangledType` to walk
            // every nested generic `ModifiedContent`/`TupleView` argument off-main-thread!
            var acc = 0
            for t in types {
                acc &+= String(reflecting: t).utf8.count
            }
            if acc == Int.min {
                print(acc)
            }
        }
    }
}

// MARK: - Isolated Active-Mode Leaves (Zero Root-Body Re-Evaluation on Tab Switch)

/// Dedicated `ToolbarContent` leaf so `ChapterReaderView.body` never observes `store.activeMode` or `doodleStore.hasStrokes`.
/// `RootShellView` permanently mounts `StudioAppearanceButton()` across all 5 modes; Reader supplies only the `涂鸦` button.
private struct ReaderDoodleToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    let isStandalone: Bool
    let hasActiveChapter: Bool
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let onToggleDoodle: () -> Void

    private var isToolbarActive: Bool {
        (isStandalone || store.activeMode == .reader) && hasActiveChapter
    }

    var body: some ToolbarContent {
        if isToolbarActive {
            if #available(iOS 26.0, *) {
                if isDoodleMode {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: onToggleDoodle) {
                            HStack(spacing: 4) {
                                Image(systemName: "pencil.tip")
                                    .font(.caption.weight(.bold))
                                    .accessibilityHidden(true)
                                Text("完成")
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentForeground)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("退出涂鸦")
                        .accessibilityHint("保存涂鸦并返回正常精读")
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: onToggleDoodle) {
                            Image(systemName: "pencil.tip")
                                .font(.body.weight(.medium))
                                .foregroundStyle(doodleStore.hasStrokes ? palette.accent : palette.ink)
                        }
                        .hoverEffect(.highlight)
                        .accessibilityLabel("涂鸦")
                        .accessibilityValue(doodleStore.hasStrokes ? "已有 \(doodleStore.strokeCount) 笔涂鸦" : "未涂鸦")
                        .accessibilityHint("直接在精读正文上手写或荧光笔涂鸦")
                    }
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onToggleDoodle) {
                        if isDoodleMode {
                            HStack(spacing: 4) {
                                Image(systemName: "pencil.tip")
                                    .font(.caption.weight(.bold))
                                    .accessibilityHidden(true)
                                Text("完成")
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentForeground)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(palette.accent, in: Capsule())
                            .fixedSize(horizontal: true, vertical: false)
                        } else {
                            Image(systemName: "pencil.tip")
                                .font(.body.weight(.medium))
                                .foregroundStyle(doodleStore.hasStrokes ? palette.accent : palette.ink)
                        }
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isDoodleMode ? "退出涂鸦" : "涂鸦")
                    .accessibilityValue(doodleStore.hasStrokes ? "已有 \(doodleStore.strokeCount) 笔涂鸦" : "未涂鸦")
                    .accessibilityHint(isDoodleMode ? "保存涂鸦并返回正常精读" : "直接在精读正文上手写或荧光笔涂鸦")
                }
            }
        }
    }
}

/// Non-`@Observable` Frame-0 window state box so synchronous warm cross-chapter cache hits in
/// `ChapterReaderView.body` bound initial `LazyVStack` materialization to strictly 5 blocks without
/// triggering "Modifying state during view update" warnings.
@MainActor
private final class ReaderFrameZeroWindowBox {
    var chapterId: Int? = nil
    var windowStart: Int = 0
    var windowEnd: Int = Int.max
}

/// Mounted only while the Anchored Symbol Inspector is visible; dismisses it the instant Reader scrolling begins
/// without registering an `@Observable` scroll dependency on `ChapterReaderView.body` during normal 120fps reading.
private struct ReaderSymbolInspectorScrollGuard: View {
    @Environment(AppStateStore.self) private var store
    let onScrollStarted: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.isReaderActivelyScrolling) { _, isScrolling in
                if isScrolling {
                    onScrollStarted()
                }
            }
    }
}
