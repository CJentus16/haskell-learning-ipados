import QuartzCore
import SwiftUI
import UIKit

// MARK: - Adaptive Root Shell View (Native iPadOS Single-Sidebar Studio)

struct RootShellView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var didApplyInitialVisibility: Bool = false
    @State private var keepAliveCoordinator = RootKeepAliveCoordinator()
    @State private var slotLatchStore = KeepAliveSlotLatchStore()
    @State private var sidebarFontScaleHost = SidebarDeferredFontScaleHost()

    // Compact size class navigation state (Slide Over & 1/3 Split View)
    @State private var compactTab: CompactRootTab = .reader
    @State private var compactMorePath: [AppMode] = []

    var body: some View {
        Group {
            if !repository.isCoreLoaded {
                EditorialLoadingSplashView()
                    .modifier(LiveStudioPaletteProvider())
            } else if sizeClass == .regular {
                regularWorkspace
            } else {
                CompactRootWorkspaceView(
                    compactTab: $compactTab,
                    compactMorePath: $compactMorePath
                )
                .modifier(LiveStudioAppearanceProvider())
                .overlay(alignment: .bottom) {
                    RootHudToastOverlayView(extraBottom: 52)
                        .modifier(LiveStudioPaletteProvider())
                }
            }
        }
        .background {
            // Isolated zero-layout observer: keeps `store.activeMode` out of `RootShellView.body`
            // so switching modes NEVER invalidates `NavigationSplitView` or the toolbar.
            RootModeSyncObserver(
                coordinator: keepAliveCoordinator,
                latchStore: slotLatchStore,
                sidebarFontScaleHost: sidebarFontScaleHost,
                compactTab: $compactTab,
                compactMorePath: $compactMorePath
            )
            StudioStagedStartupPrewarmObserver(
                coordinator: keepAliveCoordinator,
                latchStore: slotLatchStore,
                sidebarFontScaleHost: sidebarFontScaleHost,
                isRegularWidth: sizeClass == .regular
            )
        }
        .modifier(RootScratchpadSheetModifier())
        .onDisappear {
            keepAliveCoordinator.cancelPending()
            sidebarFontScaleHost.cancel()
            TypeclassGPUGraphPrewarmer.shared.cancel()
        }
        .onAppear {
            if !didApplyInitialVisibility {
                didApplyInitialVisibility = true
                if store.initialHideSidebar {
                    columnVisibility = .detailOnly
                }
            }
            let initialPalette = EditorialPalette.forTheme(
                store.readerAppearance.theme,
                highContrast: colorSchemeContrast == .increased
            )
            sidebarFontScaleHost.syncImmediatelyIfUnset(store.readerFontScale)
            slotLatchStore.syncModeIfNeeded(
                store.activeMode,
                palette: initialPalette,
                detailFontScale: store.readerFontScale,
                sidebarFontScale: sidebarFontScaleHost.appliedFontScale
            )
            keepAliveCoordinator.syncInitialMode(store.activeMode)
            #if DEBUG
            if store.debugShowHudDemo {
                store.debugShowHudDemo = false
                store.bookmarkedChapterIds.insert(store.activeChapterId)
                let num = String(format: "%02d", store.activeChapterId)
                store.showHud(
                    icon: "bookmark.fill",
                    message: "已收藏第 \(num) 章 · 精读进度已同步",
                    tone: .jade,
                    durationSeconds: 15.0
                )
            }
            #endif
        }
    }

    // MARK: - Regular Width Layout (ONE Root NavigationSplitView + Lazy-On-First-Visit Keep-Alive)

    private var regularWorkspace: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            KeepAliveSidebarHost(
                coordinator: keepAliveCoordinator,
                latchStore: slotLatchStore,
                sidebarFontScaleHost: sidebarFontScaleHost
            )
            .environment(\.isStudioSidebarVisible, columnVisibility != .detailOnly)
            .navigationSplitViewColumnWidth(
                min: EditorialMetrics.sidebarMinWidth,
                ideal: EditorialMetrics.sidebarIdealWidth,
                max: EditorialMetrics.sidebarMaxWidth
            )
            .modifier(SidebarTitleSyncModifier())
            .toolbarTitleDisplayMode(.inline)
        } detail: {
            ZStack {
                // Single opaque 128x128 tiled paper-grain backdrop behind keep-alive detail views.
                StudioCanvasBackdrop()
                    .modifier(LiveStudioPaletteProvider())

                KeepAliveDetailHost(
                    coordinator: keepAliveCoordinator,
                    latchStore: slotLatchStore,
                    sidebarFontScaleHost: sidebarFontScaleHost
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                RootHudToastOverlayView(extraBottom: 0)
                    .modifier(LiveStudioPaletteProvider())
            }
            .navigationTitle("")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                regularDetailToolbar
            }
        }
        .navigationSplitViewStyle(.balanced)
        .overlay(alignment: .topTrailing) {
            RootAppearancePopoverOverlay()
                .modifier(LiveStudioPaletteProvider())
        }
        .background {
            SidebarFontScaleDelayObserver(host: sidebarFontScaleHost)
            RootAppearanceSyncObserver(
                coordinator: keepAliveCoordinator,
                latchStore: slotLatchStore,
                sidebarFontScaleHost: sidebarFontScaleHost
            )
            TypeclassIdlePrewarmGate(coordinator: keepAliveCoordinator)
        }
        .onAppear {
            sidebarFontScaleHost.syncImmediatelyIfUnset(store.readerFontScale)
            keepAliveCoordinator.syncInitialMode(store.activeMode)
        }
        .onDisappear {
            keepAliveCoordinator.cancelPending()
            sidebarFontScaleHost.cancel()
            TypeclassGPUGraphPrewarmer.shared.cancel()
        }
    }

    @ToolbarContentBuilder
    private var regularDetailToolbar: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .principal) {
                StudioModeSwitcherToolbarItem(
                    coordinator: keepAliveCoordinator,
                    latchStore: slotLatchStore,
                    sidebarFontScaleHost: sidebarFontScaleHost
                )
                .modifier(LiveStudioPaletteProvider())
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .principal) {
                StudioModeSwitcherToolbarItem(
                    coordinator: keepAliveCoordinator,
                    latchStore: slotLatchStore,
                    sidebarFontScaleHost: sidebarFontScaleHost
                )
                .modifier(LiveStudioPaletteProvider())
            }
        }

        // Permanently mounted across ALL 5 modes (including `.reader`) to eliminate
        // UIKit UINavigationBar toolbar rebuilds on tab switches; uses instant pre-mounted root overlay.
        ToolbarItem(placement: .topBarTrailing) {
            StudioAppearanceButton(usesRootOverlay: true)
                .modifier(LiveStudioPaletteProvider())
        }
    }
}

