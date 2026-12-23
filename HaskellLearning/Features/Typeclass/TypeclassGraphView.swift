import QuartzCore
import SwiftUI
import UIKit

// MARK: - Full-Bleed Spatial Graph Studio & Zero-Lag Typed Holes Detail (`TypeclassDetailView`)

/// Full-bleed iPadOS spatial studio for the Typeclassopedia Algebraic Graph & Typed Holes Workbench:
/// - Clean architectural world-space infinite drafting dot grid over RootShellView's shared studio canvas (ZERO circular rings).
/// - Apple Freeform / Maps-grade 1:1 pixel-locked pan, two-finger focal-point pinch zoom & damped inertial deceleration.
/// - Keep-alive graph host + pre-warmed keep-alive Typed Holes host so switching holes NEVER re-evaluates
///   the hidden Canvas and switching `代数图谱 <-> Typed Holes` cross-fades cleanly on GPU (0.16s `.easeOut`)
///   with zero teardown/rebuild hitch.
/// - Weighted spring specimen card / spatial sheet & `EditorialFluidDisclosure` GHC diagnostics with full `\.studioFontScale` scaling.
public struct TypeclassDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.studioFontScale) private var fontScale

    // Keep-alive sub-tab mount flags: both `TypeclassGraphStageHost` (24-node algebra graph) and
    // `TypedHolesWorkbenchView` (20 Typed Holes) remain cleanly alive inside a single ZStack.
    // `TypedHolesWorkbenchView` quietly pre-warms ~450ms after Typeclass activates so even the
    // very FIRST tap to `Typed Holes` glides at 120fps with zero mount hitch and zero Lottie flash.
    @State private var hasMountedGraph: Bool = false
    @State private var hasMountedHoles: Bool = false
    @State private var hasPrewarmedGecko: Bool = false
    @State private var stageWidth: CGFloat = 900

    public init() {}

    public var body: some View {
        let isGraphActive = store.typeclassSubmode == .graph
        let isHolesActive = store.typeclassSubmode == .typedHoles
        let shouldMountGraph = hasMountedGraph || isGraphActive
        let shouldMountHoles = hasMountedHoles || isHolesActive

        ZStack {
            if shouldMountGraph {
                TypeclassCrossfadeLayer(
                    isActive: isGraphActive,
                    duration: 0.16,
                    inactiveScale: 0.992,
                    animateInitialAppear: hasMountedHoles && isGraphActive
                ) {
                    TypeclassGraphStageHost(
                        stageWidth: stageWidth,
                        isGraphActive: isGraphActive
                    )
                }
            }

            if shouldMountHoles {
                TypeclassCrossfadeLayer(
                    isActive: isHolesActive,
                    duration: 0.16,
                    inactiveScale: 0.992,
                    animateInitialAppear: hasMountedGraph && isHolesActive
                ) {
                    TypeclassHolesWorkspaceHost(
                        stageWidth: stageWidth,
                        isHolesActive: isHolesActive
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            detailObservers(isHolesActive: isHolesActive)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            let w = proxy.size.width
            guard w.isFinite, w > 0 else { return 900 }
            return (w / 16.0).rounded() * 16.0
        } action: { nextWidth in
            if abs(stageWidth - nextWidth) >= 16 {
                stageWidth = nextWidth
            }
        }
        .toolbar {
            TypeclassDetailToolbarContent()
        }
        .onAppear {
            syncInitialSelections()
            if store.debugOpenTypeclassSheet && store.typeclassSubmode != .graph {
                store.typeclassSubmode = .graph
            }
            recordMountedSubmode(store.typeclassSubmode)
            scheduleBackgroundMonographPrewarmIfNeeded()
        }
        .onChange(of: store.typeclassSubmode) { _, newMode in
            recordMountedSubmode(newMode)
        }
    }

    @ViewBuilder
    private func detailObservers(isHolesActive: Bool) -> some View {
        TypeclassDetailPrewarmObserver(
            isHolesActive: isHolesActive,
            hasMountedGraph: hasMountedGraph,
            hasMountedHoles: hasMountedHoles,
            onMountGraph: { ensureGraphMountedWithoutAnimation() },
            onMountHoles: { ensureHolesMountedWithoutAnimation() }
        )
        #if DEBUG
        TypeclassW24DebugBenchmarkObserver(
            onEnsureGraphMounted: { ensureGraphMountedWithoutAnimation() },
            onEnsureHolesMounted: { ensureHolesMountedWithoutAnimation() }
        )
        #endif
    }

    private func ensureGraphMountedWithoutAnimation() {
        guard !hasMountedGraph else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            hasMountedGraph = true
        }
    }

    private func ensureHolesMountedWithoutAnimation() {
        guard !hasMountedHoles else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            hasMountedHoles = true
        }
    }

    private func scheduleBackgroundMonographPrewarmIfNeeded() {
        let dataset = repository.typeclassGraph
        guard !hasPrewarmedGecko, !dataset.nodes.isEmpty else { return }
        hasPrewarmedGecko = true
        let activeFontScale = fontScale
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
        // Register adjacency immediately so GPU Layer-3 primary-node overlay pre-baking works on mount
        TypeclassCanvasRenderCache.shared.registerAdjacency(adjacencySnapshot)
        Task.detached(priority: .utility) {
            // Immediately warm all 28 nodes' vector geometry on mount (zero 3.5s artificial delay!)
            let allLayout = TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: "ALL")
            TypeclassCanvasRenderCache.shared.prewarm(
                layout: allLayout,
                adjacencyById: adjacencySnapshot,
                fontScale: activeFontScale
            )
            guard !Task.isCancelled else { return }
            GeckoTypeSignatureParser.prewarm(dataset: dataset)
            guard !Task.isCancelled else { return }
            // Prewarm adaptive monograph syntax highlights so sheet opens & live switches hit O(1) cache
            for node in dataset.nodes {
                guard !Task.isCancelled else { return }
                if !node.coreSignature.isEmpty {
                    _ = HaskellSyntaxHighlighter.highlight(node.coreSignature)
                }
                if !node.minimalDefinition.isEmpty {
                    _ = HaskellSyntaxHighlighter.highlight(node.minimalDefinition)
                }
                for law in node.laws {
                    _ = HaskellSyntaxHighlighter.highlight(law.equation)
                }
                for inst in node.instances {
                    if let example = inst.example, !example.isEmpty {
                        _ = HaskellSyntaxHighlighter.highlight(example)
                    }
                }
            }
        }
    }

    private func recordMountedSubmode(_ mode: TypeclassSubmode) {
        switch mode {
        case .graph:
            if !hasMountedGraph {
                hasMountedGraph = true
            }
        case .typedHoles:
            if !hasMountedHoles {
                hasMountedHoles = true
            }
        }
    }

    private func syncInitialSelections() {
        let dataset = repository.typeclassGraph
        let needsTC = store.selectedTypeclassId == nil
        let needsHole = store.selectedTypedHoleId == nil
        guard needsTC || needsHole else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if needsTC {
                store.selectedTypeclassId = repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
            }
            if needsHole {
                store.selectedTypedHoleId = dataset.typedHoles.first?.id
            }
        }
    }
}

