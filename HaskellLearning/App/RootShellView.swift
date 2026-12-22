import Observation
import SwiftUI
import UIKit

// MARK: - Isolated Keep-Alive Mode Coordinator (Staggered Idle Pre-Mount + Zero-Interference Switch)

/// Owns separate sidebar & detail keep-alive mounted sets and orchestrates calm staggered
/// post-launch pre-mounting completely outside `RootShellView`'s Observation graph so:
/// 1. Launch into `.reader` incurs 0ms penalty (`mountedSidebarModes = [.reader]`, `mountedDetailModes = [.reader]`).
/// 2. After initial frame settle (`+450ms`, `+700ms`, `+950ms`, `+1200ms`), all remaining tabs pre-mount
///    calmly in `.utility`-paced 2-frame steps (Sidebar on Frame N, Detail on Frame N+1) inside
///    `Transaction(disablesAnimations: true)` — making even the VERY FIRST tap on every tab `< 1ms`.
/// 3. Zero-Interference Guard: if the user taps or scrubs before pre-mount completes, background pre-mount
///    pauses immediately, lets the liquid pill complete its silky 240ms glide uninterrupted, mounts
///    Sidebar (Frame N) + Detail (Frame N+1) cleanly, and quietly resumes pre-mounting any remaining tabs.
@MainActor
@Observable
private final class RootKeepAliveCoordinator {
    private(set) var mountedSidebarModes: Set<AppMode> = []
    private(set) var mountedDetailModes: Set<AppMode> = []

    @ObservationIgnored private var pendingColdTask: Task<Void, Never>?
    @ObservationIgnored private var pendingTargetMode: AppMode?
    @ObservationIgnored private var staggeredPremountTask: Task<Void, Never>?
    @ObservationIgnored private var isUserScrubbing: Bool = false

    private static let premountOrder: [AppMode] = [
        .reduction,
        .typeclass,
        .hackage,
        .patterns,
        .reader
    ]
    private static let initialPremountDelayNs: UInt64 = 450_000_000
    private static let premountCadenceGapNs: UInt64 = 230_000_000
    private static let sidebarToDetailFrameGapNs: UInt64 = 20_000_000
    private static let coldPillGlideDurationNs: UInt64 = 240_000_000
    private static let postInteractionResumeDelayNs: UInt64 = 320_000_000

    func isFullyMounted(_ mode: AppMode) -> Bool {
        mountedSidebarModes.contains(mode) && mountedDetailModes.contains(mode)
    }

    private var hasUnmountedModes: Bool {
        mountedSidebarModes.count < AppMode.allCases.count || mountedDetailModes.count < AppMode.allCases.count
    }