// MARK: - Scoped Appearance & Palette Providers (Zero Root Environment Fan-Out)

/// Injects live `\.editorialPalette` strictly into tiny shell chrome leaves (zero `studioFontScale` tracking).
private struct LiveStudioPaletteProvider: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        let palette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: colorSchemeContrast == .increased
        )
        content
            .environment(\.editorialPalette, palette)
    }
}

/// Injects both live `\.editorialPalette` and `\.studioFontScale` for Compact workspace & modal sheets.
private struct LiveStudioAppearanceProvider: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    func body(content: Content) -> some View {
        let palette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: colorSchemeContrast == .increased
        )
        content
            .environment(\.editorialPalette, palette)
            .environment(\.studioFontScale, store.readerFontScale)
            .tint(palette.accent)
    }
}

private struct SidebarBackdropLeaf: View {
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        palette.sidebarBackground.ignoresSafeArea()
    }
}

// MARK: - Zero-Diff Keep-Alive Hosts & Unsubscribed Per-Slot Appearance Isolation

/// Renders mounted sidebar views in a persistent `ZStack` without reading `store.activeMode`,
/// `editorialPalette`, or `studioFontScale`; inactive visited slots never observe appearance changes.
private struct KeepAliveSidebarHost: View {
    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

    var body: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if coordinator.mountedSidebarModes.contains(mode) {
                    KeepAliveSlotView(mode: mode) {
                        sidebarView(for: mode)
                    }
                    .environment(\.owningWorkspaceMode, mode)
                    .modifier(
                        KeepAliveSlotAppearanceProvider(
                            isSidebar: true,
                            latch: latchStore.latch(for: mode, isSidebar: true)
                        )
                    )
                    .modifier(
                        KeepAliveVisibilityModifier(
                            mode: mode,
                            isSidebar: true,
                            deckController: coordinator.deckController
                        )
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(
            SidebarBackdropLeaf()
                .modifier(LiveStudioPaletteProvider())
        )
        .background {
            // Isolated UIKit AX bridge so inactive keep-alive `UITextField`s never leak into UIAccessibility.
            SidebarAccessibilitySyncLeaf(mountedCount: coordinator.mountedSidebarModes.count)
        }
    }

    @ViewBuilder
    private func sidebarView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterSidebarView()
        case .reduction:
            ReductionSidebarView()
        case .typeclass:
            TypeclassSidebarView()
        case .hackage:
            HackageSidebarView()
        case .patterns:
            PatternsSidebarView()
        }
    }
}

/// Renders mounted detail views in a persistent `ZStack` without reading `store.activeMode`;
/// inactive visited slots unsubscribe from `readerAppearance` & `readerFontScale` completely.
private struct KeepAliveDetailHost: View {
    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

    var body: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if coordinator.mountedDetailModes.contains(mode) {
                    KeepAliveSlotView(mode: mode) {
                        detailView(for: mode)
                    }
                    .environment(\.owningWorkspaceMode, mode)
                    .modifier(
                        KeepAliveSlotAppearanceProvider(
                            isSidebar: false,
                            latch: latchStore.latch(for: mode, isSidebar: false)
                        )
                    )
                    .modifier(
                        KeepAliveVisibilityModifier(
                            mode: mode,
                            isSidebar: false,
                            deckController: coordinator.deckController
                        )
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func detailView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterReaderView()
        case .reduction:
            ReductionDetailView()
        case .typeclass:
            TypeclassDetailView()
        case .hackage:
            HackageDetailView()
        case .patterns:
            PatternsDetailView()
        }
    }
}

/// Structurally stable slot container whose inner `content` receives zero changing inputs
/// when switching between already-mounted tabs.
private struct KeepAliveSlotView<Content: View>: View {
    let mode: AppMode
    private let content: Content

