import QuartzCore
import SwiftUI
import UIKit

// MARK: - Hosted SwiftUI Cell (Strictly for 9 Interactive/Media Block Kinds, 9 Separate Reuse IDs)

enum ReaderHostedCellReuseId: String, CaseIterable {
    case opener = "hosted.opener"
    case media = "hosted.media"
    case crossLinks = "hosted.crossLinks"
    case takeaways = "hosted.takeaways"
    case quizzesHeader = "hosted.quizzesHeader"
    case quiz = "hosted.quiz"
    case exercise = "hosted.exercise"
    case notes = "hosted.notes"
    case footer = "hosted.footer"

    static func reuseId(for kind: PreparedReaderBlockKind) -> ReaderHostedCellReuseId? {
        switch kind {
        case .opener: return .opener
        case .conceptMedia: return .media
        case .crossLinks: return .crossLinks
        case .takeaways: return .takeaways
        case .quizzesHeader: return .quizzesHeader
        case .quiz: return .quiz
        case .exercise: return .exercise
        case .notes: return .notes
        case .footer: return .footer
        default: return nil
        }
    }
}

/// Recycled `UICollectionViewCell` wrapping `UIHostingConfiguration` strictly for interactive/media blocks.
/// - `preferredLayoutAttributesFitting` returns unchanged attributes in O(1) (zero self-sizing recursion!)
/// - Clears `contentConfiguration = nil` on `.conceptMedia` reuse / `didEndDisplaying` so `AVPlayer` tears down cleanly!
final class ReaderHostedBlockCell: UICollectionViewCell {
    var hostedKind: ReaderHostedCellReuseId?
    var hostedBlockId: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        clipsToBounds = true
        contentView.clipsToBounds = true
        shouldGroupAccessibilityChildren = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func preferredLayoutAttributesFitting(
        _ layoutAttributes: UICollectionViewLayoutAttributes
    ) -> UICollectionViewLayoutAttributes {
        layoutAttributes
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        if hostedKind == .media {
            contentConfiguration = nil
        }
        hostedBlockId = nil
    }

    func tearDownMediaIfNeeded() {
        if hostedKind == .media {
            contentConfiguration = nil
        }
    }
}

// MARK: - Custom Persistent UICollectionView Subclass (Per-Window Tap Router Registration)

final class ReaderMonographCollectionView: UICollectionView {
    weak var actionRouter: ReaderBlockActionRouter?
    var onBoundsWidthChanged: ((CGFloat) -> Void)?
    private var registeredWindowId: ObjectIdentifier?
    private var lastNotifiedBoundsWidth: CGFloat = 0

    override func layoutSubviews() {
        if bounds.width > 120 && abs(bounds.width - lastNotifiedBoundsWidth) > 0.5 {
            lastNotifiedBoundsWidth = bounds.width
            onBoundsWidthChanged?(bounds.width)
        }
        super.layoutSubviews()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        syncWindowTapRouterRegistration()
    }

    func syncWindowTapRouterRegistration() {
        guard let router = actionRouter else { return }
        if let activeWindow = window {
            let winId = ObjectIdentifier(activeWindow)
            if registeredWindowId != winId {
                if let oldId = registeredWindowId {
                    ReaderCodeSymbolTapRegistry.shared.unregister(router: router, for: oldId)
                }
                ReaderCodeSymbolTapRegistry.shared.register(router: router, for: activeWindow)
                registeredWindowId = winId
            }
        } else if let oldId = registeredWindowId {
            ReaderCodeSymbolTapRegistry.shared.unregister(router: router, for: oldId)
            registeredWindowId = nil
        }
    }

    func unregisterWindowTapRouter() {
        if let oldId = registeredWindowId, let router = actionRouter {
            ReaderCodeSymbolTapRegistry.shared.unregister(router: router, for: oldId)
        }
        registeredWindowId = nil
    }
}

// MARK: - Imperative Collection Controller (O(1) Deep Jumps, Pulse, & Highlight Sync)

@MainActor
final class ReaderMonographCollectionController {
    weak var coordinator: ReaderMonographCollectionViewRepresentable.Coordinator?

    func scrollToAnchor(_ anchorId: String, pulseHighlight: Bool) {
        coordinator?.scrollToAnchor(anchorId, pulseHighlight: pulseHighlight)
    }

    func scrollToTop(animated: Bool = false) {
        coordinator?.scrollToTop(animated: animated)
    }

    func pulseSectionHeading(_ sectionId: String) {
        coordinator?.pulseSectionHeading(sectionId)
    }

    func syncVisibleKeyPointsHighlights() {
        coordinator?.syncVisibleKeyPointsHighlights()
    }

    func prewarmActiveChapterSurfaces() {
        coordinator?.triggerExactPrewarmForActiveChapter()
    }
}

// MARK: - Single Persistent UIViewRepresentable Monograph Engine

struct ReaderMonographCollectionViewRepresentable: UIViewRepresentable {
    let prepared: PreparedChapterContent
    let store: AppStateStore
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let proseMaxWidth: CGFloat
    let breakoutMaxWidth: CGFloat
    let isRegularWidth: Bool
    let isWideDetail: Bool
    let canShowMediaDiptych: Bool
    let isStandalone: Bool
    let isDoodleMode: Bool
    let reduceMotion: Bool
    let highlightSignature: Int
    let inkScrollBridge: ReaderInkScrollBridge
    let scrollState: ReaderScrollState
    let sectionHighlightState: ReaderSectionHighlightState
    let progressBarController: ReaderProgressBarController
    let scrollBridgeController: ReaderScrollBridgeController
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal
    let collectionController: ReaderMonographCollectionController

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ReaderMonographCollectionView {
        let layout = ReaderMonographLayout()
        let cv = ReaderMonographCollectionView(frame: .zero, collectionViewLayout: layout)
        cv.selfSizingInvalidation = .disabled
        cv.isOpaque = true
        cv.backgroundColor = UIColor(palette.canvas)
        cv.alwaysBounceVertical = true
        cv.showsVerticalScrollIndicator = true
        cv.showsHorizontalScrollIndicator = false
        cv.keyboardDismissMode = .interactive
        cv.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: 16, right: 0)
        cv.isPrefetchingEnabled = true
        cv.actionRouter = actionRouter