    /// Immediately ensures a mode's sidebar & detail are mounted without animation (used on app launch
    /// and external deep-links such as URL schemes or cross-module jump buttons).
    func ensureMounted(_ mode: AppMode) {
        guard !isFullyMounted(mode) else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            _ = mountedSidebarModes.insert(mode)
            _ = mountedDetailModes.insert(mode)
        }
    }

    private func mountSidebarImmediately(_ mode: AppMode) {
        guard !mountedSidebarModes.contains(mode) else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            _ = mountedSidebarModes.insert(mode)
        }
    }

    private func mountDetailImmediately(_ mode: AppMode) {
        guard !mountedDetailModes.contains(mode) else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            _ = mountedDetailModes.insert(mode)
        }
    }

    /// Starts calm `.utility`-paced staggered pre-mounting of all remaining keep-alive tabs
    /// (Sidebar on Frame N, Detail on Frame N+1) for regular-width workspaces.
    func startStaggeredPremount(initialDelayNs: UInt64? = nil) {
        guard hasUnmountedModes, !isUserScrubbing, pendingColdTask == nil, staggeredPremountTask == nil else {
            return
        }

        let resolvedDelayNs = initialDelayNs ?? Self.initialPremountDelayNs
        staggeredPremountTask = Task(priority: .utility) { @MainActor [weak self] in
            defer { self?.staggeredPremountTask = nil }

            if resolvedDelayNs > 0 {
                try? await Task.sleep(nanoseconds: resolvedDelayNs)
            }
            guard !Task.isCancelled, let self, !self.isUserScrubbing, self.pendingColdTask == nil else {
                return
            }

            for mode in Self.premountOrder {
                guard !Task.isCancelled, !self.isUserScrubbing, self.pendingColdTask == nil else {
                    return
                }
                if self.isFullyMounted(mode) { continue }

                if !self.mountedSidebarModes.contains(mode) {
                    self.mountSidebarImmediately(mode)
                    try? await Task.sleep(nanoseconds: Self.sidebarToDetailFrameGapNs)
                    guard !Task.isCancelled, !self.isUserScrubbing, self.pendingColdTask == nil else {
                        return
                    }
                }

                if !self.mountedDetailModes.contains(mode) {
                    self.mountDetailImmediately(mode)
                }

                if self.hasUnmountedModes {
                    try? await Task.sleep(nanoseconds: Self.premountCadenceGapNs)
                }
            }
        }
    }

    /// Zero-Interference Guard during interactive finger drag-scrubbing: pauses background
    /// pre-mounting while scrubbing so 120fps touch tracking is never contested, then resumes quietly.
    func setUserScrubbing(_ scrubbing: Bool) {
        guard isUserScrubbing != scrubbing else { return }
        isUserScrubbing = scrubbing
        if scrubbing {
            staggeredPremountTask?.cancel()
            staggeredPremountTask = nil
        } else if pendingColdTask == nil && hasUnmountedModes {
            startStaggeredPremount(initialDelayNs: Self.postInteractionResumeDelayNs)
        }
    }

    /// Smart Warm vs. Cold Switch Timing:
    /// - **Warm tab** (`isFullyMounted(targetMode)`): flips GPU `.opacity` IMMEDIATELY on Frame 1
    ///   (`< 1ms`, zero artificial delay, locked 120fps alongside the liquid pill).
    /// - **Cold unmounted tab** (user tapped before staggered pre-mount reached it): cancels current
    ///   background sleep, lets the 120fps liquid pill complete its silky 240ms glide uninterrupted,
    ///   mounts Sidebar (Frame N) + Detail (Frame N+1) cleanly, and quietly resumes pre-mounting the rest.
    func selectMode(
        _ targetMode: AppMode,
        store: AppStateStore,
        reduceMotion: Bool
    ) {
        staggeredPremountTask?.cancel()
        staggeredPremountTask = nil
        pendingColdTask?.cancel()
        pendingColdTask = nil
        pendingTargetMode = nil

        guard store.activeMode != targetMode else {
            ensureMounted(targetMode)
            if hasUnmountedModes && !isUserScrubbing {
                startStaggeredPremount(initialDelayNs: Self.postInteractionResumeDelayNs)
            }
            return
        }

        if isFullyMounted(targetMode) || reduceMotion {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                mountedSidebarModes.insert(store.activeMode)
                mountedDetailModes.insert(store.activeMode)
                mountedSidebarModes.insert(targetMode)
                mountedDetailModes.insert(targetMode)
                store.activeMode = targetMode
            }
            if hasUnmountedModes && !isUserScrubbing {
                startStaggeredPremount(initialDelayNs: Self.postInteractionResumeDelayNs)
            }
            return
        }

        pendingTargetMode = targetMode
        pendingColdTask = Task { @MainActor [weak self, weak store] in
            // Let the liquid pill complete its silky 240ms glide uninterrupted.
            try? await Task.sleep(nanoseconds: Self.coldPillGlideDurationNs)
            guard !Task.isCancelled, let self, let store else { return }

            // Frame N: Mount target Sidebar cleanly if not yet mounted.
            if !self.mountedSidebarModes.contains(targetMode) {
                self.mountSidebarImmediately(targetMode)
                try? await Task.sleep(nanoseconds: Self.sidebarToDetailFrameGapNs)
                guard !Task.isCancelled else { return }
            }

            // Frame N+1: Mount target Detail and flip GPU layer visibility instantaneously.
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                self.mountedSidebarModes.insert(store.activeMode)
                self.mountedDetailModes.insert(store.activeMode)
                self.mountedSidebarModes.insert(targetMode)
                self.mountedDetailModes.insert(targetMode)
                store.activeMode = targetMode
            }
            self.pendingTargetMode = nil
            self.pendingColdTask = nil

            if self.hasUnmountedModes && !self.isUserScrubbing {
                self.startStaggeredPremount(initialDelayNs: Self.postInteractionResumeDelayNs)
            }
        }
    }

    func handleExternalModeChange(oldMode: AppMode, newMode: AppMode) {
        if let pending = pendingTargetMode, pending != newMode {
            cancelPendingColdSwitch()
        }
        if !isFullyMounted(oldMode) || !isFullyMounted(newMode) {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                mountedSidebarModes.insert(oldMode)
                mountedDetailModes.insert(oldMode)
                mountedSidebarModes.insert(newMode)
                mountedDetailModes.insert(newMode)
            }
        }
    }

    private func cancelPendingColdSwitch() {
        pendingColdTask?.cancel()
        pendingColdTask = nil
        pendingTargetMode = nil
    }

    func cancelPending() {
        cancelPendingColdSwitch()
        staggeredPremountTask?.cancel()
        staggeredPremountTask = nil
        isUserScrubbing = false
    }
}