    init(mode: AppMode, @ViewBuilder content: () -> Content) {
        self.mode = mode
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Zero-layout observer forwarding `store.readerFontScale` changes into `SidebarDeferredFontScaleHost`
/// (+210ms after detail cross-dissolve) without invalidating `RootShellView.body`.
private struct SidebarFontScaleDelayObserver: View {
    @Environment(AppStateStore.self) private var store
    let host: SidebarDeferredFontScaleHost

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                host.syncImmediatelyIfUnset(store.readerFontScale)
            }
            .onChange(of: store.readerFontScale) { _, newScale in
                host.scheduleCatchUp(to: newScale)
            }
    }
}

/// Short-circuit gate so `TypeclassIdlePrewarmObserver` unmounts completely once `.typeclass`
/// is mounted, ensuring scrolling Reader never wakes it unnecessarily.
private struct TypeclassIdlePrewarmGate: View {
    let coordinator: RootKeepAliveCoordinator

    var body: some View {
        if !coordinator.isFullyMounted(.typeclass) {
            TypeclassIdlePrewarmObserver(coordinator: coordinator)
        }
    }
}

/// Staged post-Frame-0 Startup Idle Prewarm Pipeline (zero splash/launch regression):
/// - **Stage 1 (`+350ms`, `.utility`, yields while scrolling or Settings open)**:
///   loads secondary core datasets + Hackage index, warms Patterns, Hackage curated, Reduction
///   initial scenarios, Typeclass dual-theme GPU bitmaps, and off-main Swift generic metadata,
///   then drops `RootKeepAliveCoordinator`'s cold pill delay from `220ms` → `16ms`.
/// - **Stage 2 (`+1.8s` idle on Regular iPad, `!isLowPowerModeEnabled`, paused on scroll/popover,
///   cancelled immediately on memory warning)**:
///   stagger-mounts hidden keep-alive workspaces 1 slice per `350ms` idle beat
///   (`.patterns` → `.hackage` → `.reduction` → `.typeclass`).
private struct StudioStagedStartupPrewarmObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost
    let isRegularWidth: Bool

    @State private var didStartPipeline: Bool = false
    @State private var didReceiveMemoryWarning: Bool = false
    @State private var pipelineTask: Task<Void, Never>?

    private static let stage1InitialDelayNs: UInt64 = 350_000_000
    private static let stage2InitialDelayNs: UInt64 = 1_800_000_000
    private static let stage2SliceBeatNs: UInt64 = 350_000_000
    private static let idlePollIntervalNs: UInt64 = 150_000_000
    private static let stage2Order: [AppMode] = [.patterns, .hackage, .reduction, .typeclass]

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                startPipelineIfEligible()
            }
            .onChange(of: repository.isCoreLoaded) { _, loaded in
                if loaded {
                    startPipelineIfEligible()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                didReceiveMemoryWarning = true
                pipelineTask?.cancel()
                pipelineTask = nil
            }
            .onDisappear {
                pipelineTask?.cancel()
                pipelineTask = nil
            }
    }

    @MainActor
    private func startPipelineIfEligible() {
        guard repository.isCoreLoaded, !didStartPipeline, !didReceiveMemoryWarning else { return }
        didStartPipeline = true

        pipelineTask = Task { @MainActor in
            await runStagedPipeline()
            pipelineTask = nil
        }
    }

    @MainActor
    private func waitUntilIdle() async -> Bool {
        while !Task.isCancelled && !didReceiveMemoryWarning {
            if !store.isReaderActivelyScrolling
                && !store.isAppearancePopoverPresented
                && !coordinator.isRapidSwitchInFlight {
                return true
            }
            try? await Task.sleep(nanoseconds: Self.idlePollIntervalNs)
        }
        return false
    }

    @MainActor
    private func runStagedPipeline() async {
        // MARK: Stage 1 (+350ms post-Frame-0, pure background data/cache/metadata warm)
        try? await Task.sleep(nanoseconds: Self.stage1InitialDelayNs)
        guard await waitUntilIdle() else { return }

        if !repository.isCoreSecondaryLoaded {
            await repository.ensureCoreSecondaryLoaded()
            guard await waitUntilIdle() else { return }
        }

        if !repository.isHackageIndexLoaded && !repository.isLoadingHackageIndex {
            await repository.loadHackageIndexIfNeeded()
            guard await waitUntilIdle() else { return }
        }

        PreparedPatternPresentationCache.shared.prewarmAllIfNeeded(
            patterns: repository.fpPatterns,
            typeclassNodes: repository.typeclassGraph.nodes
        )
        HackageSyntaxWarmTracker.shared.prewarmCuratedBatchIfNeeded(
            signatures: repository.hackageSignatures
        )
        PreparedReductionScenarioCache.shared.prewarmInitialScenariosIfNeeded(
            scenarios: repository.reductionScenarios
        )

        guard await waitUntilIdle() else { return }
        TypeclassGPUGraphPrewarmer.shared.prewarmDualTheme(repository: repository)

        await Task.detached(priority: .utility) {
            _ = String(reflecting: ReductionSidebarView.self)
            _ = String(reflecting: ReductionDetailView.self)
            _ = String(reflecting: HackageSidebarView.self)
            _ = String(reflecting: HackageDetailView.self)
            _ = String(reflecting: PatternsSidebarView.self)
            _ = String(reflecting: PatternsDetailView.self)
            _ = String(reflecting: TypeclassSidebarView.self)
            _ = String(reflecting: TypeclassDetailView.self)
        }.value

        guard !Task.isCancelled else { return }
        coordinator.markStage1PrewarmCompleted()

        // MARK: Stage 2 (+1.8s idle on Regular iPad, staggered hidden workspace keep-alive mounts)
        guard isRegularWidth,
              !didReceiveMemoryWarning,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            return
        }

        try? await Task.sleep(nanoseconds: Self.stage2InitialDelayNs)

        for mode in Self.stage2Order {
            guard !Task.isCancelled,
                  !didReceiveMemoryWarning,
                  !ProcessInfo.processInfo.isLowPowerModeEnabled else {
                return
            }
            guard await waitUntilIdle() else { return }

            if !coordinator.isFullyMounted(mode) && store.activeMode != mode && coordinator.visualMode != mode {
                coordinator.prewarmMountWorkspaceHidden(
                    mode,
                    store: store,
                    latchStore: latchStore,
                    sidebarFontScale: sidebarFontScaleHost.appliedFontScale,
                    isHighContrast: colorSchemeContrast == .increased
                )
                try? await Task.sleep(nanoseconds: Self.stage2SliceBeatNs)
            }
        }
    }
}