        // Register all 16 Pure-UIKit cell classes
        cv.register(ReaderSpacerCell.self, forCellWithReuseIdentifier: ReaderSpacerCell.reuseId)
        cv.register(ReaderProseCell.self, forCellWithReuseIdentifier: ReaderProseCell.reuseId)
        cv.register(ReaderSectionHeadingCell.self, forCellWithReuseIdentifier: ReaderSectionHeadingCell.reuseId)
        cv.register(ReaderCodePlateCell.self, forCellWithReuseIdentifier: ReaderCodePlateCell.reuseId)
        cv.register(ReaderContrastCell.self, forCellWithReuseIdentifier: ReaderContrastCell.reuseId)
        cv.register(ReaderDerivationHeaderCell.self, forCellWithReuseIdentifier: ReaderDerivationHeaderCell.reuseId)
        cv.register(ReaderDerivationStepCell.self, forCellWithReuseIdentifier: ReaderDerivationStepCell.reuseId)
        cv.register(ReaderPitfallCell.self, forCellWithReuseIdentifier: ReaderPitfallCell.reuseId)
        cv.register(ReaderKeyPointsCell.self, forCellWithReuseIdentifier: ReaderKeyPointsCell.reuseId)
        cv.register(ReaderDivisionHeaderCell.self, forCellWithReuseIdentifier: ReaderDivisionHeaderCell.reuseId)
        cv.register(ReaderMinorSubheadingCell.self, forCellWithReuseIdentifier: ReaderMinorSubheadingCell.reuseId)
        cv.register(ReaderGhcExtensionCell.self, forCellWithReuseIdentifier: ReaderGhcExtensionCell.reuseId)
        cv.register(ReaderDeepInsightCell.self, forCellWithReuseIdentifier: ReaderDeepInsightCell.reuseId)
        cv.register(ReaderPitfallSummaryCell.self, forCellWithReuseIdentifier: ReaderPitfallSummaryCell.reuseId)
        cv.register(ReaderReductionBridgeCell.self, forCellWithReuseIdentifier: ReaderReductionBridgeCell.reuseId)
        cv.register(ReaderPlaygroundBridgeCell.self, forCellWithReuseIdentifier: ReaderPlaygroundBridgeCell.reuseId)

        // Register 9 separate reuse IDs for interactive/media hosted SwiftUI cells
        for hostedId in ReaderHostedCellReuseId.allCases {
            cv.register(ReaderHostedBlockCell.self, forCellWithReuseIdentifier: hostedId.rawValue)
        }

        let coordinator = context.coordinator
        coordinator.attach(to: cv, layout: layout)
        collectionController.coordinator = coordinator

        cv.dataSource = coordinator
        cv.delegate = coordinator
        cv.prefetchDataSource = coordinator