// MARK: - Adaptive Root Shell View (Native iPadOS Single-Sidebar Studio)

struct RootShellView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var didApplyInitialVisibility: Bool = false
    @State private var scrollTargetSectionId: String? = nil
    @State private var keepAliveCoordinator = RootKeepAliveCoordinator()

    // Compact size class navigation state (Slide Over & 1/3 Split View)
    @State private var compactTab: CompactRootTab = .reader
    @State private var compactMorePath: [AppMode] = []

    var body: some View {
        Group {
            if !repository.isCoreLoaded {
                EditorialLoadingSplashView()
            } else if sizeClass == .regular {
                regularWorkspace
            } else {
                CompactRootWorkspaceView(
                    compactTab: $compactTab,
                    compactMorePath: $compactMorePath,
                    scrollTargetSectionId: $scrollTargetSectionId
                )
                .overlay(alignment: .bottom) {
                    RootHudToastOverlayView(extraBottom: 52)
                }
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .background {
            // Isolated zero-layout observer: keeps `store.activeMode` out of `RootShellView.body`
            // so switching modes NEVER invalidates `NavigationSplitView` or the toolbar.
            RootModeSyncObserver(
                coordinator: keepAliveCoordinator,
                compactTab: $compactTab,
                compactMorePath: $compactMorePath
            )
        }
        .modifier(RootScratchpadSheetModifier())
        .onDisappear {
            keepAliveCoordinator.cancelPending()
        }
        .onChange(of: store.isFocusReadingMode) { _, isFocus in
            let targetVisibility: NavigationSplitViewVisibility = isFocus ? .detailOnly : .all
            if columnVisibility != targetVisibility {
                if reduceMotion {
                    columnVisibility = targetVisibility
                } else {
                    withAnimation(EditorialMotion.smooth) {
                        columnVisibility = targetVisibility
                    }
                }
            }
        }
        .onChange(of: columnVisibility) { _, newVisibility in
            // If learner manually reopens sidebar via native iPadOS chrome, exit focus reading state cleanly.
            if store.isFocusReadingMode && newVisibility != .detailOnly {
                store.isFocusReadingMode = false
            }
        }
        .onChange(of: store.pendingScrollSectionId) { _, sectionId in
            if let sectionId {
                scrollTargetSectionId = sectionId
                store.pendingScrollSectionId = nil
            }
        }
        .onAppear {
            if !didApplyInitialVisibility {
                didApplyInitialVisibility = true
                if store.initialHideSidebar || store.isFocusReadingMode {
                    columnVisibility = .detailOnly
                }
            }
            keepAliveCoordinator.ensureMounted(store.activeMode)
            if let pendingSection = store.pendingScrollSectionId {
                scrollTargetSectionId = pendingSection
                store.pendingScrollSectionId = nil
            }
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

    // MARK: - Regular Width Layout (ONE Root NavigationSplitView + Zero-Diff Keep-Alive Workspace)

    private var regularWorkspace: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            KeepAliveSidebarHost(
                coordinator: keepAliveCoordinator,
                scrollTargetSectionId: $scrollTargetSectionId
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
                // Single shared Metal micro-grain backdrop behind all 5 keep-alive detail views.
                StudioCanvasBackdrop()

                KeepAliveDetailHost(
                    coordinator: keepAliveCoordinator,
                    scrollTargetSectionId: $scrollTargetSectionId
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                RootHudToastOverlayView(extraBottom: 0)
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                regularDetailToolbar
            }
        }
        .navigationSplitViewStyle(.balanced)
        .onAppear {
            keepAliveCoordinator.ensureMounted(store.activeMode)
            repository.prewarmFirstLaunchCaches(activeFontScale: store.readerFontScale)
            keepAliveCoordinator.startStaggeredPremount()
        }
        .onDisappear {
            keepAliveCoordinator.cancelPending()
        }
    }

    @ToolbarContentBuilder
    private var regularDetailToolbar: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .principal) {
                StudioModeSwitcherToolbarItem(coordinator: keepAliveCoordinator)
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .principal) {
                StudioModeSwitcherToolbarItem(coordinator: keepAliveCoordinator)
            }
        }

        // Permanently mounted across ALL 5 modes (including `.reader`) to eliminate
        // UIKit UINavigationBar Liquid Glass toolbar rebuilds on tab switches.
        ToolbarItem(placement: .topBarTrailing) {
            StudioAppearanceButton()
        }
    }
}

// MARK: - Zero-Diff Keep-Alive Hosts & Visibility Isolation

/// Renders mounted sidebar views in a persistent `ZStack` without reading `store.activeMode`
/// and without injecting changing environment values into child hierarchies.
private struct KeepAliveSidebarHost: View {
    @Environment(\.editorialPalette) private var palette