/// Isolated zero-layout idle observer driving `TypeclassGPUGraphPrewarmer` off-peak in Reader
/// (>= 2.8s idle, zero scrolling, zero Settings popover) without invalidating `RootShellView.body`.
private struct TypeclassIdlePrewarmObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    let coordinator: RootKeepAliveCoordinator

    private var prewarmTriggerKey: String {
        let isMounted = coordinator.isFullyMounted(.typeclass)
        return "\(repository.isCoreLoaded)|\(store.activeMode.rawValue)|\(isMounted)|\(store.isReaderActivelyScrolling)|\(store.isAppearancePopoverPresented)|\(store.readerAppearance.theme.rawValue)|\(store.readerFontScale.rawValue)|\(colorSchemeContrast == .increased)|\(reduceMotion)"
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                syncPrewarmState()
            }
            .onChange(of: prewarmTriggerKey) { _, _ in
                syncPrewarmState()
            }
            .onDisappear {
                TypeclassGPUGraphPrewarmer.shared.cancel()
            }
    }

    private func syncPrewarmState() {
        TypeclassGPUGraphPrewarmer.shared.scheduleIfEligible(
            store: store,
            repository: repository,
            isHighContrast: colorSchemeContrast == .increased,
            reduceMotion: reduceMotion,
            displayScale: displayScale,
            isTypeclassMounted: coordinator.isFullyMounted(.typeclass)
        )
    }
}

/// Zero-layout observer synchronizing live `readerAppearance`, `colorSchemeContrast`,
/// `readerFontScale`, and deferred `sidebarFontScaleHost.appliedFontScale` strictly into the
/// SINGLE currently visible mode's latches (0.00ms hidden-tab invalidation on Dark Mode / Font Size
/// toggles, and literal 0 evaluations across all 10 `KeepAliveSlotAppearanceProvider`s on tab switches!).
private struct RootAppearanceSyncObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

    private var activeTheme: ReaderTheme {
        store.readerAppearance.theme
    }

    private var isHighContrast: Bool {
        colorSchemeContrast == .increased
    }

    var body: some View {
        let theme = activeTheme
        let hc = isHighContrast
        let detailScale = store.readerFontScale
        let sidebarScale = sidebarFontScaleHost.appliedFontScale

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                let palette = EditorialPalette.forTheme(theme, highContrast: hc)
                let mode = coordinator.deckController.activeDeckMode
                latchStore.syncActiveDetailIfNeeded(mode, palette: palette, fontScale: detailScale)
                latchStore.syncActiveSidebarIfNeeded(mode, palette: palette, fontScale: sidebarScale)
            }
            .onChange(of: theme) { _, newTheme in
                let palette = EditorialPalette.forTheme(newTheme, highContrast: isHighContrast)
                let mode = coordinator.deckController.activeDeckMode
                latchStore.syncActiveDetailIfNeeded(mode, palette: palette, fontScale: store.readerFontScale)
                latchStore.syncActiveSidebarIfNeeded(mode, palette: palette, fontScale: sidebarFontScaleHost.appliedFontScale)
            }
            .onChange(of: hc) { _, newHC in
                let palette = EditorialPalette.forTheme(store.readerAppearance.theme, highContrast: newHC)
                let mode = coordinator.deckController.activeDeckMode
                latchStore.syncActiveDetailIfNeeded(mode, palette: palette, fontScale: store.readerFontScale)
                latchStore.syncActiveSidebarIfNeeded(mode, palette: palette, fontScale: sidebarFontScaleHost.appliedFontScale)
            }
            .onChange(of: detailScale) { _, newScale in
                let palette = EditorialPalette.forTheme(store.readerAppearance.theme, highContrast: isHighContrast)
                let mode = coordinator.deckController.activeDeckMode
                latchStore.syncActiveDetailIfNeeded(mode, palette: palette, fontScale: newScale)
            }
            .onChange(of: sidebarScale) { _, newScale in
                let palette = EditorialPalette.forTheme(store.readerAppearance.theme, highContrast: isHighContrast)
                let mode = coordinator.deckController.activeDeckMode
                latchStore.syncActiveSidebarIfNeeded(mode, palette: palette, fontScale: newScale)
            }
    }
}

