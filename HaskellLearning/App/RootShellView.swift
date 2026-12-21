import SwiftUI

// MARK: - Non-Observable Two-Stage Mode Switch Scheduler (Zero Frame-1 RootShellView Invalidation)

@MainActor
private final class RootModeSwitchController {
    private var pendingTask: Task<Void, Never>?
    private var pendingTargetMode: AppMode?

    /// Stage 2 of top 5-mode switching: yields past Frame 1 so `StudioModeSwitcherCapsule`
    /// commits its gliding Indigo pill to CoreAnimation (< 4ms) before SwiftUI swaps the
    /// outgoing/incoming sidebar + detail views inside a non-animated transaction.
    /// Rapid taps across multiple tabs cancel prior pending swaps so intermediate tabs never mount.
    func scheduleSwitch(to mode: AppMode, store: AppStateStore) {
        pendingTask?.cancel()
        pendingTask = nil

        guard store.activeMode != mode else {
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
                store.activeMode = mode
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
                    .overlay(alignment: .top) {
                        RootCelebrationOverlayView()
                    }
                    .overlay(alignment: .bottom) {
                        RootHudToastOverlayView(extraBottom: 52)
                    }
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .modifier(RootScratchpadSheetModifier())
        .onChange(of: store.activeMode) { _, newMode in
            modeSwitchController.cancelIfExternalModeChanged(to: newMode)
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

    // MARK: - Regular Width Layout (ONE Root NavigationSplitView + Floating Mode Capsule)

    private var regularWorkspace: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            activeSidebarView
                .navigationSplitViewColumnWidth(
                    min: EditorialMetrics.sidebarMinWidth,
                    ideal: EditorialMetrics.sidebarIdealWidth,
                    max: EditorialMetrics.sidebarMaxWidth
                )
        } detail: {
            // Render the active workspace directly without an animated dual-view ZStack transition.
            // Keeping outgoing and incoming detail views mounted simultaneously causes colliding
            // `.toolbar` placements and UIKit UINavigationBar / UICollectionView crashes on real iPadOS.
            activeDetailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.ignoresSafeArea())
                .overlay(alignment: .top) {
                    RootCelebrationOverlayView()
                }
                .overlay(alignment: .bottom) {
                    RootHudToastOverlayView(extraBottom: 0)
                }
                .environment(\.isWorkspaceActive, true)
                .navigationTitle(detailNavigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    regularDetailToolbar
                }
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder
    private var activeSidebarView: some View {
        switch store.activeMode {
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
    private var activeDetailView: some View {
        switch store.activeMode {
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
                        compactDetailView(for: mode)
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
                compactSidebarView(for: mode)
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
            ChapterReaderView(chapterIdOverride: nil, scrollTargetSectionId: $scrollTargetSectionId)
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
        // `StudioModeSwitcherCapsule`. Here we schedule the non-animated workspace swap off Frame 1
        // with zero synchronous `@State` / `@Observable` mutations on `RootShellView`.
        // Never animate a full NavigationSplitView root swap across `.searchable` Lists and
        // `.toolbar` hierarchies — UIKit UISplitViewController / UINavigationBar diffing can crash
        // on real iPadOS 17/18/26.
        modeSwitchController.scheduleSwitch(to: mode, store: store)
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

private struct RootCelebrationOverlayView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let message = store.celebrationMessage {
                CelebrationToastBanner(message: message) {
                    if reduceMotion {
                        store.dismissCelebration()
                    } else {
                        withAnimation(EditorialMotion.quick) {
                            store.dismissCelebration()
                        }
                    }
                }
                .padding(.top, 12)
                .padding(.horizontal, 20)
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.hudPop, reduceMotion: reduceMotion),
            value: store.celebrationMessage
        )
    }
}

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

// MARK: - Floating Top Mode Switcher Capsule (iPadOS 26 Liquid Glass / Material Fallback)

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
        ViewThatFits(in: .horizontal) {
            capsuleBar(style: .activeIconAndText)
            capsuleBar(style: .textOnly)
            capsuleBar(style: .compactTextOnly)
            capsuleBar(style: .iconsOnly)
            compactModeMenuPill
        }
        .onChange(of: activeMode) { _, newMode in
            guard displayedMode != newMode else { return }
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                displayedMode = newMode
            }
        }
    }

    private func triggerSelection(_ mode: AppMode) {
        guard displayedMode != mode else { return }
        // Stage 1 (Frame 1, < 4ms): immediate haptic + local pill glide BEFORE the deferred workspace swap.
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
            displayedMode = mode
        }
        onSelect(mode)
    }

    @ViewBuilder
    private var compactModeMenuPill: some View {
        let labelContent = HStack(spacing: 6) {
            Image(systemName: displayedMode.systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
            Text(displayedMode.shortTitle)
                .font(.subheadline)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
        .fixedSize(horizontal: true, vertical: false)

        Menu {
            ForEach(AppMode.allCases) { mode in
                Button {
                    triggerSelection(mode)
                } label: {
                    if mode == displayedMode {
                        Label(mode.title, systemImage: "checkmark")
                    } else {
                        Label(mode.title, systemImage: mode.systemImage)
                    }
                }
            }
        } label: {
            if #available(iOS 26.0, *) {
                labelContent
                    .glassEffect(.regular.interactive(), in: Capsule())
            } else {
                labelContent
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .accessibilityLabel("切换学习模式，当前：\(displayedMode.title)")
    }

    private enum LabelStyle: String {
        case activeIconAndText
        case textOnly
        case compactTextOnly
        case iconsOnly
    }

    @ViewBuilder
    private func capsuleBar(style: LabelStyle) -> some View {
        let itemSpacing: CGFloat = {
            switch style {
            case .activeIconAndText: return 2
            case .textOnly: return 1
            case .compactTextOnly, .iconsOnly: return 0
            }
        }()
        let outerInset: CGFloat = (style == .compactTextOnly || style == .iconsOnly) ? 2 : 3

        let strip = HStack(spacing: itemSpacing) {
            ForEach(AppMode.allCases) { mode in
                modeButton(for: mode, style: style)
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
            value: displayedMode
        )
        .padding(.horizontal, outerInset)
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

    private func modeButton(for mode: AppMode, style: LabelStyle) -> some View {
        let isSelected = displayedMode == mode
        let horizontalPadding: CGFloat = {
            switch style {
            case .activeIconAndText: return 12
            case .textOnly: return 9
            case .compactTextOnly: return 6
            case .iconsOnly: return 9
            }
        }()

        return Button {
            triggerSelection(mode)
        } label: {
            HStack(spacing: 5) {
                switch style {
                case .activeIconAndText:
                    if isSelected {
                        Image(systemName: mode.systemImage)
                            .font(.caption.weight(.semibold))
                            .frame(width: 14)
                            .symbolEffect(.bounce.up.byLayer, value: displayedMode)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                    }
                    Text(mode.shortTitle)
                        .font(.subheadline)
                        .fontWeight(EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ))
                        .lineLimit(1)

                case .textOnly:
                    Text(mode.shortTitle)
                        .font(.footnote)
                        .fontWeight(EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ))
                        .lineLimit(1)

                case .compactTextOnly:
                    Text(mode.shortTitle)
                        .font(.caption)
                        .fontWeight(EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ))
                        .lineLimit(1)

                case .iconsOnly:
                    Image(systemName: mode.systemImage)
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .symbolEffect(.bounce.up.byLayer, value: isSelected)
                        .symbolEffectsRemoved(reduceMotion)
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, horizontalPadding)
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
                            id: "studioModeSelection-\(style.rawValue)",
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
