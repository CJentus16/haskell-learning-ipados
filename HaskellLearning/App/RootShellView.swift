import SwiftUI

// MARK: - Non-Observable Two-Stage Mode Switch Scheduler (Zero Frame-1 RootShellView Invalidation)

@MainActor
private final class RootModeSwitchController {
    private var pendingTask: Task<Void, Never>?
    private var pendingTargetMode: AppMode?

    /// Stage 2 of top 5-mode switching: yields past Frame 1 so `StudioModeSwitcherCapsule`
    /// commits its gliding Indigo pill to CoreAnimation (< 2ms) before SwiftUI flips the
    /// keep-alive workspace layers inside a non-animated transaction.
    /// Rapid taps across multiple tabs cancel prior pending commits so intermediate tabs never mount.
    func scheduleSwitch(
        to mode: AppMode,
        currentMode: AppMode,
        commit: @escaping @MainActor (AppMode) -> Void
    ) {
        pendingTask?.cancel()
        pendingTask = nil

        guard currentMode != mode else {
            pendingTargetMode = nil
            return
        }

        pendingTargetMode = mode
        pendingTask = Task { @MainActor [weak self] in
            await Task.yield()
            try? await Task.sleep(nanoseconds: 8_000_000)
            guard !Task.isCancelled else { return }
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                commit(mode)
            }
            self?.pendingTargetMode = nil
            self?.pendingTask = nil
        }
    }

    func cancelIfExternalModeChanged(to newMode: AppMode) {
        if let pending = pendingTargetMode, pending != newMode {
            cancel()
        }
    }

    func cancel() {
        pendingTask?.cancel()
        pendingTask = nil
        pendingTargetMode = nil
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
    @State private var modeSwitchController = RootModeSwitchController()
    @State private var mountedModes: Set<AppMode> = [.reader]

    // Compact size class navigation state (Slide Over & 1/3 Split View)
    @State private var compactTab: CompactRootTab = .reader
    @State private var compactMorePath: [AppMode] = []
    @State private var compactSidebarMode: AppMode? = nil

    private static let referenceModes: [AppMode] = [.hackage, .patterns]

    var body: some View {
        Group {
            if !repository.isCoreLoaded {
                EditorialLoadingSplashView()
            } else if sizeClass == .regular {
                regularWorkspace
            } else {
                compactWorkspace
                    .overlay(alignment: .bottom) {
                        RootHudToastOverlayView(extraBottom: 52)
                    }
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .modifier(RootScratchpadSheetModifier())
        .onChange(of: store.activeMode) { oldMode, newMode in
            modeSwitchController.cancelIfExternalModeChanged(to: newMode)
            if !mountedModes.contains(oldMode) || !mountedModes.contains(newMode) {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) {
                    mountedModes.insert(oldMode)
                    mountedModes.insert(newMode)
                }
            }
            syncCompactNavigation(for: newMode)
        }
        .onDisappear {
            modeSwitchController.cancel()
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
            mountedModes.insert(store.activeMode)
            syncCompactNavigation(for: store.activeMode)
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

    // MARK: - Regular Width Layout (ONE Root NavigationSplitView + Lazy Keep-Alive Workspace)

    private var regularWorkspace: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            keepAliveSidebarContainer
                .navigationSplitViewColumnWidth(
                    min: EditorialMetrics.sidebarMinWidth,
                    ideal: EditorialMetrics.sidebarIdealWidth,
                    max: EditorialMetrics.sidebarMaxWidth
                )
                .navigationTitle(store.activeMode.title)
                .navigationBarTitleDisplayMode(.inline)
        } detail: {
            keepAliveDetailContainer
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.ignoresSafeArea())
                .overlay(alignment: .bottom) {
                    RootHudToastOverlayView(extraBottom: 0)
                }
                .navigationTitle(detailNavigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    regularDetailToolbar
                }
        }
        .navigationSplitViewStyle(.balanced)
    }

    private func isModeMounted(_ mode: AppMode) -> Bool {
        mode == store.activeMode || mountedModes.contains(mode)
    }

    /// Persistent lazy keep-alive sidebar stack: each mode mounts once on first visit and stays warm
    /// in memory (`< 2ms` revisits), while inactive layers receive `isWorkspaceActive == false`.
    private var keepAliveSidebarContainer: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if isModeMounted(mode) {
                    let isActive = store.activeMode == mode
                    sidebarView(for: mode)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .opacity(isActive ? 1 : 0)
                        .allowsHitTesting(isActive)
                        .accessibilityHidden(!isActive)
                        .zIndex(isActive ? 1 : 0)
                        .environment(\.isWorkspaceActive, isActive)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground.ignoresSafeArea())
    }

    /// Persistent lazy keep-alive detail stack: inactive tabs automatically pause audio, video,
    /// Canvas animations, and withhold their `.toolbar` items via `\.isWorkspaceActive == false`.
    private var keepAliveDetailContainer: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if isModeMounted(mode) {
                    let isActive = store.activeMode == mode
                    detailView(for: mode)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .opacity(isActive ? 1 : 0)
                        .allowsHitTesting(isActive)
                        .accessibilityHidden(!isActive)
                        .zIndex(isActive ? 1 : 0)
                        .environment(\.isWorkspaceActive, isActive)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    @ToolbarContentBuilder
    private var regularDetailToolbar: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .principal) {
                StudioModeSwitcherCapsule(
                    activeMode: store.activeMode,
                    onSelect: selectMode
                )
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .principal) {
                StudioModeSwitcherCapsule(
                    activeMode: store.activeMode,
                    onSelect: selectMode
                )
            }
        }

        // Unified minimal Settings Popover across all non-reader modes;
        // ChapterReaderView places the exact same `StudioAppearanceButton()` inline with its reading tools.
        if store.activeMode != .reader {
            ToolbarItem(placement: .topBarTrailing) {
                StudioAppearanceButton()
            }
        }
    }

    // MARK: - Compact Width Layout (Slide Over & 1/3 Split View)

    private var compactWorkspace: some View {
        TabView(selection: $compactTab) {
            NavigationStack {
                ChapterReaderView(
                    chapterIdOverride: nil,
                    scrollTargetSectionId: $scrollTargetSectionId
                )
                .environment(\.isWorkspaceActive, compactTab == .reader)
                .navigationTitle(compactReaderTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        compactDirectoryButton(for: .reader, label: "章节目录")
                    }
                }
            }
            .tabItem {
                Label("精读", systemImage: AppMode.reader.systemImage)
            }
            .tag(CompactRootTab.reader)

            NavigationStack {
                ReductionDetailView()
                    .environment(\.isWorkspaceActive, compactTab == .reduction)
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
                    .environment(\.isWorkspaceActive, compactTab == .typeclass)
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
                        detailView(for: mode)
                            .environment(\.isWorkspaceActive, compactTab == .reference && compactMorePath.last == mode)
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
                sidebarView(for: mode)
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

    // MARK: - Helpers

    private var detailNavigationTitle: String {
        if store.activeMode == .reader, let chapter = repository.chapter(id: store.activeChapterId) {
            return "第 \(chapter.formattedNumber) 章 · \(chapter.title)"
        }
        return store.activeMode.title
    }

    private var compactReaderTitle: String {
        if let chapter = repository.chapter(id: store.activeChapterId) {
            return "\(chapter.formattedNumber) · \(chapter.title)"
        }
        return "精读"
    }

    private func selectMode(_ mode: AppMode) {
        // Stage 1 (immediate haptic + gliding Indigo pill on Frame 1) already fired inside
        // `StudioModeSwitcherCapsule`. Here we commit the non-animated keep-alive layer flip off
        // Frame 1 with zero synchronous `@State` / `@Observable` mutations on `RootShellView`.
        modeSwitchController.scheduleSwitch(to: mode, currentMode: store.activeMode) { targetMode in
            mountedModes.insert(store.activeMode)
            mountedModes.insert(targetMode)
            store.activeMode = targetMode
        }
    }

    private func syncCompactNavigation(for mode: AppMode) {
        switch mode {
        case .reader:
            compactTab = .reader
        case .reduction:
            compactTab = .reduction
        case .typeclass:
            compactTab = .typeclass
        case .hackage, .patterns:
            compactTab = .reference
            if compactMorePath.last != mode {
                compactMorePath = [mode]
            }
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

// MARK: - Floating Top Mode Switcher Capsule (Single Fixed-Width Strip, Zero ViewThatFits Probing)

private struct StudioModeSwitcherCapsule: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let activeMode: AppMode
    let onSelect: (AppMode) -> Void

    @State private var displayedMode: AppMode
    @Namespace private var activeIndicatorNamespace

    init(activeMode: AppMode, onSelect: @escaping (AppMode) -> Void) {
        self.activeMode = activeMode
        self.onSelect = onSelect
        self._displayedMode = State(initialValue: activeMode)
    }

    var body: some View {
        capsuleSurface
            .onChange(of: activeMode) { _, newMode in
                guard displayedMode != newMode else { return }
                EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                    displayedMode = newMode
                }
            }
    }

    private func triggerSelection(_ mode: AppMode) {
        guard displayedMode != mode else { return }
        // Stage 1 (Frame 1, < 2ms): immediate haptic + fixed-width pill glide BEFORE the deferred workspace flip.
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
            displayedMode = mode
        }
        onSelect(mode)
    }

    @ViewBuilder
    private var capsuleSurface: some View {
        let strip = HStack(spacing: 2) {
            ForEach(AppMode.allCases) { mode in
                modeButton(for: mode)
            }
        }
        .padding(.horizontal, 3)
        .fixedSize(horizontal: true, vertical: false)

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

    private func modeButton(for mode: AppMode) -> some View {
        let isSelected = displayedMode == mode

        return Button {
            triggerSelection(mode)
        } label: {
            // Fixed-width label container: invisible semibold reference locks exact geometry so tapping
            // any tab causes 0.0pt horizontal shift and zero UINavigationBar toolbar relayout.
            ZStack {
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
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 12)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: 36)
            .background {
                if isSelected {
                    Capsule()
                        .fill(palette.accent)
                        .shadow(
                            color: Color.black.opacity(palette.isDark ? 0.28 : 0.10),
                            radius: 4,
                            x: 0,
                            y: 1
                        )
                        .matchedGeometryEffect(
                            id: "studioModeSelection",
                            in: activeIndicatorNamespace
                        )
                }
            }
            .padding(.vertical, 4)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(StudioModeCapsuleButtonStyle(isSelected: isSelected))
        .hoverEffect(.highlight)
        .accessibilityLabel(mode.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct StudioModeCapsuleButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if configuration.isPressed && !isSelected {
                    Capsule()
                        .fill(palette.linen.opacity(0.65))
                        .padding(.vertical, 4)
                }
            }
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.96 : 1.0))
            .opacity(configuration.isPressed && isSelected ? 0.90 : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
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