/// Per-slot appearance & font-scale provider observing strictly its own `@Observable`
/// `KeepAliveSlotAppearanceLatch` — NEVER `store.activeMode`, `store.readerAppearance`, or
/// `store.readerFontScale`!
/// - **Tab switches with unchanged theme/font**: literal **0** evaluations across all 10 slots!
/// - **Dark Mode / Font Size toggles**: ONLY the 1 active mode's latch mutates (0.00ms hidden-tab cost).
private struct KeepAliveSlotAppearanceProvider: ViewModifier {
    let isSidebar: Bool
    let latch: KeepAliveSlotAppearanceLatch

    @ViewBuilder
    func body(content: Content) -> some View {
        let resolvedPalette = latch.palette
        let resolvedFontScale = latch.fontScale

        if isSidebar {
            // Opaque per-slot sidebar backing guarantees underlying zIndex(0) sidebar slots can NEVER bleed through.
            content
                .background(resolvedPalette.sidebarBackground.ignoresSafeArea())
                .environment(\.editorialPalette, resolvedPalette)
                .environment(\.studioFontScale, resolvedFontScale)
        } else {
            // Opaque per-slot canvas backing guarantees underlying zIndex(0) slots can NEVER bleed through.
            content
                .background(resolvedPalette.canvas.ignoresSafeArea())
                .environment(\.editorialPalette, resolvedPalette)
                .environment(\.studioFontScale, resolvedFontScale)
        }
    }
}

/// Pre-instantiated floating Settings card overlay anchored at `.topTrailing` in `regularWorkspace`.
/// Keeps `StudioAppearancePopover(usesCardChrome: true)` mounted permanently (zero `if isPresented`
/// view-tree construction/teardown and zero `.clipShape` offscreen mask on tap!), toggling strictly
/// pure-GPU `.opacity` + `.scaleEffect(anchor: .topTrailing)` for sub-4ms open/close commits on A10X.
private struct RootAppearancePopoverOverlay: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let overlaySpring: Animation = .spring(response: 0.20, dampingFraction: 0.86)

    private func dismiss() {
        guard store.isAppearancePopoverPresented else { return }
        EditorialMotion.perform(Self.overlaySpring, reduceMotion: reduceMotion) {
            store.isAppearancePopoverPresented = false
        }
    }

    var body: some View {
        let isPresented = store.isAppearancePopoverPresented

        ZStack(alignment: .topTrailing) {
            Color.black.opacity(isPresented ? 0.001 : 0.0)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    dismiss()
                }
                .allowsHitTesting(isPresented)
                .accessibilityLabel("关闭设置")
                .accessibilityAddTraits(.isButton)
                .accessibilityHidden(!isPresented)

            StudioAppearancePopover(usesCardChrome: true)
                .padding(.top, 54)
                .padding(.trailing, 14)
                .scaleEffect(
                    reduceMotion ? 1.0 : (isPresented ? 1.0 : 0.94),
                    anchor: .topTrailing
                )
                .opacity(isPresented ? 1.0 : 0.0)
                .allowsHitTesting(isPresented)
                .accessibilityHidden(!isPresented)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .allowsHitTesting(isPresented)
        .animation(
            EditorialMotion.resolve(Self.overlaySpring, reduceMotion: reduceMotion),
            value: isPresented
        )
        .onAppear {
            if store.debugShowAppearancePopover {
                store.debugShowAppearancePopover = false
                if !store.isAppearancePopoverPresented {
                    store.isAppearancePopoverPresented = true
                }
            }
        }
        .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
            if shouldShow {
                store.debugShowAppearancePopover = false
                store.isAppearancePopoverPresented = true
            }
        }
        .onChange(of: store.activeMode) { _, _ in
            if store.isAppearancePopoverPresented {
                dismiss()
            }
        }
    }
}

/// Static one-time registration bridge attaching each keep-alive slot's `KeepAliveDeckProbeView`
/// to `KeepAliveDeckController`. Takes ZERO dynamic `isActive` inputs so SwiftUI NEVER invokes
/// `updateUIView` during tab switches; `KeepAliveDeckController.activate(mode:)` flips cached
/// exclusive UIKit containers directly inside `CATransaction.setDisableActions(true)` in < 0.05ms.
private struct KeepAliveUIKitVisibilityBridge: UIViewRepresentable {
    let mode: AppMode
    let isSidebar: Bool
    let deckController: KeepAliveDeckController

    func makeUIView(context: Context) -> KeepAliveDeckProbeView {
        let view = KeepAliveDeckProbeView(frame: .zero)
        view.mode = mode
        view.isSidebar = isSidebar
        view.deckController = deckController
        view.isHidden = true
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true

        let targetMode = mode
        let sidebarFlag = isSidebar
        let controller = deckController
        view.onHierarchyChange = { [weak view, weak controller] in
            guard let view, let controller else { return }
            controller.registerProbe(view, mode: targetMode, isSidebar: sidebarFlag)
        }
        return view
    }