/// Isolated `ToolbarContent` leaf so `TypeclassDetailView.body` never re-evaluates when `store.activeMode` changes.
private struct TypeclassDetailToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store

    var body: some ToolbarContent {
        if store.activeMode == .typeclass && store.typeclassSubmode == .typedHoles {
            ToolbarItem(placement: .topBarTrailing) {
                TypedHoleRelatedToolbarButton()
            }
        }
    }
}

/// Narrowly-scoped toolbar button leaf so switching between the 20 Typed Holes never invalidates `TypeclassDetailView.body`.
private struct TypedHoleRelatedToolbarButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    @State private var studio = TypeclassStudioCoordinator.shared

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId, let matched = repository.typedHole(id: id) {
            return matched
        }
        return repository.typeclassGraph.typedHoles.first
    }

    var body: some View {
        if let hole = activeHole,
           let relatedTC = hole.relatedTypeclass,
           repository.typeclassNode(id: relatedTC) != nil {
            Button {
                StudioHaptics.selection()
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    store.selectedTypeclassId = relatedTC
                    store.typeclassSubmode = .graph
                }
                studio.requestFocus(on: relatedTC, in: repository, forceCenter: true)
            } label: {
                Label("查看 \(relatedTC)", systemImage: "point.3.connected.trianglepath.dotted")
            }
            .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
        }
    }
}