    let coordinator: RootKeepAliveCoordinator
    @Binding var scrollTargetSectionId: String?

    var body: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if coordinator.mountedSidebarModes.contains(mode) {
                    KeepAliveSlotView(mode: mode) {
                        sidebarView(for: mode)
                    }
                    .environment(\.owningWorkspaceMode, mode)
                    .modifier(KeepAliveVisibilityModifier(mode: mode, isSidebar: true))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground.ignoresSafeArea())
        .background {
            // Isolated UIKit AX bridge so inactive keep-alive `UITextField`s never leak into UIAccessibility.
            SidebarAccessibilitySyncLeaf(mountedCount: coordinator.mountedSidebarModes.count)
        }
    }

    @ViewBuilder
    private func sidebarView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterSidebarView(selectedSectionId: $scrollTargetSectionId)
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

/// Renders mounted detail views in a persistent `ZStack` without reading `store.activeMode`
/// and injects a static, non-changing `.environment(\.owningWorkspaceMode, mode)` per slot
/// so switching tabs causes ZERO view-tree invalidations across all 5 workspaces.
private struct KeepAliveDetailHost: View {
    let coordinator: RootKeepAliveCoordinator
    @Binding var scrollTargetSectionId: String?

    var body: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if coordinator.mountedDetailModes.contains(mode) {
                    KeepAliveSlotView(mode: mode) {
                        detailView(for: mode)
                    }
                    .environment(\.owningWorkspaceMode, mode)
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
            ChapterReaderView(
                chapterIdOverride: nil,
                scrollTargetSectionId: $scrollTargetSectionId
            )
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

/// Tiny outer visibility modifier: the ONLY node that observes `store.activeMode == mode`
/// per keep-alive slot, flipping pure-GPU layer visibility with zero detail view-tree diffing.
/// For sidebar slots, also disables inactive slots so hidden search fields cannot steal focus or AX navigation.
private struct KeepAliveVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    let mode: AppMode
    let isSidebar: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        let isActive = store.activeMode == mode
        if isSidebar {
            content
                .opacity(isActive ? 1 : 0)
                .allowsHitTesting(isActive)
                .disabled(!isActive)
                .accessibilityHidden(!isActive)
                .zIndex(isActive ? 1 : 0)
        } else {
            content
                .opacity(isActive ? 1 : 0)
                .allowsHitTesting(isActive)
                .accessibilityHidden(!isActive)
                .zIndex(isActive ? 1 : 0)
        }
    }
}

/// Isolated zero-layout bridge keeping UIKit `UITextField` accessibility visibility synchronized
/// with the single active sidebar slot (UIKit text fields bypass parent SwiftUI `.accessibilityHidden`).
private struct SidebarAccessibilitySyncLeaf: View {
    @Environment(AppStateStore.self) private var store
    let mountedCount: Int

    var body: some View {
        SidebarTextFieldAccessibilityBridge(
            activeMode: store.activeMode,
            mountedCount: mountedCount
        )
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SidebarTextFieldAccessibilityBridge: UIViewRepresentable {
    let activeMode: AppMode
    let mountedCount: Int

    private static let identifierByMode: [AppMode: String] = [
        .reader: "chapter-sidebar-search",
        .reduction: "reduction_sidebar_search",
        .typeclass: "typeclass_sidebar_search_field",
        .hackage: "hackage_sidebar_search",
        .patterns: "patterns_sidebar_search",
    ]
    private static let knownIdentifiers: Set<String> = Set(identifierByMode.values)

    final class ProbeView: UIView {
        var onAttachToWindow: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onAttachToWindow?()
            }
        }
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.isHidden = true
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        let targetMode = activeMode
        uiView.onAttachToWindow = { [weak uiView] in
            guard let uiView else { return }
            Self.syncTextFields(from: uiView, activeMode: targetMode)
        }
        Self.syncTextFields(from: uiView, activeMode: targetMode)
        DispatchQueue.main.async { [weak uiView] in
            guard let uiView else { return }
            Self.syncTextFields(from: uiView, activeMode: targetMode)
        }
    }