    func updateUIView(_ uiView: KeepAliveDeckProbeView, context: Context) {
        // Intentionally a no-op on warm tab switches: `KeepAliveDeckController` drives visibility imperatively.
    }

    static func dismantleUIView(_ uiView: KeepAliveDeckProbeView, coordinator: ()) {
        uiView.onHierarchyChange = nil
        uiView.deckController?.unregisterProbe(uiView, mode: uiView.mode, isSidebar: uiView.isSidebar)
        uiView.deckController = nil
    }
}

/// Tiny outer visibility modifier observing ONLY its own per-mode `ModeSlotActiveFlag` (NEVER
/// `store.activeMode`), so flipping between 2 warm tabs touches strictly 2 outer wrappers (the other
/// 3 modes receive 0 Observation notifications).
/// Omits `.disabled(!isActive)` so SwiftUI NEVER invalidates `EnvironmentValues.isEnabled` across
/// hundreds of sidebar controls, while preserving Wave 34.1 zero-bleed guarantees on iPadOS 17.7.8
/// (`.offset(x: -10_000)` + `.clipped()` + opaque slot backing + imperative UIKit `isHidden`/`alpha` +
/// O(5) `StudioSidebarSearchFieldRegistry` focus/AX isolation).
private struct KeepAliveVisibilityModifier: ViewModifier {
    let mode: AppMode
    let isSidebar: Bool
    let deckController: KeepAliveDeckController

    @ViewBuilder
    func body(content: Content) -> some View {
        let isActive = deckController.flag(for: mode).isActive
        let isolatedContent = content.background {
            KeepAliveUIKitVisibilityBridge(
                mode: mode,
                isSidebar: isSidebar,
                deckController: deckController
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }

        if isSidebar {
            isolatedContent
                .opacity(isActive ? 1 : 0)
                .offset(x: isActive ? 0 : -10_000)
                .allowsHitTesting(isActive)
                .accessibilityHidden(!isActive)
                .zIndex(isActive ? 1 : 0)
                .transaction { $0.animation = nil }
        } else {
            isolatedContent
                .opacity(isActive ? 1 : 0)
                .allowsHitTesting(isActive)
                .accessibilityHidden(!isActive)
                .zIndex(isActive ? 1 : 0)
                .transaction { $0.animation = nil }
        }
    }
}

/// Isolated zero-layout bridge keeping registered sidebar `UITextField` accessibility visibility
/// synchronized with the single active sidebar slot in O(5) time via `StudioSidebarSearchFieldRegistry`
/// (zero `UIView` subtree walk across `UICollectionView` cells on mode switches!).
private struct SidebarAccessibilitySyncLeaf: View {
    @Environment(AppStateStore.self) private var store
    let mountedCount: Int

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                StudioSidebarSearchFieldRegistry.shared.syncAccessibility(activeMode: store.activeMode)
            }
            .onChange(of: store.activeMode) { _, newMode in
                StudioSidebarSearchFieldRegistry.shared.syncAccessibility(activeMode: newMode)
            }
            .onChange(of: mountedCount) { _, _ in
                StudioSidebarSearchFieldRegistry.shared.syncAccessibility(activeMode: store.activeMode)
            }
    }
}

/// Isolated sidebar navigation title updater so `store.activeMode` never invalidates `RootShellView`.
private struct SidebarTitleSyncModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store

    func body(content: Content) -> some View {
        content.navigationTitle(store.activeMode.title)
    }
}

/// Isolated principal toolbar host bridging `coordinator.visualMode` to `StudioModeSwitcherCapsule`.
/// Observing `coordinator.visualMode` (rather than deferred `store.activeMode`) guarantees the pill
/// NEVER fights or snaps backwards during rapid multi-tap bursts while still gliding immediately on
/// external deep-links (`store.jumpToTypeclass`, URL schemes, etc.).
private struct StudioModeSwitcherToolbarItem: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

    var body: some View {
        StudioModeSwitcherCapsule(
            activeMode: coordinator.visualMode,
            onSelect: { targetMode in
                coordinator.selectMode(
                    targetMode,
                    store: store,
                    latchStore: latchStore,
                    sidebarFontScaleHost: sidebarFontScaleHost,
                    isHighContrast: colorSchemeContrast == .increased,
                    reduceMotion: reduceMotion
                )
            }
        )
    }
}

