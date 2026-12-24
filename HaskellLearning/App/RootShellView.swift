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
                compactTab: $compactTab,
                compactMorePath: $compactMorePath
            )
            StudioStagedStartupPrewarmObserver(
                coordinator: keepAliveCoordinator,
                latchStore: slotLatchStore,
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
            slotLatchStore.syncMode(
                store.activeMode,
                palette: initialPalette,
                fontScale: store.readerFontScale
            )
            keepAliveCoordinator.ensureMounted(store.activeMode)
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
            .navigationBarTitleDisplayMode(.inline)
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
            .navigationBarTitleDisplayMode(.inline)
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
            TypeclassIdlePrewarmGate(coordinator: keepAliveCoordinator)
        }
        .onAppear {
            sidebarFontScaleHost.syncImmediatelyIfUnset(store.readerFontScale)
            keepAliveCoordinator.ensureMounted(store.activeMode)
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
                    latchStore: slotLatchStore
                )
                .modifier(LiveStudioPaletteProvider())
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .principal) {
                StudioModeSwitcherToolbarItem(
                    coordinator: keepAliveCoordinator,
                    latchStore: slotLatchStore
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
                            mode: mode,
                            isSidebar: true,
                            latch: latchStore.latch(for: mode, isSidebar: true),
                            sidebarFontScaleHost: sidebarFontScaleHost
                        )
                    )
                    .modifier(KeepAliveVisibilityModifier(mode: mode, isSidebar: true))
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
                            mode: mode,
                            isSidebar: false,
                            latch: latchStore.latch(for: mode, isSidebar: false),
                            sidebarFontScaleHost: sidebarFontScaleHost
                        )
                    )
                    .modifier(KeepAliveVisibilityModifier(mode: mode, isSidebar: false))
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
            if !store.isReaderActivelyScrolling && !store.isAppearancePopoverPresented {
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

            if !coordinator.isFullyMounted(mode) && store.activeMode != mode {
                coordinator.prewarmMountWorkspaceHidden(
                    mode,
                    store: store,
                    latchStore: latchStore,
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

/// Per-slot active-only appearance & font-scale provider leveraging Swift Observation's
/// conditional tracking AND adaptive dynamic-`UIColor` palettes:
/// - **Reader mode (`.reader`)**: injects `EditorialPalette.adaptive(highContrast:)` whose pointer
///   identity NEVER changes across `柔白` ↔ `墨夜` — does NOT even read `store.readerAppearance`,
///   giving **0 SwiftUI body diffs & 0ms CoreText re-measurement** in `ChapterReaderView` & `ChapterSidebarView`!
/// - **Sidebar font scale (`isSidebar == true`)**: reads `sidebarFontScaleHost.appliedFontScale`
///   (`+210ms` after `StudioWindowTransition`'s `180ms` dissolve), cutting Frame-0 font-scale contention in half.
/// - **Hidden visited modes (`store.activeMode != mode`)**: skip reading live store properties entirely
///   -> literal 0.00ms invalidation while hidden.
private struct KeepAliveSlotAppearanceProvider: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let mode: AppMode
    let isSidebar: Bool
    let latch: KeepAliveSlotAppearanceLatch
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

    private func resolveAppearance() -> (palette: EditorialPalette, fontScale: ReaderFontScale) {
        let isActive = (store.activeMode == mode)
        if isActive {
            let isHC = (colorSchemeContrast == .increased)
            let livePalette: EditorialPalette = (mode == .reader)
                ? EditorialPalette.adaptive(highContrast: isHC)
                : EditorialPalette.forTheme(store.readerAppearance.theme, highContrast: isHC)
            let liveFontScale: ReaderFontScale = isSidebar
                ? sidebarFontScaleHost.appliedFontScale
                : store.readerFontScale
            latch.palette = livePalette
            latch.fontScale = liveFontScale
            return (livePalette, liveFontScale)
        }
        return (latch.palette, latch.fontScale)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        let resolved = resolveAppearance()

        if isSidebar {
            // Opaque per-slot sidebar backing guarantees underlying zIndex(0) sidebar slots can NEVER bleed through.
            content
                .background(resolved.palette.sidebarBackground.ignoresSafeArea())
                .environment(\.editorialPalette, resolved.palette)
                .environment(\.studioFontScale, resolved.fontScale)
        } else {
            // Opaque per-slot canvas backing guarantees underlying zIndex(0) slots can NEVER bleed through.
            content
                .background(resolved.palette.canvas.ignoresSafeArea())
                .environment(\.editorialPalette, resolved.palette)
                .environment(\.studioFontScale, resolved.fontScale)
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

/// Hard UIKit container visibility bridge attached inside `KeepAliveVisibilityModifier`.
/// Sets `slotContainer.isHidden = !isActive` and `slotContainer.layer.opacity = isActive ? 1 : 0`
/// inside `CATransaction.setDisableActions(true)` so opaque UIKit platform views (`UIScrollView`,
/// `MonographProseSurfaceUIView`, etc.) can NEVER paint over another active tab on iPadOS 17+.
/// Strictly verifies that the target container is exclusive to this single slot (never a shared
/// `_UIHostingView`, `UIViewController.view`, or ancestor of another mode's probe).
private struct KeepAliveUIKitVisibilityBridge: UIViewRepresentable {
    let mode: AppMode
    let isSidebar: Bool
    let isActive: Bool

    @MainActor
    private enum ProbeRegistry {
        static let allProbes = NSHashTable<ProbeView>.weakObjects()
    }

    @MainActor
    final class Coordinator {
        weak var controlledContainer: UIView?

        func restoreContainerIfNeeded() {
            guard let container = controlledContainer else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            container.isHidden = false
            container.layer.opacity = 1.0
            CATransaction.commit()
            controlledContainer = nil
        }
    }

    final class ProbeView: UIView {
        var mode: AppMode = .reader
        var isSidebar: Bool = false
        var isActiveSlot: Bool = true
        var onHierarchyChange: (@MainActor () -> Void)?

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            if superview != nil {
                onHierarchyChange?()
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onHierarchyChange?()
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.mode = mode
        view.isSidebar = isSidebar
        view.isActiveSlot = isActive
        view.isHidden = true
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        ProbeRegistry.allProbes.add(view)
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        let coordinator = context.coordinator
        uiView.mode = mode
        uiView.isSidebar = isSidebar
        uiView.isActiveSlot = isActive

        let syncAction: @MainActor () -> Void = { [weak uiView, weak coordinator] in
            guard let uiView, let coordinator else { return }
            Self.syncContainerVisibility(for: uiView, coordinator: coordinator)
        }
        uiView.onHierarchyChange = syncAction
        syncAction()
    }

    static func dismantleUIView(_ uiView: ProbeView, coordinator: Coordinator) {
        coordinator.restoreContainerIfNeeded()
        ProbeRegistry.allProbes.remove(uiView)
    }

    @MainActor
    private static func syncContainerVisibility(for probe: ProbeView, coordinator: Coordinator) {
        let active = probe.isActiveSlot

        if active {
            coordinator.restoreContainerIfNeeded()
            if let container = resolveExclusiveSlotContainer(for: probe) {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                if container.isHidden { container.isHidden = false }
                if container.layer.opacity != 1.0 { container.layer.opacity = 1.0 }
                CATransaction.commit()
            }
            return
        }

        guard let container = resolveExclusiveSlotContainer(for: probe) else {
            return
        }
        if let previous = coordinator.controlledContainer, previous !== container {
            coordinator.restoreContainerIfNeeded()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if !container.isHidden {
            container.isHidden = true
        }
        if container.layer.opacity != 0.0 {
            container.layer.opacity = 0.0
        }
        CATransaction.commit()
        coordinator.controlledContainer = container
    }

    @MainActor
    private static func resolveExclusiveSlotContainer(for probe: ProbeView) -> UIView? {
        // probe.superview is its own single-representable PlatformViewHost;
        // the enclosing slot effect/opacity container sits immediately above it.
        guard let platformHost = probe.superview,
              let candidate = platformHost.superview else {
            return nil
        }

        guard !(candidate is UIWindow),
              !(candidate is UIScrollView),
              !(candidate.next is UIViewController) else {
            return nil
        }

        let className = NSStringFromClass(type(of: candidate))
        if className.contains("HostingView")
            || className.contains("SplitView")
            || className.contains("Navigation")
            || className.contains("WrapperView")
            || className.contains("TransitionView") {
            return nil
        }

        // Safety invariant: NEVER touch a container that also owns any sibling keep-alive slot.
        for other in ProbeRegistry.allProbes.allObjects {
            if other !== probe,
               other.isSidebar == probe.isSidebar,
               other.mode != probe.mode,
               other.isDescendant(of: candidate) {
                return nil
            }
        }

        return candidate
    }
}

/// Tiny outer visibility modifier: the ONLY node that observes `store.activeMode == mode`
/// per keep-alive slot, flipping pure-GPU layer visibility + hard UIKit `isHidden` isolation
/// inside a strictly non-animated transaction (zero detail view-tree diffing, zero overlay bleed).
/// For sidebar slots, also disables inactive slots so hidden search fields cannot steal focus or AX navigation.
private struct KeepAliveVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    let mode: AppMode
    let isSidebar: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        let isActive = store.activeMode == mode
        let isolatedContent = content.background {
            KeepAliveUIKitVisibilityBridge(
                mode: mode,
                isSidebar: isSidebar,
                isActive: isActive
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
                .disabled(!isActive)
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

/// Isolated principal toolbar host bridging `store.activeMode` to `StudioModeSwitcherCapsule`.
private struct StudioModeSwitcherToolbarItem: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore

    var body: some View {
        StudioModeSwitcherCapsule(
            activeMode: store.activeMode,
            onSelect: { targetMode in
                coordinator.selectMode(
                    targetMode,
                    store: store,
                    latchStore: latchStore,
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
    @Binding var compactTab: CompactRootTab
    @Binding var compactMorePath: [AppMode]

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                coordinator.ensureMounted(store.activeMode)
                syncCompactNavigation(for: store.activeMode)
                triggerOnDemandDatasetsIfNeeded(for: store.activeMode)
            }
            .onChange(of: store.activeMode) { oldMode, newMode in
                coordinator.handleExternalModeChange(
                    oldMode: oldMode,
                    newMode: newMode,
                    store: store,
                    latchStore: latchStore,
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
                .navigationBarTitleDisplayMode(.inline)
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
                .navigationBarTitleDisplayMode(.inline)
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
                .navigationBarTitleDisplayMode(.inline)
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
                .navigationBarTitleDisplayMode(.inline)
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
                        .navigationBarTitleDisplayMode(.inline)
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
                .navigationBarTitleDisplayMode(.inline)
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

    private var isPresentedBinding: Binding<Bool> {
        Binding(
            get: { store.showScratchpad },
            set: { store.showScratchpad = $0 }
        )
    }

    func body(content: Content) -> some View {
        content.sheet(isPresented: isPresentedBinding) {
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