    @MainActor
    private static func syncTextFields(from anchor: UIView, activeMode: AppMode) {
        guard let activeId = identifierByMode[activeMode] else { return }

        // Walk up a few ancestors to find the enclosing sidebar hosting container, falling back to this scene's window.
        var root: UIView = anchor
        var steps = 0
        while let parent = root.superview, steps < 6 {
            root = parent
            steps += 1
        }
        let searchRoot = anchor.window ?? root

        var stack: [UIView] = [searchRoot]
        while let current = stack.popLast() {
            if let textField = current as? UITextField,
               let id = textField.accessibilityIdentifier,
               knownIdentifiers.contains(id) {
                let isActiveField = (id == activeId)
                textField.isAccessibilityElement = isActiveField
                textField.accessibilityElementsHidden = !isActiveField
                textField.isUserInteractionEnabled = isActiveField
                if !isActiveField && textField.isFirstResponder {
                    textField.resignFirstResponder()
                }
                continue
            }
            if !current.subviews.isEmpty {
                stack.append(contentsOf: current.subviews)
            }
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

    let coordinator: RootKeepAliveCoordinator

    var body: some View {
        StudioModeSwitcherCapsule(
            activeMode: store.activeMode,
            onScrubStateChange: { scrubbing in
                coordinator.setUserScrubbing(scrubbing)
            },
            onSelect: { targetMode in
                coordinator.selectMode(
                    targetMode,
                    store: store,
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

    let coordinator: RootKeepAliveCoordinator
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
                coordinator.handleExternalModeChange(oldMode: oldMode, newMode: newMode)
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
    @Binding var scrollTargetSectionId: String?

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
            NavigationStack {
                ChapterReaderView(
                    chapterIdOverride: nil,
                    scrollTargetSectionId: $scrollTargetSectionId
                )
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
        .onChange(of: compactTab) { _, newTab in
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
        .sheet(item: $compactSidebarMode) { mode in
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
            .onChange(of: scrollTargetSectionId) { _, newValue in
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
            ChapterSidebarView(selectedSectionId: $scrollTargetSectionId)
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
            ChapterReaderView(
                chapterIdOverride: nil,
                scrollTargetSectionId: $scrollTargetSectionId
            )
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
                .environment(\.studioFontScale, store.readerFontScale)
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
                                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "rectangle.on.rectangle.angled")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 34, height: 34)
                        .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("每日概念卡片")
                                .font(EditorialFonts.scaledCardTitle(fontScale))
                                .foregroundStyle(palette.ink)

                            EditorialBadge("小 / 中 / 大", tone: .accent)
                        }

                        Text("现已迁移至 iPad 桌面小组件，每日自动轮换不重样。长按主屏幕空白处即可添加，轻点卡片直达对应章节精读。")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
                .listRowBackground(palette.folio)
            } header: {
                Text("iPad 桌面小组件")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(palette.canvas.ignoresSafeArea())
    }
}

// MARK: - 120fps Liquid-Stretch Interactive Mode Switcher Capsule (Pure GPU, Zero matchedGeometryEffect)

private struct StudioSegmentGeometrySnapshot: Equatable {
    let minX: Int
    let width: Int
}

/// Pure-GPU sliding liquid pill thumb driven by SwiftUI's `Animatable` pipeline at 120fps.
/// Stretches horizontally (`scaleX` up to `1.15`) and gently squashes vertically (`scaleY` down to `0.93`)
/// during both tap-flight transitions and interactive finger drag-scrubbing, settling smoothly back to `1.0`.
private struct LiquidPillThumb: View, Animatable {
    var centerX: CGFloat
    var width: CGFloat
    var stretchFactor: CGFloat

    let height: CGFloat
    let travelFromX: CGFloat
    let travelToX: CGFloat
    let accentColor: Color
    let isDark: Bool
    let reduceMotion: Bool

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get {
            AnimatablePair(AnimatablePair(centerX, width), stretchFactor)
        }
        set {
            centerX = newValue.first.first
            width = newValue.first.second
            stretchFactor = newValue.second
        }
    }

    private var effectiveStretch: CGFloat {
        guard !reduceMotion else { return 0 }
        let travelSpan = abs(travelToX - travelFromX)
        let glideStretch: CGFloat
        if travelSpan > 2.0 {
            let rawProgress = (centerX - travelFromX) / (travelToX - travelFromX)
            let clamped = min(max(rawProgress, 0.0), 1.0)
            let bell = CGFloat(sin(Double.pi * Double(clamped)))
            let distanceWeight = min(max(travelSpan / 170.0, 0.56), 1.0)
            glideStretch = bell * distanceWeight
        } else {
            glideStretch = 0
        }
        return min(max(glideStretch, stretchFactor), 1.0)
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.15 * stretch
        let scaleY = 1.0 - 0.07 * stretch
        let pillWidth = max(width, EditorialMetrics.minTapTarget)

        Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        accentColor.opacity(isDark ? 1.0 : 0.96),
                        accentColor
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.34 : 0.44),
                                Color.white.opacity(0.06),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.30 : 0.12),
                radius: 4.5,
                x: 0,
                y: 1.5
            )
            .frame(width: pillWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: centerX - pillWidth * 0.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct StudioModeSwitcherCapsule: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let activeMode: AppMode
    let onScrubStateChange: (Bool) -> Void
    let onSelect: (AppMode) -> Void

    private static let trackSpaceName = "studioModeCapsuleTrack"
    private static let trackHorizontalPadding: CGFloat = 3
    private static let segmentSpacing: CGFloat = 2
    private static let pillHeight: CGFloat = 34
    private static let liquidSpring: Animation = .spring(response: 0.28, dampingFraction: 0.78)
    private static let scrubSpring: Animation = .interactiveSpring(response: 0.13, dampingFraction: 0.84)

    @State private var displayedMode: AppMode
    @State private var segmentRects: [AppMode: CGRect] = [:]
    @State private var measuredTrackWidth: CGFloat = 0

    // Interactive drag-scrub & tap-flight physics state
    @State private var isScrubbing: Bool = false
    @State private var scrubbingMode: AppMode? = nil
    @State private var pressedMode: AppMode? = nil
    @State private var dragStartX: CGFloat? = nil
    @State private var dragCenterX: CGFloat = 0
    @State private var dragWidth: CGFloat = 58
    @State private var dragStretch: CGFloat = 0
    @State private var lastDragSampleX: CGFloat = 0
    @State private var lastDragSampleTime: TimeInterval = 0
    @State private var travelFromX: CGFloat = 0
    @State private var travelToX: CGFloat = 0

    init(
        activeMode: AppMode,
        onScrubStateChange: @escaping (Bool) -> Void = { _ in },
        onSelect: @escaping (AppMode) -> Void
    ) {
        self.activeMode = activeMode
        self.onScrubStateChange = onScrubStateChange
        self.onSelect = onSelect
        self._displayedMode = State(initialValue: activeMode)
    }

    private var highlightedMode: AppMode {
        isScrubbing ? (scrubbingMode ?? displayedMode) : displayedMode
    }

    var body: some View {
        capsuleSurface
            .accessibilityElement(children: .contain)
            .onChange(of: activeMode) { _, newMode in
                guard !isScrubbing, displayedMode != newMode else { return }
                let fromRect = resolvedRect(for: displayedMode)
                let toRect = resolvedRect(for: newMode)
                travelFromX = fromRect.midX
                travelToX = toRect.midX
                if reduceMotion {
                    displayedMode = newMode
                } else {
                    withAnimation(Self.liquidSpring) {
                        displayedMode = newMode
                    }
                }
            }
            .onDisappear {
                if isScrubbing {
                    isScrubbing = false
                    onScrubStateChange(false)
                }
            }
    }

    @ViewBuilder
    private var capsuleSurface: some View {
        let restingRect = resolvedRect(for: displayedMode)
        let thumbCenterX = isScrubbing ? dragCenterX : restingRect.midX
        let thumbWidth = isScrubbing ? dragWidth : restingRect.width
        let thumbStretch = isScrubbing ? dragStretch : 0

        let strip = ZStack(alignment: .leading) {
            LiquidPillThumb(
                centerX: thumbCenterX,
                width: thumbWidth,
                stretchFactor: thumbStretch,
                height: Self.pillHeight,
                travelFromX: isScrubbing ? 0 : travelFromX,
                travelToX: isScrubbing ? 0 : travelToX,
                accentColor: palette.accent,
                isDark: palette.isDark,
                reduceMotion: reduceMotion
            )

            HStack(spacing: Self.segmentSpacing) {
                ForEach(AppMode.allCases) { mode in
                    segmentLabel(for: mode)
                }
            }
            .padding(.horizontal, Self.trackHorizontalPadding)
            .onGeometryChange(for: Int.self) { proxy in
                Int(proxy.size.width.rounded())
            } action: { roundedWidth in
                updateTrackWidthIfNeeded(CGFloat(roundedWidth))
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .contentShape(Capsule())
        .highPriorityGesture(liquidScrubGesture)
        .coordinateSpace(name: Self.trackSpaceName)

        if #available(iOS 26.0, *) {
            strip
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            strip
                .background(.regularMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
        }
    }

    private func segmentLabel(for mode: AppMode) -> some View {
        let isHighlighted = highlightedMode == mode
        let isPressed = !isScrubbing && pressedMode == mode && !isHighlighted

        return ZStack {
            // Invisible semibold reference locks exact horizontal width so tapping any tab
            // causes 0.0pt shift and zero UINavigationBar toolbar relayout.
            Text(mode.shortTitle)
                .font(.subheadline)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                .lineLimit(1)
                .opacity(0)
                .accessibilityHidden(true)

            Text(mode.shortTitle)
                .font(.subheadline)
                .fontWeight(EditorialFonts.weight(
                    for: legibilityWeight,
                    regular: isHighlighted ? .semibold : .medium,
                    bold: .bold
                ))
                .lineLimit(1)
        }
        .foregroundStyle(isHighlighted ? palette.accentForeground : palette.secondaryInk)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHighlighted)
        .padding(.horizontal, 12)
        .frame(minWidth: Self.calibratedFallbackWidth(for: mode), minHeight: 36)
        .background {
            if isPressed {
                Capsule()
                    .fill(palette.linen.opacity(0.65))
                    .frame(height: Self.pillHeight)
            }
        }
        .onGeometryChange(for: StudioSegmentGeometrySnapshot.self) { proxy in
            let frame = proxy.frame(in: .named(Self.trackSpaceName))
            return StudioSegmentGeometrySnapshot(
                minX: Int(frame.minX.rounded()),
                width: Int(frame.width.rounded())
            )
        } action: { snapshot in
            updateMeasuredRectIfNeeded(mode: mode, snapshot: snapshot)
        }
        .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 0.96 : 1.0))
        .animation(
            EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
            value: isPressed
        )
        .padding(.vertical, 4)
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .contentShape(Capsule())
        .hoverEffect(.highlight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mode.title)
        .accessibilityIdentifier("studioModeTab_\(mode.rawValue)")
        .accessibilityAddTraits(displayedMode == mode ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction {
            commitSelection(mode, fromScrub: false)
        }
    }

    // MARK: - Unified Tap + 1:1 Interactive Finger Drag-Scrub Gesture

    private var liquidScrubGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.trackSpaceName))
            .onChanged { value in
                let x = value.location.x
                let now = value.time.timeIntervalSinceReferenceDate

                if dragStartX == nil {
                    dragStartX = value.startLocation.x
                    lastDragSampleX = x
                    lastDragSampleTime = now
                    pressedMode = mode(atX: value.startLocation.x)
                }

                let startX = dragStartX ?? value.startLocation.x
                let travel = abs(x - startX)
                let startMode = mode(atX: startX)
                let currentMode = mode(atX: x)

                if !isScrubbing && (travel > 7.0 || currentMode != startMode) {
                    let initialRect = resolvedRect(for: displayedMode)
                    dragCenterX = initialRect.midX
                    dragWidth = initialRect.width
                    scrubbingMode = displayedMode
                    pressedMode = nil
                    isScrubbing = true
                    onScrubStateChange(true)
                }

                guard isScrubbing else { return }

                let dt = max(now - lastDragSampleTime, 1.0 / 240.0)
                let instantSpeed = abs(x - lastDragSampleX) / CGFloat(dt)
                lastDragSampleX = x
                lastDragSampleTime = now

                let clamped = clampedThumbPosition(forFingerX: x)
                let velocityStretch = min(instantSpeed / 820.0, 1.0)
                let edgeStretch = clamped.overshootRatio * 0.65
                let nextStretch = reduceMotion ? 0 : min(max(0.28, max(velocityStretch, edgeStretch)), 1.0)

                if currentMode != scrubbingMode {
                    scrubbingMode = currentMode
                    StudioHaptics.selection()
                }

                if reduceMotion {
                    dragCenterX = clamped.centerX
                    dragWidth = interpolatedWidth(atX: clamped.centerX)
                    dragStretch = 0
                } else {
                    withAnimation(Self.scrubSpring) {
                        dragCenterX = clamped.centerX
                        dragWidth = interpolatedWidth(atX: clamped.centerX)
                        dragStretch = nextStretch
                    }
                }
            }
            .onEnded { value in
                let wasScrubbing = isScrubbing
                let finalMode = wasScrubbing
                    ? (scrubbingMode ?? mode(atX: value.location.x))
                    : mode(atX: value.location.x)

                dragStartX = nil
                pressedMode = nil
                scrubbingMode = nil

                if wasScrubbing {
                    onScrubStateChange(false)
                }
                commitSelection(finalMode, fromScrub: wasScrubbing)
            }
    }

    private func commitSelection(_ targetMode: AppMode, fromScrub: Bool) {
        let targetRect = resolvedRect(for: targetMode)

        if fromScrub {
            let startX = dragCenterX
            travelFromX = startX
            travelToX = targetRect.midX

            if reduceMotion {
                isScrubbing = false
                dragStretch = 0
                displayedMode = targetMode
            } else {
                withAnimation(Self.liquidSpring) {
                    isScrubbing = false
                    dragStretch = 0
                    displayedMode = targetMode
                }
            }
            onSelect(targetMode)
            return
        }

        // Single tap: immediate haptic + 120fps liquid stretch glide on Frame 1.
        if displayedMode != targetMode {
            StudioHaptics.selection()
            let fromRect = resolvedRect(for: displayedMode)
            travelFromX = fromRect.midX
            travelToX = targetRect.midX

            if reduceMotion {
                displayedMode = targetMode
            } else {
                withAnimation(Self.liquidSpring) {
                    displayedMode = targetMode
                }
            }
        }
        onSelect(targetMode)
    }

    // MARK: - Calibrated Segment Geometry & Rubber-Band Helpers

    private static func calibratedFallbackWidth(for mode: AppMode) -> CGFloat {
        switch mode {
        case .hackage:
            return 84
        case .reader, .reduction, .typeclass, .patterns:
            return 58
        }
    }

    private func fallbackRect(for mode: AppMode) -> CGRect {
        var x: CGFloat = Self.trackHorizontalPadding
        for candidate in AppMode.allCases {
            let w = Self.calibratedFallbackWidth(for: candidate)
            if candidate == mode {
                return CGRect(x: x, y: 0, width: w, height: EditorialMetrics.minTapTarget)
            }
            x += w + Self.segmentSpacing
        }
        return CGRect(x: Self.trackHorizontalPadding, y: 0, width: 58, height: EditorialMetrics.minTapTarget)
    }

    private func resolvedRect(for mode: AppMode) -> CGRect {
        if let measured = segmentRects[mode], measured.width > 1 {
            return measured
        }
        return fallbackRect(for: mode)
    }

    private func updateTrackWidthIfNeeded(_ width: CGFloat) {
        guard width >= 1, !isScrubbing else { return }
        guard abs(measuredTrackWidth - width) >= 1.0 else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            measuredTrackWidth = width
        }
    }