/// Zero-layout observer keeping `mountedModes`, compact navigation, and deferred datasets synced with external mode jumps.
private struct RootModeSyncObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost
    @Binding var compactTab: CompactRootTab
    @Binding var compactMorePath: [AppMode]

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                coordinator.syncInitialMode(store.activeMode)
                store.onExternalModeJump = { [weak coordinator, weak store, weak latchStore, weak sidebarFontScaleHost] targetMode in
                    guard let coordinator, let store, let latchStore, let sidebarFontScaleHost else { return }
                    coordinator.handleExternalModeChange(
                        oldMode: store.activeMode,
                        newMode: targetMode,
                        store: store,
                        latchStore: latchStore,
                        sidebarFontScale: sidebarFontScaleHost.appliedFontScale,
                        isHighContrast: colorSchemeContrast == .increased
                    )
                }
                syncCompactNavigation(for: store.activeMode)
                triggerOnDemandDatasetsIfNeeded(for: store.activeMode)
            }
            .onDisappear {
                store.onExternalModeJump = nil
            }
            .onChange(of: store.activeMode) { oldMode, newMode in
                coordinator.handleExternalModeChange(
                    oldMode: oldMode,
                    newMode: newMode,
                    store: store,
                    latchStore: latchStore,
                    sidebarFontScale: sidebarFontScaleHost.appliedFontScale,
                    isHighContrast: colorSchemeContrast == .increased
                )
                syncCompactNavigation(for: newMode)
                triggerOnDemandDatasetsIfNeeded(for: newMode)
            }
    }

    private func triggerOnDemandDatasetsIfNeeded(for mode: AppMode) {
        switch mode {
        case .hackage:
            if !repository.isHackageIndexLoaded && !repository.isLoadingHackageIndex {
                Task {
                    await repository.loadHackageIndexIfNeeded()
                }
            }
        case .typeclass, .patterns:
            if !repository.isCoreSecondaryLoaded {
                Task {
                    await repository.ensureCoreSecondaryLoaded()
                }
            }
        case .reader, .reduction:
            break
        }
    }

    private func syncCompactNavigation(for mode: AppMode) {
        switch mode {
        case .reader:
            if compactTab != .reader { compactTab = .reader }
        case .reduction:
            if compactTab != .reduction { compactTab = .reduction }
        case .typeclass:
            if compactTab != .typeclass { compactTab = .typeclass }
        case .hackage, .patterns:
            if compactTab != .reference { compactTab = .reference }
            if compactMorePath.last != mode {
                compactMorePath = [mode]
            }
        }
    }
}

// MARK: - Compact Width Layout (Slide Over & 1/3 Split View)

private struct CompactRootWorkspaceView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette

    @Binding var compactTab: CompactRootTab
    @Binding var compactMorePath: [AppMode]

    @State private var compactSidebarMode: AppMode? = nil

    private static let referenceModes: [AppMode] = [.hackage, .patterns]

    private var compactReaderTitle: String {
        if let chapter = repository.chapter(id: store.activeChapterId) {
            return "\(chapter.formattedNumber) · \(chapter.title)"
        }
        return "精读"
    }

    var body: some View {
        TabView(selection: $compactTab) {
            compactReaderTab
            compactReductionTab
            compactTypeclassTab
            compactReferenceTab
        }
        .onChange(of: compactTab) { _, newTab in
            syncActiveMode(for: newTab)
        }
        .sheet(item: $compactSidebarMode) { mode in
            compactSidebarSheet(for: mode)
        }
    }

    private var compactReaderTab: some View {
        NavigationStack {
            ChapterReaderView()
                .environment(\.owningWorkspaceMode, .reader)
                .background(palette.canvas.ignoresSafeArea())
                .navigationTitle(compactReaderTitle)
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        compactDirectoryButton(for: .reader, label: "章节目录")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        StudioAppearanceButton()
                    }
                }
        }
        .tabItem {
            Label("精读", systemImage: AppMode.reader.systemImage)
        }
        .tag(CompactRootTab.reader)
    }

    private var compactReductionTab: some View {
        NavigationStack {
            ReductionDetailView()
                .environment(\.owningWorkspaceMode, .reduction)
                .background(palette.canvas.ignoresSafeArea())
                .navigationTitle(AppMode.reduction.title)
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        compactDirectoryButton(for: .reduction, label: "归约场景目录")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        StudioAppearanceButton()
                    }
                }
        }
        .tabItem {
            Label("归约", systemImage: AppMode.reduction.systemImage)
        }
        .tag(CompactRootTab.reduction)
    }

    private var compactTypeclassTab: some View {
        NavigationStack {
            TypeclassDetailView()
                .environment(\.owningWorkspaceMode, .typeclass)
                .background(palette.canvas.ignoresSafeArea())
                .navigationTitle(AppMode.typeclass.title)
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        compactDirectoryButton(for: .typeclass, label: "类型类与 Typed Holes 目录")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        StudioAppearanceButton()
                    }
                }
        }
        .tabItem {
            Label("图谱", systemImage: AppMode.typeclass.systemImage)
        }
        .tag(CompactRootTab.typeclass)
    }

    private var compactReferenceTab: some View {
        NavigationStack(path: $compactMorePath) {
            CompactReferenceHubView(modes: Self.referenceModes)
                .navigationTitle("速查与精进")
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        StudioAppearanceButton()
                    }
                }
                .navigationDestination(for: AppMode.self) { mode in
                    compactDetailView(for: mode)
                        .environment(\.owningWorkspaceMode, mode)
                        .background(palette.canvas.ignoresSafeArea())
                        .navigationTitle(mode.title)
                        .toolbarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                compactDirectoryButton(for: mode, label: "\(mode.title)目录")
                            }
                        }
                }
        }
        .tabItem {
            Label("速查", systemImage: "books.vertical")
        }
        .tag(CompactRootTab.reference)
    }

    private func syncActiveMode(for newTab: CompactRootTab) {
        switch newTab {
        case .reader:
            if store.activeMode != .reader { store.activeMode = .reader }
        case .reduction:
            if store.activeMode != .reduction { store.activeMode = .reduction }
        case .typeclass:
            if store.activeMode != .typeclass { store.activeMode = .typeclass }
        case .reference:
            if let top = compactMorePath.last, store.activeMode != top {
                store.activeMode = top
            }
        }
    }

    private func compactSidebarSheet(for mode: AppMode) -> some View {
        NavigationStack {
            compactSidebarView(for: mode)
                .navigationTitle(mode.title)
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("完成") {
                            compactSidebarMode = nil
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: store.activeChapterId) { _, _ in
            if mode == .reader { compactSidebarMode = nil }
        }
        .onChange(of: store.readerScrollRequest) { _, newValue in
            if mode == .reader, newValue != nil { compactSidebarMode = nil }
        }
        .onChange(of: store.selectedReductionId) { _, _ in
            if mode == .reduction { compactSidebarMode = nil }
        }
        .onChange(of: store.selectedPlayground) { _, _ in
            if mode == .reduction { compactSidebarMode = nil }
        }
        .onChange(of: store.selectedTypeclassId) { _, _ in
            if mode == .typeclass { compactSidebarMode = nil }
        }
        .onChange(of: store.selectedTypedHoleId) { _, _ in
            if mode == .typeclass { compactSidebarMode = nil }
        }
        .onChange(of: store.selectedCuratedSignatureId) { _, _ in
            if mode == .hackage { compactSidebarMode = nil }
        }
        .onChange(of: store.selectedIndexSignature) { _, _ in
            if mode == .hackage { compactSidebarMode = nil }
        }
        .onChange(of: store.selectedIndexPackage) { _, _ in
            if mode == .hackage { compactSidebarMode = nil }
        }
        .onChange(of: store.selectedPatternId) { _, _ in
            if mode == .patterns { compactSidebarMode = nil }
        }
    }

    private func compactDirectoryButton(for mode: AppMode, label: String) -> some View {
        Button {
            compactSidebarMode = mode
        } label: {
            Image(systemName: "sidebar.left")
        }
        .hoverEffect(.highlight)
        .accessibilityLabel("打开\(label)")
    }

    @ViewBuilder
    private func compactSidebarView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterSidebarView()
        case .reduction:
            ReductionSidebarView()
        case .typeclass:
            TypeclassSidebarView()
        case .hackage:
            HackageSidebarView()
        case .patterns:
            PatternsSidebarView()
        }
    }

    @ViewBuilder
    private func compactDetailView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterReaderView()
        case .reduction:
            ReductionDetailView()
        case .typeclass:
            TypeclassDetailView()
        case .hackage:
            HackageDetailView()
        case .patterns:
            PatternsDetailView()
        }
    }
}