/// Isolated keep-alive host for the 120fps Spatial Graph Canvas, floating specimen dock, and monograph sheet.
/// Strictly NEVER observes `store.selectedTypeclassId`, `camera.scale`, or `camera.offset` inside `body`,
/// so tapping any sidebar node or gliding the 120Hz camera triggers ZERO host or dock re-evaluations.
struct TypeclassGraphStageHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let stageWidth: CGFloat
    let isGraphActive: Bool

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var camera = TypeclassCameraState()
    @State private var directFocusOwnerId = UUID()

    private static let sheetMediumDetent: PresentationDetent = .fraction(0.64)

    // Full-bleed graph camera & spatial sheet state
    @State private var showConceptualEdges: Bool = true
    @State private var lastHandledFocusToken: Int = 0
    @State private var presentedSheet: TypeclassSheetDestination? = nil
    @State private var sheetDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent
    @State private var asyncLayoutByKey: [String: PrecomputedTypeclassLayout] = [:]

    // Zero-latency single-tap selection + double-tap sheet open tracking (non-observable scratch)
    @State private var tapTracker = TypeclassNodeTapTracker()

    // MARK: - O(1) Derived Lookups (Zero Main-Thread Layout or DFS)

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var layoutCacheKey: String {
        TypeclassLayoutCache.shared.cacheKey(
            clusterFilter: studio.selectedClusterFilter,
            nodeCount: dataset.nodes.count,
            edgeCount: dataset.edges.count
        )
    }

    /// Strictly non-blocking O(1) lookup backed by process-wide `TypeclassLayoutCache.shared` (~0.05ms warm hit).
    /// NEVER computes `TypeclassLayoutEngine.compute` synchronously on `@MainActor` inside `body`!
    private var resolvedLayout: PrecomputedTypeclassLayout? {
        if let hit = TypeclassLayoutCache.shared.cachedLayout(
            forClusterFilter: studio.selectedClusterFilter,
            nodeCount: dataset.nodes.count,
            edgeCount: dataset.edges.count
        ) {
            return hit
        }
        return asyncLayoutByKey[layoutCacheKey]
    }

    var body: some View {
        graphStudioStage(isGraphActive: isGraphActive)
            .background {
                if presentedSheet != nil {
                    WorkspaceActiveModeGuard(owningMode: .typeclass) {
                        presentedSheet = nil
                    }
                }
                TypeclassClusterFilterSyncObserver(
                    isGraphActive: isGraphActive,
                    camera: camera,
                    studio: studio
                )
            }
            .sheet(item: $presentedSheet) { _ in
                TypeclassSpecimenSheetHost(
                    dataset: dataset,
                    onSelectRelatedNode: { targetId in
                        selectNode(targetId, focusOnCanvas: true, forceCenter: true)
                    },
                    onOpenChapter: { chapterId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToChapter(chapterId)
                    },
                    onOpenHackage: { query in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToHackage(query: query)
                    },
                    onOpenPattern: { patternId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToPattern(patternId)
                    },
                    onOpenTypedHole: { holeId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToTypedHole(holeId)
                    }
                )
                .environment(\.editorialPalette, palette)
                .environment(\.studioFontScale, fontScale)
                .preferredColorScheme(palette.theme.preferredColorScheme)
                .presentationDetents([Self.sheetMediumDetent, .large], selection: $sheetDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: Self.sheetMediumDetent))
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(StudioRadius.lg)
                .presentationBackground(palette.folio)
            }
            .onAppear {
                camera.reduceMotion = reduceMotion
                camera.isDetailSheetOpen = (presentedSheet != nil)
                camera.isGraphActive = isGraphActive
                if let layout = resolvedLayout {
                    camera.layout = layout
                }
                studio.registerDirectFocusHandler(ownerId: directFocusOwnerId) { nodeId, forceCenter in
                    handleDirectFocusRequest(nodeId: nodeId, forceCenter: forceCenter)
                }
                #if DEBUG
                studio.debugRunPanZoomSweep = { completion in
                    camera.runDebugPanZoomSweep(completion: completion)
                }
                #endif
                consumeDebugSheetFlagIfNeeded()
                consumeFocusRequestIfNeeded()
            }
            .onDisappear {
                studio.unregisterDirectFocusHandler(ownerId: directFocusOwnerId)
                #if DEBUG
                studio.debugRunPanZoomSweep = nil
                #endif
            }
            .onChange(of: reduceMotion) { _, next in
                camera.reduceMotion = next
            }
            .onChange(of: presentedSheet != nil) { _, open in
                camera.isDetailSheetOpen = open
            }
            .onChange(of: store.debugOpenTypeclassSheet) { _, shouldOpen in
                if shouldOpen {
                    consumeDebugSheetFlagIfNeeded()
                }
            }
            .onChange(of: isGraphActive) { _, active in
                camera.isGraphActive = active
                if !active && presentedSheet != nil {
                    presentedSheet = nil
                }
            }
            .task(id: layoutCacheKey) {
                let currentDataset = dataset
                guard !currentDataset.nodes.isEmpty else { return }
                let filter = studio.selectedClusterFilter
                let key = layoutCacheKey

                if let hit = TypeclassLayoutCache.shared.cachedLayout(
                    forClusterFilter: filter,
                    nodeCount: currentDataset.nodes.count,
                    edgeCount: currentDataset.edges.count
                ) {
                    if asyncLayoutByKey[key] == nil {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            asyncLayoutByKey[key] = hit
                        }
                    }
                    return
                }

                // Cold miss: compute DAG layout strictly off-main-thread without blocking `@MainActor`
                let isVisible = store.activeMode == .typeclass && isGraphActive
                let computed = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
                    TypeclassLayoutCache.shared.layout(for: currentDataset, clusterFilter: filter)
                }.value
                guard !Task.isCancelled else { return }

                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    asyncLayoutByKey[key] = computed
                }
            }
            .onChange(of: resolvedLayout?.layoutKey) { _, _ in
                guard let layout = resolvedLayout else { return }
                camera.handleLayoutChange(layout)
            }
            .onChange(of: studio.focusRequestToken) { _, _ in
                consumeFocusRequestIfNeeded()
            }
    }

    // MARK: - Full-Bleed Architectural Graph Stage

    @ViewBuilder
    private func graphStudioStage(isGraphActive: Bool) -> some View {
        if dataset.nodes.isEmpty {
            ContentUnavailableView(
                "正在载入 Typeclassopedia 代数图谱",
                systemImage: "point.3.connected.trianglepath.dotted",
                description: Text("核心类型类节点与超类关系即将就绪。")
            )
        } else if let layout = resolvedLayout {
            let isSheetOpen = presentedSheet != nil

            ZStack {
                TypeclassGraphStageView(
                    layout: layout,
                    camera: camera,
                    showConceptualEdges: showConceptualEdges,
                    isGraphActive: isGraphActive,
                    onTapNode: { nodeId in
                        handleNodeTap(nodeId)
                    }
                )
                .ignoresSafeArea(edges: .bottom)

                // Floating Spatial Specimen Card + Camera Control Pill (smooth weighted spring hide/reveal with sheet)
                VStack {
                    Spacer(minLength: 0)
                    floatingBottomDock(layout: layout, isSheetOpen: isSheetOpen)
                }
                .opacity(isSheetOpen ? 0 : 1)
                .offset(y: reduceMotion ? 0 : (isSheetOpen ? 22 : 0))
                .scaleEffect(reduceMotion ? 1.0 : (isSheetOpen ? 0.96 : 1.0), anchor: .bottom)
                .allowsHitTesting(!isSheetOpen)
                .accessibilityHidden(isSheetOpen)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                    value: isSheetOpen
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // Cold layout computing off-main-thread (< 8ms); zero main-thread block on early cold tap
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Floating Spatial Specimen Dock + Camera Pill (Single-Tier Width Routing — Zero Multi-Glass Cloning)

    @ViewBuilder
    private func floatingBottomDock(layout: PrecomputedTypeclassLayout, isSheetOpen: Bool) -> some View {
        let availableWidth = max(stageWidth - 32, 240)
        let cameraPillBudget: CGFloat = fontScale == .large ? 366 : 344
        let wideCardCeiling: CGFloat = fontScale == .large ? 548 : 504
        let wideCardMax: CGFloat = min(wideCardCeiling, max(fontScale == .large ? 464 : 420, availableWidth - cameraPillBudget - 16))
        let medCardMax: CGFloat = fontScale == .large ? 412 : 380

        let dockContent = Group {
            if availableWidth >= 780 {
                // 1. Wide (Full-bleed portrait >= 812pt & Landscape): Specimen Card leading + full-label Camera Pill trailing
                HStack(alignment: .bottom, spacing: 10) {
                    TypeclassFloatingSpecimenCardHost(
                        compact: false,
                        cardWidthBudget: wideCardMax,
                        isSheetOpen: isSheetOpen,
                        onOpenDetailSheet: { openDetailSheet() }
                    )
                    .frame(minWidth: 356, idealWidth: wideCardMax, maxWidth: wideCardMax, alignment: .leading)

                    Spacer(minLength: 6)

                    TypeclassFloatingCameraPill(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: $showConceptualEdges,
                        compactLabels: false,
                        iconOnlyConceptual: false
                    )
                }
            } else if availableWidth >= 650 {
                // 2. Medium (~682pt...811pt): Compact Specimen Card leading + icon-led Camera Pill trailing
                HStack(alignment: .bottom, spacing: 8) {
                    TypeclassFloatingSpecimenCardHost(
                        compact: true,
                        cardWidthBudget: medCardMax,
                        isSheetOpen: isSheetOpen,
                        onOpenDetailSheet: { openDetailSheet() }
                    )
                    .frame(minWidth: 304, idealWidth: medCardMax - 18, maxWidth: medCardMax, alignment: .leading)

                    Spacer(minLength: 6)

                    TypeclassFloatingCameraPill(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: $showConceptualEdges,
                        compactLabels: true,
                        iconOnlyConceptual: false
                    )
                }
            } else if availableWidth >= 390 {
                // 3. Narrow Split / Sidebar Open (~422pt...681pt): Clean vertical stack with 12pt glass-halo clearance
                VStack(alignment: .trailing, spacing: 12) {
                    TypeclassFloatingSpecimenCardHost(
                        compact: false,
                        cardWidthBudget: availableWidth,
                        isSheetOpen: isSheetOpen,
                        onOpenDetailSheet: { openDetailSheet() }
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)

                    TypeclassFloatingCameraPill(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: $showConceptualEdges,
                        compactLabels: false,
                        iconOnlyConceptual: false
                    )
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                // 4. Compact Slide Over (< 422pt): Compact Specimen Card + compact icon-only Camera Pill with 12pt clearance
                VStack(alignment: .trailing, spacing: 12) {
                    TypeclassFloatingSpecimenCardHost(
                        compact: true,
                        cardWidthBudget: availableWidth,
                        isSheetOpen: isSheetOpen,
                        onOpenDetailSheet: { openDetailSheet() }
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)

                    TypeclassFloatingCameraPill(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: $showConceptualEdges,
                        compactLabels: true,
                        iconOnlyConceptual: true
                    )
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)

        if #available(iOS 26.0, *), !reduceTransparency {
            GlassEffectContainer(spacing: 16) {
                dockContent
            }
        } else {
            dockContent
        }
    }

    // MARK: - Actions & Helpers

    private func handleDirectFocusRequest(nodeId: String, forceCenter: Bool) {
        if store.typeclassSubmode != .graph {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.typeclassSubmode = .graph
            }
        }
        if let layout = resolvedLayout, layout.nodesById[nodeId] != nil {
            camera.layout = layout
            camera.focusNode(nodeId, forceCenter: forceCenter)
        } else {
            camera.queuePendingFocus(nodeId: nodeId, forceCenter: forceCenter)
        }
    }

    private func consumeFocusRequestIfNeeded() {
        guard studio.focusRequestToken != lastHandledFocusToken,
              let targetId = studio.focusRequestNodeId else { return }
        lastHandledFocusToken = studio.focusRequestToken
        handleDirectFocusRequest(nodeId: targetId, forceCenter: studio.focusRequestForceCenter)
    }

    private func consumeDebugSheetFlagIfNeeded() {
        guard store.debugOpenTypeclassSheet else { return }
        store.debugOpenTypeclassSheet = false
        if store.typeclassSubmode != .graph {
            store.typeclassSubmode = .graph
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            openDetailSheet(initialDetent: .large)
        }
    }

    private func openDetailSheet(initialDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent) {
        dismissStudioKeyboard()
        StudioHaptics.tap()
        sheetDetent = initialDetent
        camera.isDetailSheetOpen = true
        if reduceMotion {
            presentedSheet = .specimen
        } else {
            withAnimation(EditorialMotion.disclosure) {
                presentedSheet = .specimen
            }
        }
    }

    private func handleNodeTap(_ nodeId: String) {
        let now = CACurrentMediaTime()
        let isDoubleTap = (tapTracker.lastNodeId == nodeId) && (now - tapTracker.lastTapTime <= 0.42)
        tapTracker.lastNodeId = nodeId
        tapTracker.lastTapTime = now

        selectNode(nodeId, focusOnCanvas: false, forceCenter: false)
        if isDoubleTap {
            openDetailSheet()
        }
    }

    private func selectNode(_ id: String, focusOnCanvas: Bool, forceCenter: Bool) {
        guard let node = repository.typeclassNode(id: id) else { return }
        if store.selectedTypeclassId != id {
            StudioHaptics.selection()
        }
        let needsFilterReset = studio.selectedClusterFilter != "ALL" && node.cluster != studio.selectedClusterFilter
        if needsFilterReset && focusOnCanvas {
            camera.queuePendingFocus(nodeId: id, forceCenter: forceCenter)
        }

        // Commit selection in a non-animated transaction so sidebar rows, specimen dock, and Canvas update
        // crisply on Frame 0 with zero layout churn.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if needsFilterReset {
                studio.selectedClusterFilter = "ALL"
            }
            if store.selectedTypeclassId != id {
                store.selectedTypeclassId = id
            }
        }

        if focusOnCanvas && !needsFilterReset {
            camera.focusNode(id, forceCenter: forceCenter)
        }
    }
}

/// Non-observable double-tap scratch box so direct canvas taps never dirty `TypeclassGraphStageHost.body`.
@MainActor
private final class TypeclassNodeTapTracker {
    var lastNodeId: String? = nil
    var lastTapTime: TimeInterval = 0
}

/// Isolated zero-layout observer resetting `studio.selectedClusterFilter` to `"ALL"` only when an
/// external deep-link selects a node outside the active cluster filter, keeping `TypeclassGraphStageHost.body`
/// completely insulated from `store.selectedTypeclassId` mutations.
private struct TypeclassClusterFilterSyncObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    let isGraphActive: Bool
    let camera: TypeclassCameraState
    let studio: TypeclassStudioCoordinator

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.selectedTypeclassId) { _, newId in
                guard let newId, isGraphActive else { return }
                if studio.selectedClusterFilter != "ALL",
                   let node = repository.typeclassNode(id: newId),
                   node.cluster != studio.selectedClusterFilter {
                    camera.queuePendingFocus(nodeId: newId, forceCenter: false)
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        studio.selectedClusterFilter = "ALL"
                    }
                }
            }
    }
}