    private func updateMeasuredRectIfNeeded(
        mode: AppMode,
        snapshot: StudioSegmentGeometrySnapshot
    ) {
        guard !isScrubbing, snapshot.width >= 1 else { return }
        let measured = CGRect(
            x: CGFloat(snapshot.minX),
            y: 0,
            width: CGFloat(snapshot.width),
            height: EditorialMetrics.minTapTarget
        )
        let baseline = segmentRects[mode] ?? fallbackRect(for: mode)
        guard abs(baseline.minX - measured.minX) >= 1.0 || abs(baseline.width - measured.width) >= 1.0 else {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            segmentRects[mode] = measured
        }
    }

    private func mode(atX x: CGFloat) -> AppMode {
        let modes = AppMode.allCases
        guard let first = modes.first, let last = modes.last else { return displayedMode }
        if x <= resolvedRect(for: first).maxX { return first }
        if x >= resolvedRect(for: last).minX { return last }

        var nearest = displayedMode
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for candidate in modes {
            let rect = resolvedRect(for: candidate)
            if x >= rect.minX && x <= rect.maxX {
                return candidate
            }
            let distance = abs(x - rect.midX)
            if distance < bestDistance {
                bestDistance = distance
                nearest = candidate
            }
        }
        return nearest
    }

    private func clampedThumbPosition(forFingerX x: CGFloat) -> (centerX: CGFloat, overshootRatio: CGFloat) {
        let modes = AppMode.allCases
        guard let first = modes.first, let last = modes.last else {
            return (x, 0)
        }
        let minCenter = resolvedRect(for: first).midX
        let maxCenter = resolvedRect(for: last).midX
        let maxRubber: CGFloat = 9.0

        if x < minCenter {
            let excess = minCenter - x
            let damped = maxRubber * (1.0 - exp(-excess / 28.0))
            return (minCenter - damped, min(damped / maxRubber, 1.0))
        } else if x > maxCenter {
            let excess = x - maxCenter
            let damped = maxRubber * (1.0 - exp(-excess / 28.0))
            return (maxCenter + damped, min(damped / maxRubber, 1.0))
        }
        return (x, 0)
    }

    private func interpolatedWidth(atX x: CGFloat) -> CGFloat {
        let modes = AppMode.allCases
        guard let firstMode = modes.first else { return 58 }
        var prevRect = resolvedRect(for: firstMode)
        if x <= prevRect.midX { return prevRect.width }

        for idx in 1..<modes.count {
            let nextRect = resolvedRect(for: modes[idx])
            if x <= nextRect.midX {
                let span = max(nextRect.midX - prevRect.midX, 1.0)
                let t = (x - prevRect.midX) / span
                return prevRect.width + (nextRect.width - prevRect.width) * t
            }
            prevRect = nextRect
        }
        return prevRect.width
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
        VStack(spacing: 16) {
            EditorialStaticBrandMark(size: 68)

            VStack(spacing: 6) {
                Text("λ Haskell")
                    .font(EditorialFonts.chapterTitle)
                    .foregroundStyle(palette.ink)

                Text("正在准备纯函数式精读与工作区…")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioCanvasBackdrop())
    }
}