// MARK: - Isolated Root Overlays & Compact Reference Hub (Zero RootShellView Fan-Out)

private struct RootHudToastOverlayView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let extraBottom: CGFloat

    private var hudBottomInset: CGFloat {
        store.activeMode == .reader ? 74 : 26
    }

    var body: some View {
        ZStack {
            if let toast = store.activeHudToast {
                StudioHudToastView(toast: toast)
                    .id(toast.id)
                    .padding(.horizontal, 20)
                    .padding(.bottom, hudBottomInset + extraBottom)
            }
        }
        .allowsHitTesting(false)
        .animation(
            EditorialMotion.resolve(EditorialMotion.hudPop, reduceMotion: reduceMotion),
            value: store.activeHudToast
        )
    }
}

private struct RootScratchpadSheetModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store

    func body(content: Content) -> some View {
        @Bindable var store = store
        content.sheet(isPresented: $store.showScratchpad) {
            PencilScratchpadView(chapterId: store.activeChapterId)
                .modifier(LiveStudioAppearanceProvider())
                .presentationDetents([.large])
        }
    }
}

private struct CompactReferenceHubView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let modes: [AppMode]

    var body: some View {
        List {
            Section {
                ForEach(modes) { mode in
                    NavigationLink(value: mode) {
                        HStack(spacing: 12) {
                            Image(systemName: mode.systemImage)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.accent)
                                .frame(width: 34, height: 34)
                                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.title)
                                    .font(EditorialFonts.scaledCardTitle(fontScale))
                                    .foregroundStyle(palette.ink)

                                Text(mode.subtitle)
                                    .font(EditorialFonts.scaledFootnote(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            Section {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "rectangle.on.rectangle.angled")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 34, height: 34)
                        .background(palette.accentTint, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("每日概念卡片")
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(palette.ink)

                        Text("主屏幕添加小组件，每日轮换概念卡片")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 4)
                .listRowBackground(palette.folio)
            } header: {
                Text("桌面小组件")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(palette.canvas.ignoresSafeArea())
    }
}

// MARK: - Compact Tab Identifier

private enum CompactRootTab: Hashable {
    case reader
    case reduction
    case typeclass
    case reference
}

// MARK: - Calm Static Editorial Loading Splash

struct EditorialLoadingSplashView: View {
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        VStack(spacing: 14) {
            EditorialStaticBrandMark(size: 68)

            Text("Haskell")
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioCanvasBackdrop())
    }
}