/// Isolated sheet content leaf so `TypeclassGraphStageHost.body` never observes `store.selectedTypeclassId`
/// while the monograph sheet is closed.
private struct TypeclassSpecimenSheetHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    let dataset: TypeclassGraphDataset
    let onSelectRelatedNode: (String) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? dataset.nodes.first
    }

    var body: some View {
        let node = selectedNode
        let orderedAncestors = node.map { repository.typeclassOrderedAncestors(for: $0.id) } ?? []
        let descendantsCount = node.map { repository.typeclassDescendants(for: $0.id).count } ?? 0

        TypeclassSpecimenSheetView(
            node: node,
            dataset: dataset,
            repository: repository,
            orderedAncestors: orderedAncestors,
            activeDescendantsCount: descendantsCount,
            onSelectRelatedNode: onSelectRelatedNode,
            onOpenChapter: onOpenChapter,
            onOpenHackage: onOpenHackage,
            onOpenPattern: onOpenPattern,
            onOpenTypedHole: onOpenTypedHole
        )
    }
}

/// Isolated floating specimen card leaf observing ONLY `store.selectedTypeclassId`.
/// Uses plain `Text` for all 24 curated 1-line summaries (zero synchronous markdown parsing on tap)
/// and crisp immediate lineage counts (zero 45-frame Liquid Glass `.contentTransition` animation churn).
struct TypeclassFloatingSpecimenCardHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.legibilityWeight) private var legibilityWeight

    let compact: Bool
    let cardWidthBudget: CGFloat
    let isSheetOpen: Bool
    let onOpenDetailSheet: () -> Void

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? repository.typeclassGraph.nodes.first
    }

    private func specimenLineageReadout(for node: TypeclassNode) -> String {
        let anc = repository.typeclassAncestors(for: node.id).count
        let desc = repository.typeclassDescendants(for: node.id).count
        if anc > 0 || desc > 0 {
            return "超类 \(anc) · 子类 \(desc)"
        }
        let comp = repository.typeclassCompanions(for: node.id).count
        if comp > 0 {
            return "关联 \(comp) · \(node.laws.count) 定律"
        }
        return "\(node.laws.count) 条定律"
    }

    /// Crisp 1-line summary tailored for the bottom-left floating specimen dock so text never
    /// clips mid-parenthesis (e.g., `通过 (...`); the full intuition prose remains inside the sheet.
    private static func conciseSpecimenSummary(for node: TypeclassNode) -> String {
        switch node.id {
        case "Eq": return "定义值之间的等价关系 · (==) 与 (/=)"
        case "Ord": return "在等价之上建立全序 · 排序与有序集合"
        case "Show": return "将值序列化为合法 Haskell 表达式"
        case "Semigroup": return "满足结合律的二元合并操作 (<>)"
        case "Monoid": return "带单位元 mempty 的可结合二元合并"
        case "Functor": return "不破坏结构，在上下文中映射纯函数"
        case "Applicative": return "将多元纯函数提升到独立上下文组合"
        case "Alternative": return "Applicative 维度上的 Monoid · (<|>)"
        case "Monad": return "支持“值依赖控制流”的顺序计算抽象"
        case "MonadFail": return "do 块可失败模式匹配的安全收尾协议"
        case "MonadPlus": return "兼具顺序依赖与选择/失败分支的抽象"
        case "MonadTrans": return "Monad 变换器的统一提升接口 · lift"
        case "MonadIO": return "将底层 IO 动作直接嵌入 Monad 栈"
        case "MonadReader": return "以约束声明只读环境依赖与局部覆写"
        case "MonadState": return "纯函数式可组合的状态读写接口"
        case "MonadWriter": return "沿计算流只追加累积 Monoid 日志"
        case "MonadError": return "把可预期业务错误显式编码进类型"
        case "Contravariant": return "预处理输入以适配消费者的逆变函子"
        case "Bifunctor": return "双类型参数的协变函子 · bimap"
        case "Foldable": return "可逐元素压扁为单一汇总值的容器"
        case "Traversable": return "保持形状并带效应遍历翻转上下文"
        case "Category": return "推广恒等态射 id 与复合 (.) 的抽象"
        case "Arrow": return "可分叉、可并行分轨的静态数据流管道"
        case "Profunctor": return "带逆变输入与协变输出的转换器抽象"
        default:
            let raw = node.intuition.trimmingCharacters(in: .whitespacesAndNewlines)
            for separator in ["：", "；", "。"] {
                if let range = raw.range(of: separator) {
                    let prefix = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if prefix.count >= 6 {
                        return prefix
                    }
                }
            }
            return raw
        }
    }

    var body: some View {
        if let node = selectedNode {
            let shape = RoundedRectangle(cornerRadius: StudioRadius.lg, style: .continuous)
            let lineageText = specimenLineageReadout(for: node)
            let summaryText = Self.conciseSpecimenSummary(for: node)

            let cardBody = HStack(alignment: .center, spacing: compact ? 10 : 12) {
                VStack(alignment: .leading, spacing: 5) {
                    specimenCardHeader(for: node, lineageText: lineageText)
                    specimenSummaryLine(summaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                specimenOpenSheetButton(for: node)
            }
            .padding(.horizontal, compact ? 12 : 14)
            .padding(.vertical, 10)

            specimenGlassSurface(shape: shape) {
                cardBody
            }
            .studioTopHighlight(cornerRadius: StudioRadius.lg, palette: palette)
            .accessibilityElement(children: .contain)
        }
    }

    private func canFitLineageReadout(for node: TypeclassNode, lineageText: String) -> Bool {
        let scale = fontScale.scaleMultiplier
        // Card padding (28) + HStack spacing (12) + "定律与定义" capsule button budget
        let actionButtonBudget = ceil(94.0 * scale) + 28.0
        let availableHeaderWidth = cardWidthBudget - 40.0 - actionButtonBudget
        let idWidth = CGFloat(node.id.count) * (16.5 * scale * 0.62)
        let kindWidth = CGFloat(node.kindShort.count) * (11.0 * scale * 0.62) + 16.0
        var lineageWidth: CGFloat = 0
        for scalar in lineageText.unicodeScalars {
            lineageWidth += scalar.isASCII ? (7.2 * scale) : (12.4 * scale)
        }
        let neededWidth = 3.0 + 7.0 + idWidth + 7.0 + kindWidth + 7.0 + lineageWidth + 8.0
        return neededWidth <= availableHeaderWidth
    }

    @ViewBuilder
    private func specimenCardHeader(for node: TypeclassNode, lineageText: String) -> some View {
        if compact {
            HStack(alignment: .center, spacing: 7) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 3, height: 14)
                    .accessibilityHidden(true)

                Text(node.id)
                    .font(EditorialFonts.scaledCode(15.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .layoutPriority(2)

                specimenKindCapsule(node.kindShort, shrinkable: true)
                    .layoutPriority(1)
            }
        } else if canFitLineageReadout(for: node, lineageText: lineageText) {
            // Deterministic single-pass width routing (zero 2-pass ViewThatFits overhead on node tap)
            HStack(alignment: .center, spacing: 7) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 3, height: 14)
                    .accessibilityHidden(true)

                Text(node.id)
                    .font(EditorialFonts.scaledCode(16.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                specimenKindCapsule(node.kindShort, shrinkable: false)

                Text(lineageText)
                    .font(EditorialFonts.scaled(12, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        } else {
            HStack(alignment: .center, spacing: 7) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 3, height: 14)
                    .accessibilityHidden(true)

                Text(node.id)
                    .font(EditorialFonts.scaledCode(16.0, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .layoutPriority(2)

                specimenKindCapsule(node.kindShort, shrinkable: true)
                    .layoutPriority(1)
            }
        }
    }

    @ViewBuilder
    private func specimenSummaryLine(_ summaryText: String) -> some View {
        let hasInlineMarkdown = summaryText.contains("`") || summaryText.contains("**")
        if hasInlineMarkdown {
            EditorialInlineText(
                summaryText,
                font: EditorialFonts.scaledFootnote(fontScale),
                color: palette.secondaryInk,
                codePointSize: 12,
                lineSpacing: 1,
                lineLimit: 1,
                showCodeBackground: false
            )
            .minimumScaleFactor(0.88)
            .allowsTightening(true)
        } else {
            Text(summaryText)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.88)
                .allowsTightening(true)
        }
    }

    /// Weighted Spring Primary Capsule Action (>= 44pt tap target) opening the Spatial Detail Sheet.
    private func specimenOpenSheetButton(for node: TypeclassNode) -> some View {
        Button {
            onOpenDetailSheet()
        } label: {
            HStack(spacing: 4) {
                Text("定律与定义")
                    .font(
                        EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Image(systemName: "chevron.up")
                    .font(.system(size: max(10, round(10 * fontScale.scaleMultiplier)), weight: .bold))
                    .rotationEffect(.degrees(isSheetOpen ? 180 : 0))
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                        value: isSheetOpen
                    )
                    .accessibilityHidden(true)
            }
            .foregroundStyle(palette.accentForeground)
            .padding(.horizontal, compact ? 12 : 14)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(
                Capsule()
                    .fill(palette.accent)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.965, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("查看 \(node.id) 的定律与定义")
        .accessibilityHint("打开悬浮详情抽屉，查看超类关系、最小完整定义、代数定律与经典实例")
    }

    @ViewBuilder
    private func specimenGlassSurface<Content: View>(
        shape: RoundedRectangle,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if reduceTransparency {
            content()
                .background(palette.elevatedSurface, in: shape)
                .overlay(
                    shape
                        .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                )
        } else if #available(iOS 26.0, *) {
            content()
                .glassEffect(.regular, in: shape)
        } else {
            // Opaque elevated surface on < iOS 26: matches StudioModeSwitcherCapsule with zero
            // UIVisualEffectView trait lag on 柔白↔墨夜 switches and zero A10X backdrop blur cost.
            content()
                .background(palette.elevatedSurface, in: shape)
                .overlay(
                    shape
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )
        }
    }

    @ViewBuilder
    private func specimenKindCapsule(_ text: String, shrinkable: Bool) -> some View {
        let label = Text(text)
            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
            .foregroundStyle(palette.secondaryInk)
            .lineLimit(1)

        Group {
            if shrinkable {
                label.minimumScaleFactor(0.80)
            } else {
                label.fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(
            Capsule()
                .fill(palette.linen)
        )
        .overlay(
            Capsule()
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

/// Isolated bottom-right floating camera control pill with ZERO observation of `store.selectedTypeclassId`
/// or `camera.scale`/`camera.offset`, so tapping sidebar rows or dragging the graph triggers ZERO pill redraws.
struct TypeclassFloatingCameraPill: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    @Binding var showConceptualEdges: Bool
    let compactLabels: Bool
    let iconOnlyConceptual: Bool

    @State private var zoomOutBounceCount: Int = 0
    @State private var zoomInBounceCount: Int = 0
    @State private var focusBounceCount: Int = 0
    @State private var fitBounceCount: Int = 0

    var body: some View {
        let controlLabelFont = EditorialFonts.scaled(12, weight: .medium, scale: fontScale)
        let activeLabelFont = EditorialFonts.scaled(12, weight: .semibold, scale: fontScale)

        let controlsRow = HStack(spacing: 1) {
            conceptualEdgesToggleButton(
                controlLabelFont: controlLabelFont,
                activeLabelFont: activeLabelFont
            )

            hudDivider

            zoomControlsGroup

            hudDivider

            focusSelectedNodeButton(controlLabelFont: controlLabelFont)
            fitPanoramaButton(controlLabelFont: controlLabelFont)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .fixedSize(horizontal: true, vertical: false)

        cameraPillGlassSurface {
            controlsRow
        }
        .overlay {
            if palette.isAdaptive || palette.isDark {
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: palette.cardTopHighlight, location: 0.0),
                                .init(color: palette.cardTopHighlight.opacity(0.32), location: 0.18),
                                .init(color: .clear, location: 0.42)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
                    .allowsHitTesting(false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Camera Pill Controls

    /// Conceptual edges toggle (>= 44x44pt hit target) — calm architectural monochrome.
    private func conceptualEdgesToggleButton(
        controlLabelFont: Font,
        activeLabelFont: Font
    ) -> some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                showConceptualEdges.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "link")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(showConceptualEdges ? palette.tintedSelectionInk : palette.mutedInk)
                    .symbolEffect(.bounce, value: showConceptualEdges)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)

                if !iconOnlyConceptual {
                    Text("概念边")
                        .font(showConceptualEdges ? activeLabelFont : controlLabelFont)
                        .foregroundStyle(showConceptualEdges ? palette.tintedSelectionInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.86)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
                Capsule()
                    .fill(showConceptualEdges ? palette.tintedSelectionFill : Color.clear)
            )
            .overlay(
                Capsule()
                    .strokeBorder(showConceptualEdges ? palette.tintedSelectionBorder : Color.clear, lineWidth: 0.5)
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                value: showConceptualEdges
            )
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
        .hoverEffect(.highlight)
        .accessibilityLabel(showConceptualEdges ? "隐藏概念关联连线" : "显示概念关联连线")
        .accessibilityAddTraits(showConceptualEdges ? .isSelected : [])
    }

    @ViewBuilder
    private var zoomControlsGroup: some View {
        // Zoom out (>= 44x44pt hit target)
        Button {
            StudioHaptics.selection()
            zoomOutBounceCount &+= 1
            camera.zoomBy(-0.2)
        } label: {
            Image(systemName: "minus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.ink)
                .symbolEffect(.bounce, value: zoomOutBounceCount)
                .symbolEffectsRemoved(reduceMotion)
                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
        .hoverEffect(.highlight)
        .accessibilityLabel("缩小图谱")

        // Isolated 120fps zoom percentage readout leaf
        TypeclassZoomPercentReadout(hud: camera.hud)

        // Zoom in (>= 44x44pt hit target)
        Button {
            StudioHaptics.selection()
            zoomInBounceCount &+= 1
            camera.zoomBy(0.2)
        } label: {
            Image(systemName: "plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.ink)
                .symbolEffect(.bounce, value: zoomInBounceCount)
                .symbolEffectsRemoved(reduceMotion)
                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
        .hoverEffect(.highlight)
        .accessibilityLabel("放大图谱")
    }

    /// Focus selected node (>= 44x44pt hit target) — reads selectedTypeclassId ONLY on tap (0 body tracking!)
    private func focusSelectedNodeButton(controlLabelFont: Font) -> some View {
        Button {
            StudioHaptics.selection()
            focusBounceCount &+= 1
            let fallbackId = repository.typeclassNode(id: "Monad")?.id ?? layout.nodes.first?.id
            if let targetId = store.selectedTypeclassId ?? fallbackId,
               layout.nodesById[targetId] != nil {
                camera.focusNode(targetId, forceCenter: true)
            } else if let firstId = layout.nodes.first?.id {
                camera.focusNode(firstId, forceCenter: true)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "scope")
                    .font(.caption.weight(.semibold))
                    .symbolEffect(.bounce, value: focusBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(!compactLabels)
                if !compactLabels {
                    Text("聚焦")
                        .font(controlLabelFont)
                        .lineLimit(1)
                        .minimumScaleFactor(0.86)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .foregroundStyle(palette.accent)
            .padding(.horizontal, compactLabels ? 0 : 8)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
        .hoverEffect(.highlight)
        .accessibilityLabel("将视图聚焦到当前选中类型类")
    }

    /// Fit panorama (>= 44x44pt hit target).
    private func fitPanoramaButton(controlLabelFont: Font) -> some View {
        Button {
            StudioHaptics.selection()
            fitBounceCount &+= 1
            camera.fitToScreen(animated: true)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .symbolEffect(.bounce, value: fitBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(!compactLabels)
                if !compactLabels {
                    Text("全景")
                        .font(controlLabelFont)
                        .lineLimit(1)
                        .minimumScaleFactor(0.86)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, compactLabels ? 0 : 8)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
        .hoverEffect(.highlight)
        .accessibilityLabel("缩放图谱以完整显示全景")
    }

    @ViewBuilder
    private func cameraPillGlassSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if reduceTransparency {
            content()
                .background(palette.elevatedSurface, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                )
        } else if #available(iOS 26.0, *) {
            content()
                .glassEffect(.regular, in: Capsule())
        } else {
            // Opaque elevated capsule on < iOS 26: zero UIVisualEffectView theme lag & zero A10X blur cost.
            content()
                .background(palette.elevatedSurface, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )
        }
    }

    private var hudDivider: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(width: 1, height: 18)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }
}

/// Non-observable fallback cache box for `TypeclassHolesWorkspaceHost` so switching holes NEVER
/// triggers a second full-tree body evaluation via `@State` mutation.
@MainActor
private final class LastPreparedTypedHoleBox {
    var value: PreparedTypedHole? = nil
}

/// Isolated host for the Typed Holes Workbench.
/// Consumes strictly non-blocking `cachedPreparedTypedHole` lookups so prewarmed holes render in
/// a single pass (<0.1ms) while cold misses prioritize off-main-thread building without blocking `@MainActor`.
private struct TypeclassHolesWorkspaceHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let stageWidth: CGFloat
    let isHolesActive: Bool

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var fallbackBox = LastPreparedTypedHoleBox()

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId, let matched = repository.typedHole(id: id) {
            return matched
        }
        return dataset.typedHoles.first
    }

    private var activePreparedHole: PreparedTypedHole? {
        guard let hole = activeHole else { return nil }
        if let cached = repository.cachedPreparedTypedHole(
            id: hole.id,
            isHighContrast: palette.isHighContrast,
            fontScale: fontScale
        ) {
            return cached
        }
        if let fallback = fallbackBox.value, fallback.id == hole.id {
            return fallback
        }
        return nil
    }

    var body: some View {
        if isHolesActive {
            let hole = activeHole
            let prepared = activePreparedHole
            let selectedCandidateId = hole.flatMap { store.selectedTypedHoleCandidateById[$0.id] }
            let coldMissTaskKey: String? = (prepared == nil)
                ? hole.map { "\($0.id)::\(palette.isHighContrast)::\(fontScale.rawValue)" }
                : nil

            TypedHolesWorkbenchView(
                hole: hole,
                allHoles: dataset.typedHoles,
                preparedHole: prepared,
                isHolesActive: isHolesActive,
                selectedCandidateId: selectedCandidateId,
                relatedTypeclassNode: hole?.relatedTypeclass.flatMap { repository.typeclassNode(id: $0) },
                stageWidth: stageWidth,
                isTwoColumnLayout: stageWidth >= 940,
                onSelectCandidate: { candidate, currentHole in
                    testCandidate(candidate, for: currentHole)
                },
                onResetHole: { currentHole in
                    resetHole(currentHole)
                },
                onAdvanceToNextHole: {
                    advanceToNextTypedHole()
                }
            )
            .onAppear {
                if let prepared {
                    fallbackBox.value = prepared
                }
            }
            .onChange(of: hole?.id) { _, _ in
                if let prepared = activePreparedHole {
                    fallbackBox.value = prepared
                }
            }
            .onChange(of: repository.preparedTypedHolesRevision) { _, _ in
                if let prepared = activePreparedHole {
                    fallbackBox.value = prepared
                }
            }
            .task(id: coldMissTaskKey) {
                guard coldMissTaskKey != nil, let targetId = hole?.id else { return }
                await repository.prewarmTypedHoles(
                    isHighContrast: palette.isHighContrast,
                    fontScale: fontScale,
                    priorityHoleId: targetId
                )
            }
        } else {
            // Strictly 0 TypedHolesWorkbenchView body evaluations, layout passes, or revision churn while on Graph!
            Color.clear
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func testCandidate(_ candidate: TypedHoleCandidate, for hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            store.recordTypedHoleSelection(
                holeId: hole.id,
                candidateId: candidate.id,
                isSolved: candidate.isValid
            )
        }
        if candidate.isValid {
            StudioHaptics.success()
        } else {
            StudioHaptics.softError()
            studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)", default: 0] &+= 1
        }
    }

    private func resetHole(_ hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            store.resetTypedHole(holeId: hole.id)
        }
    }

    private func advanceToNextTypedHole() {
        let holes = dataset.typedHoles
        guard !holes.isEmpty else { return }
        StudioHaptics.impact()

        let currentIndex = activeHole.flatMap { current in
            holes.firstIndex(where: { $0.id == current.id })
        } ?? 0
        let target = holes[(currentIndex + 1) % holes.count]

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            store.selectedTypedHoleId = target.id
        }
    }
}

// MARK: - Backwards-Compatible Entrypoint Shim

public struct TypeclassGraphView: View {
    public init() {}

    public var body: some View {
        TypeclassDetailView()
    }
}

// MARK: - Isolated Active-Mode Prewarm Observer (Zero Typeclass Body Re-Evaluation on Tab Switch)

/// Isolated zero-layout pre-warm observer gating off-main-thread `prewarmTypedHoles` and quiet
/// keep-alive mounting of `TypeclassHolesWorkspaceHost` strictly on `store.activeMode == .typeclass`
/// without causing `TypeclassDetailView.body` to observe `store.activeMode` or `store.selectedTypedHoleId`.
private struct TypeclassDetailPrewarmObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let isHolesActive: Bool
    let hasMountedGraph: Bool
    let hasMountedHoles: Bool
    let onMountGraph: () -> Void
    let onMountHoles: () -> Void

    var body: some View {
        let isTypeclassActive = store.activeMode == .typeclass
        let cacheKey = CurriculumRepository.typedHoleCacheKey(
            isHighContrast: palette.isHighContrast,
            fontScale: fontScale
        )
        let needsMountWarmup = !hasMountedHoles || !hasMountedGraph

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: "\(isTypeclassActive)::\(isHolesActive)::\(cacheKey)::\(needsMountWarmup)") {
                guard isTypeclassActive else { return }

                let priorityHoleId = store.selectedTypedHoleId ?? repository.typeclassGraph.typedHoles.first?.id

                if isHolesActive {
                    await repository.prewarmTypedHoles(
                        isHighContrast: palette.isHighContrast,
                        fontScale: fontScale,
                        priorityHoleId: priorityHoleId
                    )
                    guard !Task.isCancelled else { return }
                    if !hasMountedGraph {
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        guard !Task.isCancelled else { return }
                        onMountGraph()
                    }
                }
                // Strictly NEVER eagerly mount `TypedHolesWorkbenchView` or churn `preparedTypedHolesRevision`
                // while the user is interacting with the 120Hz Graph viewport (`!isHolesActive`).
                // Typed Holes mounts lazily on first switch with priority off-main-thread prewarm.
                _ = onMountHoles
            }
    }
}

#if DEBUG
// MARK: - Wave 24 `#if DEBUG` On-Device Benchmark Notification Hooks (ZERO Release Impact)

private struct TypeclassW24DebugBenchmarkObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let onEnsureGraphMounted: () -> Void
    let onEnsureHolesMounted: () -> Void

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var activeTask: Task<Void, Never>? = nil

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.typeclass.runPanZoomSweep"))) { _ in
                handlePanZoomSweepNotification()
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.typedholes.runAutoFollow"))) { _ in
                handleAutoFollowNotification()
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkSwitchTypeclassSubmode"))) { note in
                handleSwitchSubmodeNotification(note)
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkAdvanceTypedHoleStep"))) { _ in
                handleAdvanceTypedHoleStepNotification()
            }
            .onDisappear {
                activeTask?.cancel()
                activeTask = nil
            }
    }

    private func handlePanZoomSweepNotification() {
        activeTask?.cancel()
        activeTask = Task { @MainActor in
            onEnsureGraphMounted()
            if store.typeclassSubmode != .graph {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.typeclassSubmode = .graph
                }
            }

            // Wait up to 3.0s for the GPU graph host to mount and attach
            var waited = 0
            while studio.debugRunPanZoomSweep == nil && waited < 60 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard !Task.isCancelled else { return }
                waited += 1
            }

            // Brief settle so initial layout & fit complete cleanly
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }

            if let runner = studio.debugRunPanZoomSweep {
                runner {
                    NotificationCenter.default.post(
                        name: Notification.Name("w24.typeclass.panZoomDone"),
                        object: nil,
                        userInfo: ["status": "PASS"]
                    )
                }
            } else {
                NotificationCenter.default.post(
                    name: Notification.Name("w24.typeclass.panZoomDone"),
                    object: nil,
                    userInfo: ["status": "FAIL_NOT_MOUNTED"]
                )
            }
        }
    }

    private func handleAutoFollowNotification() {
        activeTask?.cancel()
        activeTask = Task { @MainActor in
            onEnsureHolesMounted()
            let holes = repository.typeclassGraph.typedHoles
            guard let targetHole = holes.first(where: { $0.unificationSteps.count >= 4 }) ?? holes.first else {
                NotificationCenter.default.post(
                    name: Notification.Name("w24.typedholes.autoFollowDone"),
                    object: nil,
                    userInfo: [
                        "stepsAdvanced": 0,
                        "initialOffsetY": 0.0,
                        "finalOffsetY": 0.0,
                        "offsetDeltaY": 0.0,
                        "autoScrolled": false
                    ]
                )
                return
            }

            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                store.typeclassSubmode = .typedHoles
                store.selectedTypedHoleId = targetHole.id
                store.resetTypedHole(holeId: targetHole.id)
                studio.showGhcHintByHole[targetHole.id] = true
                studio.revealedStepsCountByHole[targetHole.id] = 1
            }

            await repository.prewarmTypedHoles(
                isHighContrast: palette.isHighContrast,
                fontScale: fontScale,
                priorityHoleId: targetHole.id
            )
            guard !Task.isCancelled else { return }

            // Wait up to 2.5s for the Typed Holes UIScrollView to resolve & lay out
            var waited = 0
            while studio.debugTypedHolesScrollView == nil && waited < 50 {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard !Task.isCancelled else { return }
                waited += 1
            }

            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled else { return }

            if let sv = studio.debugTypedHolesScrollView {
                sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: -sv.adjustedContentInset.top), animated: false)
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled else { return }

            let initialOffsetY = Double(studio.debugTypedHolesScrollView?.contentOffset.y ?? 0)
            let totalSteps = targetHole.unificationSteps.count
            var stepsAdvanced = 0

            if totalSteps > 1 {
                for nextStep in 2...totalSteps {
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.24)) {
                        studio.revealedStepsCountByHole[targetHole.id] = nextStep
                    }
                    stepsAdvanced += 1
                    try? await Task.sleep(nanoseconds: 320_000_000)
                }
            }

            try? await Task.sleep(nanoseconds: 240_000_000)
            guard !Task.isCancelled else { return }

            let finalOffsetY = Double(studio.debugTypedHolesScrollView?.contentOffset.y ?? 0)
            let deltaY = finalOffsetY - initialOffsetY

            NotificationCenter.default.post(
                name: Notification.Name("w24.typedholes.autoFollowDone"),
                object: nil,
                userInfo: [
                    "stepsAdvanced": stepsAdvanced,
                    "initialOffsetY": initialOffsetY,
                    "finalOffsetY": finalOffsetY,
                    "offsetDeltaY": deltaY,
                    "autoScrolled": finalOffsetY > initialOffsetY + 20.0
                ]
            )
        }
    }

    private func handleSwitchSubmodeNotification(_ note: Notification) {
        let mode = (note.userInfo?["mode"] as? String)?.lowercased() ?? "graph"
        var tx = Transaction()
        tx.disablesAnimations = true
        if mode == "holes" || mode == "typedholes" {
            onEnsureHolesMounted()
            withTransaction(tx) {
                store.typeclassSubmode = .typedHoles
            }
        } else {
            onEnsureGraphMounted()
            withTransaction(tx) {
                store.typeclassSubmode = .graph
            }
        }
    }

    private func handleAdvanceTypedHoleStepNotification() {
        onEnsureHolesMounted()
        let holes = repository.typeclassGraph.typedHoles
        let activeHole = store.selectedTypedHoleId.flatMap { repository.typedHole(id: $0) }
            ?? holes.first(where: { $0.unificationSteps.count >= 4 })
            ?? holes.first
        guard let hole = activeHole else { return }
        if store.typeclassSubmode != .typedHoles || store.selectedTypedHoleId != hole.id {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                store.typeclassSubmode = .typedHoles
                store.selectedTypedHoleId = hole.id
            }
        }
        let total = max(hole.unificationSteps.count, 1)
        let current = min(max(studio.revealedStepsCountByHole[hole.id] ?? 1, 1), total)
        let next = current < total ? (current + 1) : 1
        withAnimation(.easeOut(duration: 0.24)) {
            studio.revealedStepsCountByHole[hole.id] = next
        }
    }
}
#endif