        coordinator.applyUpdate(from: self, isInitialMount: true)
        return cv
    }

    func updateUIView(_ uiView: ReaderMonographCollectionView, context: Context) {
        uiView.actionRouter = actionRouter
        uiView.syncWindowTapRouterRegistration()
        collectionController.coordinator = context.coordinator
        context.coordinator.applyUpdate(from: self, isInitialMount: false)
    }

    static func dismantleUIView(_ uiView: ReaderMonographCollectionView, coordinator: Coordinator) {
        coordinator.detach()
        uiView.unregisterWindowTapRouter()
    }

    // MARK: - Coordinator (DataSource + Prefetching + Direct UIScrollViewDelegate + Non-Blocking Chrome Tap)

    @MainActor
    final class Coordinator: NSObject,
        UICollectionViewDataSource,
        UICollectionViewDelegate,
        UICollectionViewDataSourcePrefetching,
        UIGestureRecognizerDelegate
    {
        private var parent: ReaderMonographCollectionViewRepresentable
        private weak var collectionView: ReaderMonographCollectionView?
        private weak var layout: ReaderMonographLayout?

        private var activePrepared: PreparedChapterContent
        private var currentEnv: ReaderLayoutEnvironment
        private let expansionState = ReaderMonographExpansionState()
        private var hostedHeightOverrides: [String: CGFloat] = [:]
        private var measuredHostedBlockIds: Set<String> = []
        private var queuedHostedHeightUpdates: [String: CGFloat] = [:]
        private var isHostedHeightFlushScheduled: Bool = false
        private var pendingHostedHeightUpdates: [String: CGFloat] = [:]
        private var lastHighlightSignature: Int = 0
        private var lastPaletteSignature: (isDark: Bool, isHighContrast: Bool)?
        private var lastAppliedBoundsWidth: CGFloat = 0
        private var lastPrewarmedKey: String = ""
        private var isReconfigureVisibleScheduled: Bool = false
        #if DEBUG
        private var didTriggerDebugExpandGoals: Bool = false
        #endif

        // Non-blocking tap-to-toggle chrome recognizer
        private var chromeTapRecognizer: UITapGestureRecognizer?

        // Direct UIScrollViewDelegate state (ZERO KVO, ZERO @Observable writes at 120Hz!)
        private var lastTrackedOffsetY: CGFloat = 0
        private var hasRecordedInitialOffset: Bool = false
        private var accumulatedDeltaY: CGFloat = 0
        private var latestProgress: Double = 0
        private var latestSectionIndex: Int = 0
        private var desiredChromeVisible: Bool = true
        private var isChromeSyncEnqueued: Bool = false
        private var lastActiveScrollOffsetY: CGFloat = 0
        private var lastScrollEventTimestamp: CFTimeInterval = 0
        private var isLocallyScrolling: Bool = false
        private var isIdleCheckScheduled: Bool = false
        private var pendingSectionPulseId: String?

        init(parent: ReaderMonographCollectionViewRepresentable) {
            self.parent = parent
            self.activePrepared = parent.prepared
            self.lastHighlightSignature = parent.highlightSignature
            let initialW = max(320, parent.proseMaxWidth + (parent.isRegularWidth ? 88 : 40))
            self.currentEnv = ReaderLayoutEnvironment(
                viewportWidth: initialW,
                proseMaxWidth: parent.proseMaxWidth,
                breakoutMaxWidth: parent.breakoutMaxWidth,
                isRegularWidth: parent.isRegularWidth,
                isWideDetail: parent.isWideDetail,
                fontScale: parent.fontScale,
                isHighContrast: parent.palette.isHighContrast
            )
            super.init()
        }

        func attach(to cv: ReaderMonographCollectionView, layout: ReaderMonographLayout) {
            self.collectionView = cv
            self.layout = layout

            cv.onBoundsWidthChanged = { [weak self] liveWidth in
                self?.syncLiveBoundsWidthIfNeeded(liveWidth, fromLayoutPass: true)
            }

            parent.scrollBridgeController.currentScrollView = cv
            parent.scrollBridgeController.onSyncNow = { [weak self] in
                self?.syncMetricsNow()
            }
            parent.scrollBridgeController.onResetBuckets = { [weak self] in
                self?.resetTrackingBuckets()
            }

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleChromeTap(_:)))
            tap.numberOfTapsRequired = 1
            tap.cancelsTouchesInView = false
            tap.delaysTouchesBegan = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            cv.addGestureRecognizer(tap)
            chromeTapRecognizer = tap
        }

        func detach() {
            collectionView?.onBoundsWidthChanged = nil
            stopActiveScrollIfNeeded()
            if let tap = chromeTapRecognizer, let cv = collectionView {
                cv.removeGestureRecognizer(tap)
            }
            chromeTapRecognizer?.delegate = nil
            chromeTapRecognizer = nil

            if parent.scrollBridgeController.currentScrollView === collectionView {
                parent.scrollBridgeController.currentScrollView = nil
                parent.scrollBridgeController.onSyncNow = nil
                parent.scrollBridgeController.onResetBuckets = nil
            }
        }

        private func resolvedDisplayMetrics() -> (isDark: Bool, isHighContrast: Bool, scale: CGFloat) {
            let traits = collectionView?.traitCollection ?? UITraitCollection.current
            let isDark: Bool
            if traits.userInterfaceStyle != .unspecified {
                isDark = (traits.userInterfaceStyle == .dark)
            } else {
                isDark = parent.palette.isDark
            }
            let isHC = parent.palette.isHighContrast || (traits.accessibilityContrast == .high)
            let scale = collectionView?.window?.screen.scale
                ?? (traits.displayScale >= 1.0 ? traits.displayScale : 2.0)
            return (isDark, isHC, scale)
        }

        private func makeRenderContext() -> ReaderCellRenderContext {
            let (isDark, isHC, scale) = resolvedDisplayMetrics()
            return ReaderCellRenderContext(
                env: currentEnv,
                isDark: isDark,
                isHighContrast: isHC,
                scale: scale,
                reduceMotion: parent.reduceMotion
            )
        }

        private func computeEnvironment(from next: ReaderMonographCollectionViewRepresentable, viewportWidth: CGFloat) -> ReaderLayoutEnvironment {
            let resolvedW = viewportWidth > 120 ? viewportWidth : max(320, next.proseMaxWidth + (next.isRegularWidth ? 88 : 40))
            let proseMax = viewportWidth > 120 ? EditorialMetrics.adaptiveReadingWidth(for: resolvedW) : next.proseMaxWidth
            let breakoutMax = min(proseMax + 116, EditorialMetrics.breakoutMaxWidth)
            return ReaderLayoutEnvironment(
                viewportWidth: resolvedW,
                proseMaxWidth: proseMax,
                breakoutMaxWidth: breakoutMax,
                isRegularWidth: next.isRegularWidth,
                isWideDetail: viewportWidth > 120 ? (resolvedW >= 740) : next.isWideDetail,
                fontScale: next.fontScale,
                isHighContrast: next.palette.isHighContrast
            )
        }

        func applyUpdate(from next: ReaderMonographCollectionViewRepresentable, isInitialMount: Bool) {
            let oldPrepared = activePrepared
            let oldEnv = currentEnv
            let oldCanShowDiptych = parent.canShowMediaDiptych
            let oldPalette = parent.palette

            self.parent = next
            guard let cv = collectionView, let layout else { return }

            let canvasColor = UIColor(next.palette.canvas)
            if cv.backgroundColor != canvasColor {
                cv.backgroundColor = canvasColor
            }
            if parent.scrollBridgeController.currentScrollView !== cv {
                parent.scrollBridgeController.currentScrollView = cv
            }

            let liveBoundsW = cv.bounds.width
            let nextEnv = computeEnvironment(from: next, viewportWidth: liveBoundsW)
            let isCrossChapter = (oldPrepared.chapterId != next.prepared.chapterId)
            let isSameChapterKeyChange = !isCrossChapter && (oldPrepared.key != next.prepared.key)
            let isGeometryChange = abs(oldEnv.viewportWidth - nextEnv.viewportWidth) > 0.5
                || oldEnv.fontScale != nextEnv.fontScale
                || oldEnv.isRegularWidth != nextEnv.isRegularWidth
                || oldEnv.isWideDetail != nextEnv.isWideDetail
                || oldEnv.isHighContrast != nextEnv.isHighContrast
                || oldCanShowDiptych != next.canShowMediaDiptych

            let palettePolarity = (next.palette.isDark, next.palette.isHighContrast)
            let didPaletteChange = (lastPaletteSignature == nil)
                || (lastPaletteSignature?.isDark != palettePolarity.0)
                || (lastPaletteSignature?.isHighContrast != palettePolarity.1)
                || (oldPalette != next.palette)

            if isInitialMount || isCrossChapter {
                hostedHeightOverrides.removeAll(keepingCapacity: true)
                measuredHostedBlockIds.removeAll(keepingCapacity: true)
                queuedHostedHeightUpdates.removeAll(keepingCapacity: true)
                pendingHostedHeightUpdates.removeAll(keepingCapacity: true)
                activePrepared = next.prepared
                currentEnv = nextEnv
                lastAppliedBoundsWidth = liveBoundsW
                lastPaletteSignature = palettePolarity
                lastHighlightSignature = next.highlightSignature
                resetTrackingBuckets()

                layout.update(
                    blocks: activePrepared.blocks,
                    environment: currentEnv,
                    hostedHeightOverrides: hostedHeightOverrides
                )
                cv.reloadData()
                triggerExactPrewarmForActiveChapter()
                #if DEBUG
                if isInitialMount,
                   !didTriggerDebugExpandGoals,
                   ProcessInfo.processInfo.arguments.contains("-expandGoals") {
                    didTriggerDebugExpandGoals = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                        guard let self else { return }
                        self.expansionState.setGoalsExpanded(true, for: self.activePrepared.chapterId)
                    }
                }
                #endif
                return
            }

            if isSameChapterKeyChange || isGeometryChange {
                // Preserve exact reading anchor + local offset across A-/标准/A+ and Split-View width changes!
                let currentOffsetY = cv.contentOffset.y + cv.adjustedContentInset.top
                let savedAnchor = layout.topVisibleAnchor(forOffsetY: currentOffsetY)

                hostedHeightOverrides.removeAll(keepingCapacity: true)
                measuredHostedBlockIds.removeAll(keepingCapacity: true)
                queuedHostedHeightUpdates.removeAll(keepingCapacity: true)
                pendingHostedHeightUpdates.removeAll(keepingCapacity: true)
                activePrepared = next.prepared
                currentEnv = nextEnv
                lastAppliedBoundsWidth = liveBoundsW
                lastPaletteSignature = palettePolarity
                lastHighlightSignature = next.highlightSignature

                layout.update(
                    blocks: activePrepared.blocks,
                    environment: currentEnv,
                    hostedHeightOverrides: hostedHeightOverrides
                )
                cv.reloadData()
                cv.layoutIfNeeded()

                if let savedAnchor,
                   let newIdx = activePrepared.blockIndexById[savedAnchor.blockId],
                   let newMinY = layout.blockOriginY(at: newIdx) {
                    let topInset = cv.adjustedContentInset.top
                    let bottomInset = cv.adjustedContentInset.bottom
                    let maxOffset = max(-topInset, layout.totalContentHeight - cv.bounds.height + bottomInset)
                    let desiredY = newMinY + savedAnchor.localOffsetY - topInset
                    let clampedY = min(max(desiredY, -topInset), maxOffset)
                    cv.setContentOffset(CGPoint(x: 0, y: clampedY), animated: false)
                    syncMetricsNow()
                }
                triggerExactPrewarmForActiveChapter()
                return
            }

            // Palette / appearance toggle without geometry change: update visible hosted cells smoothly
            if didPaletteChange {
                lastPaletteSignature = palettePolarity
                reconfigureVisibleHostedCells()
                triggerExactPrewarmForActiveChapter(force: true)
            }

            // External highlight changes (e.g. from Folio Pill bookmarks sheet)
            if next.highlightSignature != lastHighlightSignature {
                lastHighlightSignature = next.highlightSignature
                syncVisibleKeyPointsHighlights()
            }
        }

        func triggerExactPrewarmForActiveChapter(force: Bool = false) {
            let (isDark, isHC, scale) = resolvedDisplayMetrics()
            let widthBucket = ReaderProseRasterCache.quantizedWidthBucket(for: currentEnv.viewportWidth)
            let prewarmKey = "\(activePrepared.key.chapterId)_\(activePrepared.key.fontScale.rawValue)_\(widthBucket)_\(isDark ? 1 : 0)_\(isHC ? 1 : 0)"
            if !force && lastPrewarmedKey == prewarmKey {
                return
            }
            lastPrewarmedKey = prewarmKey

            let blocks = activePrepared.blocks
            let env = currentEnv
            let codeSurfaces = activePrepared.codeSurfaces

            let proseItems = ReaderBlockMetrics.collectAllProseItems(blocks: blocks, env: env)
            ReaderProseRasterCache.shared.prewarmActiveChapter(
                items: proseItems,
                isDark: isDark,
                isHighContrast: isHC,
                scale: scale
            )
            ReaderCodeRasterCache.shared.prewarmActiveChapter(
                surfaces: codeSurfaces,
                isDark: isDark,
                isHighContrast: isHC,
                scale: scale
            )
        }

        private func reconfigureVisibleHostedCells() {
            guard let cv = collectionView else { return }
            for cell in cv.visibleCells {
                if let hosted = cell as? ReaderHostedBlockCell,
                   let idxPath = cv.indexPath(for: hosted),
                   idxPath.item < activePrepared.blocks.count {
                    configureHostedCell(hosted, block: activePrepared.blocks[idxPath.item])
                }
            }
        }

        func syncVisibleKeyPointsHighlights() {
            guard let cv = collectionView else { return }
            for cell in cv.visibleCells {
                if let kpCell = cell as? ReaderKeyPointsCell {
                    kpCell.syncHighlights { [store = parent.store] key in
                        store.isHighlighted(key)
                    }
                }
            }
        }

        // MARK: - O(1) Deep Section Jumps & Pulse Highlight

        func scrollToTop(animated: Bool) {
            guard let cv = collectionView else { return }
            let targetY = -cv.adjustedContentInset.top
            if abs(cv.contentOffset.y - targetY) > 0.5 || cv.isDecelerating {
                cv.setContentOffset(CGPoint(x: 0, y: targetY), animated: animated)
            }
            syncMetricsNow()
        }

        func scrollToAnchor(_ anchorId: String, pulseHighlight: Bool) {
            guard let cv = collectionView, let layout else { return }

            // Ensure layout has latest bounds width before reading O(1) itemFrames
            if cv.bounds.width > 120 && abs(cv.bounds.width - currentEnv.viewportWidth) > 0.5 {
                currentEnv = computeEnvironment(from: parent, viewportWidth: cv.bounds.width)
                layout.update(
                    blocks: activePrepared.blocks,
                    environment: currentEnv,
                    hostedHeightOverrides: hostedHeightOverrides
                )
            }

            let targetIdx = activePrepared.blockIndexById[anchorId] ?? 0
            let topInset = cv.adjustedContentInset.top
            let bottomInset = cv.adjustedContentInset.bottom
            let rawTargetY = (layout.blockOriginY(at: targetIdx) ?? currentEnv.topContentPadding) - 12
            let maxOffset = max(-topInset, layout.totalContentHeight - cv.bounds.height + bottomInset)
            let clampedY = min(max(rawTargetY - topInset, -topInset), maxOffset)

            // Update 2pt GPU CALayer hairline immediately (0.01ms)
            if let meta = activePrepared.sectionsMeta.first(where: { $0.id == anchorId }) {
                parent.progressBarController.setProgress(meta.blockFraction)
                let totalSections = activePrepared.sectionsMeta.count
                let targetChapterId = activePrepared.chapterId
                let scrollState = parent.scrollState
                let store = parent.store
                DispatchQueue.main.async {
                    scrollState.jumpToSection(
                        index: meta.index,
                        totalSections: totalSections,
                        progress: meta.blockFraction
                    )
                    store.recordLastReadSection(meta.id, for: targetChapterId)
                }
            } else {
                let scrollState = parent.scrollState
                DispatchQueue.main.async {
                    scrollState.prepareForProgrammaticScroll()
                }
            }

            cv.setContentOffset(CGPoint(x: 0, y: clampedY), animated: false)
            handleScrollGeometryUpdate(cv, isOffsetChange: false)

            if pulseHighlight {
                pendingSectionPulseId = anchorId
                parent.sectionHighlightState.schedulePulse(anchorId, delayNanoseconds: 80_000_000)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                    self?.pulseSectionHeading(anchorId)
                }
            }
        }

        func pulseSectionHeading(_ sectionId: String) {
            guard let cv = collectionView else { return }
            pendingSectionPulseId = nil
            for cell in cv.visibleCells {
                if let headingCell = cell as? ReaderSectionHeadingCell,
                   headingCell.currentSectionId == sectionId {
                    headingCell.pulseHighlight(reduceMotion: parent.reduceMotion)
                    return
                }
            }
        }

        // MARK: - UICollectionViewDataSource

        func numberOfSections(in collectionView: UICollectionView) -> Int {
            1
        }

        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            activePrepared.blocks.count
        }

        func collectionView(
            _ collectionView: UICollectionView,
            cellForItemAt indexPath: IndexPath
        ) -> UICollectionViewCell {
            if collectionView.bounds.width > 120 {
                syncLiveBoundsWidthIfNeeded(collectionView.bounds.width, fromLayoutPass: true)
            }
            let block = activePrepared.blocks[indexPath.item]

            // Fast path: 17 Pure-UIKit block kinds (~92% of scrolling content)
            if ReaderBlockMetrics.isPureUIKit(block.kind) {
                return dequeueAndConfigurePureUIKitCell(
                    collectionView: collectionView,
                    indexPath: indexPath,
                    block: block
                )
            }

            // Hosted SwiftUI path: 9 interactive/media block kinds with dedicated reuse IDs
            let reuseId = ReaderHostedCellReuseId.reuseId(for: block.kind) ?? .footer
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: reuseId.rawValue,
                for: indexPath
            ) as! ReaderHostedBlockCell
            cell.hostedKind = reuseId
            cell.hostedBlockId = block.id
            configureHostedCell(cell, block: block)
            return cell
        }

        private func dequeueAndConfigurePureUIKitCell(
            collectionView: UICollectionView,
            indexPath: IndexPath,
            block: PreparedReaderBlock
        ) -> UICollectionViewCell {
            let context = makeRenderContext()
            let colW = currentEnv.columnWidth(isBreakout: block.isBreakout)

            switch block.kind {
            case .topAnchor:
                return collectionView.dequeueReusableCell(withReuseIdentifier: ReaderSpacerCell.reuseId, for: indexPath)

            case .leadParagraph(let surface), .bodyParagraph(let surface):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderProseCell.reuseId, for: indexPath) as! ReaderProseCell
                cell.configure(surface: surface, columnWidth: colW, context: context)
                return cell

            case .sectionHeading(let heading):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderSectionHeadingCell.reuseId, for: indexPath) as! ReaderSectionHeadingCell
                let isHighlighted = (pendingSectionPulseId == heading.sectionId)
                    || (parent.sectionHighlightState.highlightedSectionId == heading.sectionId)
                cell.configure(heading: heading, columnWidth: colW, isHighlighted: isHighlighted, context: context)
                return cell

            case .codePlate(let plate):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderCodePlateCell.reuseId, for: indexPath) as! ReaderCodePlateCell
                cell.configure(plate: plate, columnWidth: colW, context: context, actionRouter: parent.actionRouter)
                return cell

            case .imperativeContrast(let contrast):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderContrastCell.reuseId, for: indexPath) as! ReaderContrastCell
                cell.configure(contrast: contrast, columnWidth: colW, context: context)
                return cell

            case .derivationHeader(let header):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderDerivationHeaderCell.reuseId, for: indexPath) as! ReaderDerivationHeaderCell
                cell.configure(header: header, columnWidth: colW, context: context)
                return cell

            case .derivationStep(let step):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderDerivationStepCell.reuseId, for: indexPath) as! ReaderDerivationStepCell
                cell.configure(step: step, columnWidth: colW, context: context)
                return cell

            case .pitfall(let pitfall):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderPitfallCell.reuseId, for: indexPath) as! ReaderPitfallCell
                cell.configure(pitfall: pitfall, columnWidth: colW, context: context)
                return cell

            case .keyPoints(let points):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderKeyPointsCell.reuseId, for: indexPath) as! ReaderKeyPointsCell
                let store = parent.store
                cell.configure(
                    points: points,
                    columnWidth: colW,
                    context: context,
                    isHighlighted: { key in store.isHighlighted(key) },
                    onToggleHighlight: { key in store.toggleHighlight(key) }
                )
                return cell

            case .monographDivision(_, let indexLabel, let title, let subtitle):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderDivisionHeaderCell.reuseId, for: indexPath) as! ReaderDivisionHeaderCell
                cell.configure(indexLabel: indexLabel, title: title, subtitle: subtitle, columnWidth: colW, context: context)
                return cell

            case .minorSubheading(let title):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderMinorSubheadingCell.reuseId, for: indexPath) as! ReaderMinorSubheadingCell
                cell.configure(title: title, context: context)
                return cell

            case .ghcExtension(let ext):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderGhcExtensionCell.reuseId, for: indexPath) as! ReaderGhcExtensionCell
                cell.configure(ext: ext, columnWidth: colW, context: context)
                return cell

            case .deepInsight(let insight):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderDeepInsightCell.reuseId, for: indexPath) as! ReaderDeepInsightCell
                cell.configure(insight: insight, columnWidth: colW, context: context)
                return cell

            case .pitfallSummaryItem(let item):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderPitfallSummaryCell.reuseId, for: indexPath) as! ReaderPitfallSummaryCell
                cell.configure(item: item, columnWidth: colW, context: context)
                return cell

            case .reductionHandoff(let handoff):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderReductionBridgeCell.reuseId, for: indexPath) as! ReaderReductionBridgeCell
                let store = parent.store
                cell.configure(handoff: handoff, columnWidth: colW, context: context) { scenarioId in
                    store.jumpToReduction(scenarioId)
                }
                return cell

            case .playgroundBridge(let bridge):
                let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ReaderPlaygroundBridgeCell.reuseId, for: indexPath) as! ReaderPlaygroundBridgeCell
                let store = parent.store
                cell.configure(bridge: bridge, columnWidth: colW, context: context) { kind in
                    store.jumpToPlayground(kind)
                }
                return cell

            default:
                return collectionView.dequeueReusableCell(withReuseIdentifier: ReaderSpacerCell.reuseId, for: indexPath)
            }
        }

        private func configureHostedCell(_ cell: ReaderHostedBlockCell, block: PreparedReaderBlock) {
            let store = parent.store
            let palette = parent.palette
            let fontScale = parent.fontScale
            let isWideDetail = currentEnv.isWideDetail
            let canShowMediaDiptych = parent.canShowMediaDiptych
            let actionRouter = parent.actionRouter
            let scratchpadRefreshSignal = parent.scratchpadRefreshSignal
            let expansionState = self.expansionState
            let blockId = block.id

            cell.contentConfiguration = UIHostingConfiguration {
                VStack(alignment: .leading, spacing: 0) {
                    ReaderHostedBlockSwiftUIRoot(
                        block: block,
                        palette: palette,
                        fontScale: fontScale,
                        isWideDetail: isWideDetail,
                        canShowMediaDiptych: canShowMediaDiptych,
                        actionRouter: actionRouter,
                        scratchpadRefreshSignal: scratchpadRefreshSignal,
                        expansionState: expansionState
                    )
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { [weak self, weak cell] newHeight in
                        guard let cell, cell.hostedBlockId == blockId else { return }
                        self?.handleHostedCellHeightChange(blockId: blockId, newHeight: newHeight)
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .environment(store)
                .environment(\.editorialPalette, palette)
                .environment(\.studioFontScale, fontScale)
                .environment(\.owningWorkspaceMode, .reader)
            }
            .margins(.all, 0)
            .background(.clear)
        }

        private func handleHostedCellHeightChange(blockId: String, newHeight: CGFloat) {
            guard newHeight.isFinite && newHeight > 1 else { return }
            let roundedH = ceil(newHeight)

            if let idx = activePrepared.blockIndexById[blockId],
               let currentFrame = layout?.blockFrame(at: idx),
               abs(roundedH - currentFrame.height) <= 1.0 {
                hostedHeightOverrides[blockId] = roundedH
                measuredHostedBlockIds.insert(blockId)
                return
            }

            guard let cv = collectionView, layout != nil else {
                hostedHeightOverrides[blockId] = roundedH
                return
            }

            // NEVER mutate layout while actively dragging or decelerating (prevents 120Hz scroll jitter!)
            if cv.isDragging || cv.isDecelerating {
                pendingHostedHeightUpdates[blockId] = roundedH
                scheduleIdleCheckIfNeeded()
                return
            }

            queuedHostedHeightUpdates[blockId] = roundedH
            scheduleQueuedHostedHeightFlush()
        }

        private func scheduleQueuedHostedHeightFlush() {
            guard !isHostedHeightFlushScheduled else { return }
            isHostedHeightFlushScheduled = true
            // Coalesce onto next turn of main runloop so `layoutIfNeeded()` never runs re-entrantly
            // inside SwiftUI's `onGeometryChange` / `layoutSubviews()` pass.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isHostedHeightFlushScheduled = false
                self.flushQueuedHostedHeightUpdates()
            }
        }

        private func flushQueuedHostedHeightUpdates() {
            guard !queuedHostedHeightUpdates.isEmpty,
                  let cv = collectionView,
                  let layout else {
                return
            }

            if cv.isDragging || cv.isDecelerating {
                for (blockId, newH) in queuedHostedHeightUpdates {
                    pendingHostedHeightUpdates[blockId] = newH
                }
                queuedHostedHeightUpdates.removeAll(keepingCapacity: true)
                scheduleIdleCheckIfNeeded()
                return
            }

            let updates = queuedHostedHeightUpdates
            queuedHostedHeightUpdates.removeAll(keepingCapacity: true)
            applyBatchedHostedHeightUpdates(updates, collectionView: cv, layout: layout, allowAnimation: true)
        }

        private func flushPendingHostedHeightUpdatesIfNeeded() {
            guard !pendingHostedHeightUpdates.isEmpty,
                  let cv = collectionView,
                  let layout,
                  !cv.isDragging,
                  !cv.isDecelerating else {
                return
            }
            let pending = pendingHostedHeightUpdates
            pendingHostedHeightUpdates.removeAll(keepingCapacity: true)
            applyBatchedHostedHeightUpdates(pending, collectionView: cv, layout: layout, allowAnimation: false)
        }

        private func applyBatchedHostedHeightUpdates(
            _ updates: [String: CGFloat],
            collectionView cv: UICollectionView,
            layout: ReaderMonographLayout,
            allowAnimation: Bool
        ) {
            let visibleTopY = cv.contentOffset.y + cv.adjustedContentInset.top
            var didChange = false
            var shouldAnimateInteractiveChange = false
            var aboveViewportDelta: CGFloat = 0

            // Apply in ascending block order so `oldFrame.maxY` comparisons remain accurate
            let sortedUpdates = updates.compactMap { (blockId, newH) -> (idx: Int, blockId: String, newH: CGFloat)? in
                guard let idx = activePrepared.blockIndexById[blockId] else { return nil }
                return (idx, blockId, newH)
            }.sorted { $0.idx < $1.idx }

            for entry in sortedUpdates {
                let wasAlreadyMeasured = measuredHostedBlockIds.contains(entry.blockId)
                hostedHeightOverrides[entry.blockId] = entry.newH
                measuredHostedBlockIds.insert(entry.blockId)

                let result = layout.updateHeight(at: entry.idx, forBlockId: entry.blockId, to: entry.newH)
                if result.changed {
                    didChange = true
                    if result.oldFrame.maxY <= visibleTopY + 1.0 {
                        aboveViewportDelta += result.delta
                    } else if wasAlreadyMeasured {
                        shouldAnimateInteractiveChange = true
                    }
                }
            }

            guard didChange else { return }

            if abs(aboveViewportDelta) > 0.5 {
                // Compensate offset when an off-screen cell above the viewport resized -> 0 scroll jump!
                UIView.performWithoutAnimation {
                    layout.invalidateLayout()
                    cv.layoutIfNeeded()
                    let minOffsetY = -cv.adjustedContentInset.top
                    let maxOffsetY = max(minOffsetY, layout.totalContentHeight - cv.bounds.height + cv.adjustedContentInset.bottom)
                    let compensatedY = min(max(cv.contentOffset.y + aboveViewportDelta, minOffsetY), maxOffsetY)
                    cv.setContentOffset(CGPoint(x: cv.contentOffset.x, y: compensatedY), animated: false)
                }
            } else if allowAnimation && shouldAnimateInteractiveChange && !parent.reduceMotion {
                UIView.animate(
                    withDuration: 0.22,
                    delay: 0,
                    options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]
                ) {
                    layout.invalidateLayout()
                    cv.layoutIfNeeded()
                }
            } else {
                UIView.performWithoutAnimation {
                    layout.invalidateLayout()
                    cv.layoutIfNeeded()
                }
            }

            handleScrollGeometryUpdate(cv, isOffsetChange: false)
        }

        // MARK: - UICollectionViewDelegate (Media Teardown + Bounds Sync)

        func collectionView(
            _ collectionView: UICollectionView,
            didEndDisplaying cell: UICollectionViewCell,
            forItemAt indexPath: IndexPath
        ) {
            if let hosted = cell as? ReaderHostedBlockCell {
                hosted.tearDownMediaIfNeeded()
            }
        }

        // MARK: - UICollectionViewDataSourcePrefetching (Exact-Width Raster Prewarm 1–2 Screens Ahead)

        func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
            let (isDark, isHC, scale) = resolvedDisplayMetrics()
            let blocks = activePrepared.blocks
            let env = currentEnv
            for idxPath in indexPaths {
                let idx = idxPath.item
                guard idx >= 0 && idx < blocks.count else { continue }
                let block = blocks[idx]
                let proseItems = ReaderBlockMetrics.collectProseItems(for: block, env: env)
                if !proseItems.isEmpty {
                    ReaderProseRasterCache.shared.prefetch(
                        items: proseItems,
                        isDark: isDark,
                        isHighContrast: isHC,
                        scale: scale,
                        prefetchId: idx
                    )
                }
                let codeSurfaces = ReaderBlockMetrics.collectCodeSurfaces(for: block)
                if !codeSurfaces.isEmpty {
                    ReaderCodeRasterCache.shared.prefetch(
                        surfaces: codeSurfaces,
                        isDark: isDark,
                        isHighContrast: isHC,
                        scale: scale,
                        prefetchId: idx
                    )
                }
            }
        }

        func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
            for idxPath in indexPaths {
                ReaderProseRasterCache.shared.cancelPrefetch(prefetchId: idxPath.item)
                ReaderCodeRasterCache.shared.cancelPrefetch(prefetchId: idxPath.item)
            }
        }

        // MARK: - Live Bounds Width Sync (Immediate on First Layout, Rotation & Split View Resize)

        private func syncLiveBoundsWidthIfNeeded(_ liveWidth: CGFloat, fromLayoutPass: Bool) {
            guard liveWidth > 120, abs(liveWidth - lastAppliedBoundsWidth) > 0.5 else { return }
            lastAppliedBoundsWidth = liveWidth
            let nextEnv = computeEnvironment(from: parent, viewportWidth: liveWidth)
            guard abs(nextEnv.viewportWidth - currentEnv.viewportWidth) > 0.5
                    || nextEnv.isWideDetail != currentEnv.isWideDetail else {
                return
            }
            currentEnv = nextEnv
            hostedHeightOverrides.removeAll(keepingCapacity: true)
            measuredHostedBlockIds.removeAll(keepingCapacity: true)
            queuedHostedHeightUpdates.removeAll(keepingCapacity: true)
            pendingHostedHeightUpdates.removeAll(keepingCapacity: true)
            layout?.update(
                blocks: activePrepared.blocks,
                environment: currentEnv,
                hostedHeightOverrides: hostedHeightOverrides
            )
            layout?.invalidateLayout()
            triggerExactPrewarmForActiveChapter()

            if fromLayoutPass {
                guard let cv = collectionView, !cv.visibleCells.isEmpty, !isReconfigureVisibleScheduled else { return }
                isReconfigureVisibleScheduled = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.isReconfigureVisibleScheduled = false
                    self.reconfigureVisibleHostedCells()
                }
            } else {
                reconfigureVisibleHostedCells()
            }
        }

        // MARK: - Direct UIScrollViewDelegate (Zero KVO, Zero @Observable Writes During 120Hz Scroll!)

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if scrollView.bounds.width > 120 {
                syncLiveBoundsWidthIfNeeded(scrollView.bounds.width, fromLayoutPass: false)
            }
            handleScrollGeometryUpdate(scrollView, isOffsetChange: true)
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            markScrollingActive()
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate {
                flushPendingHostedHeightUpdatesIfNeeded()
                markScrollingSettled()
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            flushPendingHostedHeightUpdatesIfNeeded()
            markScrollingSettled()
        }

        func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
            flushPendingHostedHeightUpdatesIfNeeded()
            markScrollingSettled()
        }

        private func resetTrackingBuckets() {
            lastTrackedOffsetY = 0
            hasRecordedInitialOffset = false
            accumulatedDeltaY = 0
            latestProgress = 0
            latestSectionIndex = 0
            desiredChromeVisible = true
            isChromeSyncEnqueued = false
            lastActiveScrollOffsetY = 0
        }

        private func syncMetricsNow() {
            guard let cv = collectionView else { return }
            handleScrollGeometryUpdate(cv, isOffsetChange: false)
            parent.scrollState.syncIdleMetrics(progress: latestProgress, sectionIndex: latestSectionIndex)
        }

        private func handleScrollGeometryUpdate(_ sv: UIScrollView, isOffsetChange: Bool) {
            let topInset = sv.adjustedContentInset.top
            let bottomInset = sv.adjustedContentInset.bottom
            let viewportW = sv.bounds.width
            let viewportH = sv.bounds.height
            let contentH = sv.contentSize.height
            let exactOffsetY = sv.contentOffset.y + topInset

            // 1. Imperative 120Hz Doodle Ink sync (zero SwiftUI body diff!)
            parent.inkScrollBridge.notifyImperativeScroll(
                offsetY: exactOffsetY,
                viewportWidth: viewportW,
                viewportHeight: viewportH
            )

            guard !parent.scrollBridgeController.isSuppressingScrollCallbacks else { return }
            guard viewportH > 10 && contentH > 10 else { return }

            // 2. Imperative 120Hz GPU CALayer 2pt progress hairline (zero SwiftUI body diff!)
            let visibleHeight = max(1, viewportH - topInset - bottomInset)
            let maxOffset = max(1, contentH - visibleHeight)
            let clampedOffset = min(max(exactOffsetY, 0), maxOffset)
            let clampedProgress = min(max(Double(clampedOffset / maxOffset), 0.0), 1.0)
            parent.progressBarController.setProgress(clampedProgress)

            let sectionIdx = ReaderScrollState.resolveSectionIndex(
                for: clampedProgress,
                totalSections: activePrepared.sectionsMeta.count,
                sectionFractions: activePrepared.sectionFractions
            )
            latestProgress = clampedProgress
            latestSectionIndex = sectionIdx

            // 3. 1-shot async chrome hide/show (zero @Observable mutations during scroll!)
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

            // 4. Active-scroll transition signal + 240ms idle fallback (handles programmatic/benchmark scrolls!)
            if isOffsetChange && abs(exactOffsetY - lastActiveScrollOffsetY) >= 1.5 {
                lastActiveScrollOffsetY = exactOffsetY
                lastScrollEventTimestamp = CACurrentMediaTime()
                markScrollingActive()
                scheduleIdleCheckIfNeeded()
            }
        }

        private func enqueueChromeVisibilityFlush() {
            guard !isChromeSyncEnqueued else { return }
            isChromeSyncEnqueued = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isChromeSyncEnqueued = false
                guard !self.parent.scrollBridgeController.isSuppressingScrollCallbacks else { return }
                if self.desiredChromeVisible {
                    self.parent.scrollState.showReadingChromeOnly()
                } else {
                    self.parent.scrollState.hideReadingChrome()
                }
            }
        }

        private func markScrollingActive() {
            guard !isLocallyScrolling else { return }
            isLocallyScrolling = true
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isLocallyScrolling else { return }
                self.parent.actionRouter.notifyScrollStarted()
                if !self.parent.isStandalone && !self.parent.store.isReaderActivelyScrolling {
                    self.parent.store.isReaderActivelyScrolling = true
                }
            }
        }

        private func markScrollingSettled() {
            if isLocallyScrolling {
                isLocallyScrolling = false
                if !parent.isStandalone && parent.store.isReaderActivelyScrolling {
                    parent.store.isReaderActivelyScrolling = false
                }
            }
            if latestProgress < 0.02 || latestProgress > 0.96 {
                desiredChromeVisible = true
            }
            parent.scrollState.syncOnScrollIdle(
                progress: latestProgress,
                sectionIndex: latestSectionIndex,
                ensureChromeVisible: desiredChromeVisible
            )
        }

        private func scheduleIdleCheckIfNeeded() {
            guard !isIdleCheckScheduled else { return }
            isIdleCheckScheduled = true
            let elapsed = CACurrentMediaTime() - lastScrollEventTimestamp
            let delay = max(0.04, 0.24 - elapsed)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.isIdleCheckScheduled = false
                if let cv = self.collectionView, cv.isDragging || cv.isDecelerating {
                    self.scheduleIdleCheckIfNeeded()
                    return
                }
                self.flushPendingHostedHeightUpdatesIfNeeded()
                guard self.isLocallyScrolling else { return }
                let sinceLast = CACurrentMediaTime() - self.lastScrollEventTimestamp
                if sinceLast >= 0.23 {
                    self.markScrollingSettled()
                } else {
                    self.scheduleIdleCheckIfNeeded()
                }
            }
        }

        private func stopActiveScrollIfNeeded() {
            if isLocallyScrolling {
                isLocallyScrolling = false
                if !parent.isStandalone && parent.store.isReaderActivelyScrolling {
                    parent.store.isReaderActivelyScrolling = false
                }
            }
        }

        // MARK: - Non-Blocking Chrome Toggle Tap Delegate

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard !parent.isDoodleMode, let cv = collectionView else { return false }
            if cv.isDragging || cv.isDecelerating {
                return false
            }
            var current = touch.view
            while let view = current, view !== cv {
                if view is UIControl || view is UITextInput {
                    return false
                }
                if let nestedScroll = view as? UIScrollView, nestedScroll !== cv {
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
            true
        }

        @objc private func handleChromeTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended,
                  !parent.isDoodleMode,
                  let cv = collectionView,
                  !cv.isDragging,
                  !cv.isDecelerating else {
                return
            }
            guard (CACurrentMediaTime() - lastScrollEventTimestamp) > 0.14 else { return }

            DispatchQueue.main.async { [weak self] in
                guard let self,
                      !self.parent.isDoodleMode,
                      !ReaderInteractiveTapGate.wasRecentlyHandled,
                      (CACurrentMediaTime() - self.lastScrollEventTimestamp) > 0.14 else {
                    return
                }
                if !self.parent.scrollState.isReadingChromeVisible {
                    self.desiredChromeVisible = true
                    self.parent.scrollState.syncSnapshot(
                        progress: self.latestProgress,
                        sectionIndex: self.latestSectionIndex,
                        showChrome: true
                    )
                } else {
                    self.desiredChromeVisible = false
                    self.parent.scrollState.hideReadingChrome()
                }
            }
        }
    }
}

// MARK: - Hosted SwiftUI Root Dispatcher (Strictly for the 9 Complex Interactive/Media Block Kinds)

private struct ReaderHostedBlockSwiftUIRoot: View {
    let block: PreparedReaderBlock
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let canShowMediaDiptych: Bool
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal
    let expansionState: ReaderMonographExpansionState

    var body: some View {
        switch block.kind {
        case .opener(let opener):
            MonographOpenerView(
                opener: opener,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                expansionState: expansionState
            )

        case .conceptMedia(let media):
            MonographConceptMediaBlockView(
                media: media,
                fontScale: fontScale,
                canShowDiptych: canShowMediaDiptych
            )

        case .crossLinks(let links):
            MonographCrossLinksView(
                links: links,
                palette: palette,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                expansionState: expansionState
            )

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
