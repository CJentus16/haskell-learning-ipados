import SwiftUI

// MARK: - Adaptive Root Shell View (iPadOS 17.0+)

struct RootShellView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.openWindow) private var openWindow

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var scrollTargetSectionId: String? = nil

    // Keep-alive lazy mounted modes so switching sections never destroys/recreates heavy views.
    @State private var mountedModes: Set<AppMode> = [.reader]

    // Compact size class navigation state (Slide Over & 1/3 Split View)
    @State private var compactTab: CompactRootTab = .reader
    @State private var compactMorePath: [AppMode] = []
    @State private var showCompactChapterSheet: Bool = false

    private static let coreModes: [AppMode] = [.reader, .reduction, .typeclass]
    private static let referenceModes: [AppMode] = [.hackage, .patterns, .flashcards]

    private var totalChapters: Int {
        max(repository.chapters.count, 1)
    }

    private var scratchpadPresentedBinding: Binding<Bool> {
        Binding(
            get: { store.showScratchpad },
            set: { store.showScratchpad = $0 }
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                if !repository.isCoreLoaded {
                    EditorialLoadingSplashView()
                } else if sizeClass == .regular {
                    regularWorkspace
                } else {
                    compactWorkspace
                }
            }
            .background(palette.canvas.ignoresSafeArea())

            // Floating Celebration Toast Banner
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
                .zIndex(100)
            }
        }
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: store.celebrationMessage)
        .sheet(isPresented: scratchpadPresentedBinding) {
            PencilScratchpadView(chapterId: store.activeChapterId)
                .presentationDetents([.large])
        }
        .onChange(of: store.activeMode) { _, newMode in
            mountedModes.insert(newMode)
            syncCompactNavigation(for: newMode)
        }
        .onAppear {
            mountedModes.insert(store.activeMode)
            syncCompactNavigation(for: store.activeMode)
        }
    }

    // MARK: - Regular Width Layout (NavigationSplitView + Keep-Alive Workspaces)

    private var regularWorkspace: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            regularSidebar
                .navigationSplitViewColumnWidth(min: 268, ideal: EditorialMetrics.catalogWidth, max: 356)
                .toolbar(.hidden, for: .navigationBar)
        } detail: {
            keepAliveWorkspaceDeck
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.ignoresSafeArea())
                .navigationTitle(detailNavigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    regularDetailToolbar
                }
        }
        .navigationSplitViewStyle(.balanced)
    }

    /// Lazily mounts each visited mode once and keeps it alive in a GPU-composited ZStack,
    /// passing `\.isWorkspaceActive` = false to hidden modes so timers/Lottie pause automatically.
    private var keepAliveWorkspaceDeck: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if mountedModes.contains(mode) {
                    let isActive = store.activeMode == mode
                    workspaceView(for: mode)
                        .environment(\.isWorkspaceActive, isActive)
                        .opacity(isActive ? 1 : 0)
                        .allowsHitTesting(isActive)
                        .accessibilityHidden(!isActive)
                        .zIndex(isActive ? 1 : 0)
                }
            }
        }
    }

    private var regularSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            sidebarMasthead

            HairlineDivider()

            if store.activeMode == .reader {
                // Compact 2-column mode grid keeps all 6 modes one tap away
                // while reserving generous vertical space for the chapter directory.
                compactModeGridInSidebar
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)

                HairlineDivider(structural: true)

                ChapterSidebarView(selectedSectionId: $scrollTargetSectionId)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        sidebarModeSection(title: "核心研读", modes: Self.coreModes)
                        sidebarModeSection(title: "速查与精进", modes: Self.referenceModes)
                        sidebarQuickResumeCard
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(palette.folio.ignoresSafeArea())
    }

    private var sidebarMasthead: some View {
        HStack(spacing: 10) {
            EditorialStaticBrandMark(size: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text("λ Haskell")
                    .font(EditorialFonts.subheading)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)

                Text("已精读 \(store.completedChapterCount)/\(totalChapters) 章 · 已掌握 \(store.masteredFlashcardCount) 卡")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if store.activeMode == .reader {
                Button {
                    openWindow(id: "chapter-window", value: store.activeChapterId)
                } label: {
                    Image(systemName: "rectangle.badge.plus")
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 32, height: 32)
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("在新窗口打开当前章节")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var compactModeGridInSidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            sidebarGridGroup(label: "核心研读", modes: Self.coreModes)
            sidebarGridGroup(label: "速查与精进", modes: Self.referenceModes)
        }
    }

    private func sidebarGridGroup(label: String, modes: [AppMode]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)
                .padding(.leading, 2)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6)
                ],
                spacing: 6
            ) {
                ForEach(modes) { mode in
                    let isSelected = store.activeMode == mode
                    Button {
                        selectMode(mode)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: mode.systemImage)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)

                            Text(mode.shortTitle)
                                .font(.caption2)
                                .fontWeight(EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ))
                                .foregroundStyle(isSelected ? palette.ink : palette.secondaryInk)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .fill(isSelected ? palette.accentTint : palette.canvas.opacity(0.75))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent.opacity(palette.isHighContrast ? 0.85 : 0.45) : palette.hairline,
                                    lineWidth: isSelected ? 1.25 : 0.75
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .contextMenu {
                        modeContextMenu(for: mode)
                    }
                    .accessibilityLabel("\(mode.title)，\(mode.subtitle)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func sidebarModeSection(title: String, modes: [AppMode]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            EditorialCatalogSectionHeader(title)

            ForEach(modes) { mode in
                let isSelected = store.activeMode == mode
                EditorialCatalogRow(
                    title: mode.title,
                    subtitle: mode.subtitle,
                    isSelected: isSelected,
                    action: { selectMode(mode) }
                ) {
                    Image(systemName: mode.systemImage)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .frame(width: 22)
                } trailing: {
                    if let badgeText = progressBadgeText(for: mode) {
                        Text(badgeText)
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                    }
                }
                .contextMenu {
                    modeContextMenu(for: mode)
                }
            }
        }
    }

    private var sidebarQuickResumeCard: some View {
        let currentChapter = repository.chapter(id: store.activeChapterId)
        return VStack(alignment: .leading, spacing: 6) {
            HairlineDivider()
                .padding(.vertical, 4)

            EditorialCatalogSectionHeader("继续精读")

            EditorialCatalogRow(
                title: currentChapter?.title ?? "第 \(store.activeChapterId) 章",
                subtitle: currentChapter?.lyahTitle ?? "返回 Haskell 精读正文",
                isSelected: false,
                action: { selectMode(.reader) }
            ) {
                EditorialCatalogIndexBadge(String(format: "%02d", store.activeChapterId), isSelected: true)
            } trailing: {
                Image(systemName: "arrow.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.accent)
            }
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.catalogRowCornerRadius, style: .continuous)
                    .fill(palette.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.catalogRowCornerRadius, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
            )
            .accessibilityLabel("返回第 \(store.activeChapterId) 章精读")
        }
    }

    @ViewBuilder
    private func modeContextMenu(for mode: AppMode) -> some View {
        Button("切换到 \(mode.title)", systemImage: mode.systemImage) {
            selectMode(mode)
        }
        if mode == .reader {
            Button("在新窗口精读当前章节", systemImage: "rectangle.badge.plus") {
                openWindow(id: "chapter-window", value: store.activeChapterId)
            }
        }
    }

    @ToolbarContentBuilder
    private var regularDetailToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                store.readerTheme.toggle()
            } label: {
                Label(
                    store.readerTheme == .paper ? "深墨 Ink" : "暖纸 Paper",
                    systemImage: store.readerTheme == .paper ? "moon.stars" : "sun.max"
                )
            }
            .hoverEffect(.highlight)
            .accessibilityLabel(store.readerTheme == .paper ? "切换至深墨 Ink 主题" : "切换至暖纸 Paper 主题")

            Button {
                store.showScratchpad.toggle()
            } label: {
                Label("演算板", systemImage: "pencil.tip.crop.circle")
            }
            .hoverEffect(.highlight)
            .accessibilityLabel("打开 Apple Pencil 推导演算板")
        }
    }

    // MARK: - Compact Width Layout (Slide Over & 1/3 Split View)

    private var compactWorkspace: some View {
        TabView(selection: $compactTab) {
            // Tab 1: Chapter Reader + Sheet Chapter Outline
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
                        Button {
                            showCompactChapterSheet = true
                        } label: {
                            Image(systemName: "list.bullet.indent")
                        }
                        .hoverEffect(.highlight)
                        .accessibilityLabel("打开章节目录")
                    }
                    compactTrailingToolbar
                }
            }
            .tabItem {
                Label("精读", systemImage: AppMode.reader.systemImage)
            }
            .tag(CompactRootTab.reader)

            // Tab 2: Reduction Lab
            NavigationStack {
                ReductionLabView()
                    .environment(\.isWorkspaceActive, compactTab == .reduction)
                    .navigationTitle(AppMode.reduction.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        compactTrailingToolbar
                    }
            }
            .tabItem {
                Label("归约", systemImage: AppMode.reduction.systemImage)
            }
            .tag(CompactRootTab.reduction)

            // Tab 3: Typeclass Graph & Typed Holes
            NavigationStack {
                TypeclassGraphView()
                    .environment(\.isWorkspaceActive, compactTab == .typeclass)
                    .navigationTitle(AppMode.typeclass.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        compactTrailingToolbar
                    }
            }
            .tabItem {
                Label("图谱", systemImage: AppMode.typeclass.systemImage)
            }
            .tag(CompactRootTab.typeclass)

            // Tab 4: Reference & Mastery Hub (Hackage, Patterns, Flashcards)
            NavigationStack(path: $compactMorePath) {
                compactReferenceHubView
                    .navigationTitle("速查与精进")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        compactTrailingToolbar
                    }
                    .navigationDestination(for: AppMode.self) { mode in
                        workspaceView(for: mode)
                            .environment(\.isWorkspaceActive, compactTab == .reference && compactMorePath.last == mode)
                            .navigationTitle(mode.title)
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                compactTrailingToolbar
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
        .sheet(isPresented: $showCompactChapterSheet) {
            NavigationStack {
                ChapterSidebarView(selectedSectionId: $scrollTargetSectionId)
                    .navigationTitle("精读章节目录")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") {
                                showCompactChapterSheet = false
                            }
                            .hoverEffect(.highlight)
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .onChange(of: store.activeChapterId) { _, _ in
                showCompactChapterSheet = false
            }
            .onChange(of: scrollTargetSectionId) { _, newValue in
                if newValue != nil {
                    showCompactChapterSheet = false
                }
            }
        }
    }

    private var compactReferenceHubView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(
                    eyebrow: "λ HASKELL REFERENCE & MASTERY",
                    title: "速查与精进工作区",
                    subtitle: "Hackage 签名索引、生产级实战模式与间隔复习记忆卡"
                )

                VStack(spacing: 8) {
                    ForEach(Self.referenceModes) { mode in
                        NavigationLink(value: mode) {
                            HStack(spacing: 12) {
                                Image(systemName: mode.systemImage)
                                    .font(.title3)
                                    .foregroundStyle(palette.accent)
                                    .frame(width: 38, height: 38)
                                    .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text(mode.title)
                                            .font(EditorialFonts.cardTitle)
                                            .foregroundStyle(palette.ink)

                                        if let badge = progressBadgeText(for: mode) {
                                            EditorialBadge(badge, tone: .accent)
                                        }
                                    }

                                    Text(mode.subtitle)
                                        .font(EditorialFonts.footnote)
                                        .foregroundStyle(palette.secondaryInk)
                                        .multilineTextAlignment(.leading)
                                }

                                Spacer(minLength: 8)

                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.mutedInk)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                            .background(palette.folio, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("\(mode.title)，\(mode.subtitle)")
                    }
                }
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
    }

    @ToolbarContentBuilder
    private var compactTrailingToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                store.showScratchpad = true
            } label: {
                Image(systemName: "pencil.tip.crop.circle")
            }
            .hoverEffect(.highlight)
            .accessibilityLabel("打开 Apple Pencil 演算板")

            Button {
                store.readerTheme.toggle()
            } label: {
                Image(systemName: store.readerTheme == .paper ? "moon.stars" : "sun.max")
            }
            .hoverEffect(.highlight)
            .accessibilityLabel(store.readerTheme == .paper ? "切换至深墨 Ink 主题" : "切换至暖纸 Paper 主题")
        }
    }

    // MARK: - Workspace Router

    @ViewBuilder
    private func workspaceView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterReaderView(
                chapterIdOverride: nil,
                scrollTargetSectionId: $scrollTargetSectionId
            )
        case .reduction:
            ReductionLabView()
        case .typeclass:
            TypeclassGraphView()
        case .hackage:
            HackageExplorerView()
        case .patterns:
            PatternsCheatsheetView()
        case .flashcards:
            FlashcardsStudyView()
        }
    }

    // MARK: - Helpers

    private var detailNavigationTitle: String {
        if store.activeMode == .reader, let chapter = repository.chapter(id: store.activeChapterId) {
            return "Ch.\(chapter.formattedNumber) · \(chapter.title)"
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
        mountedModes.insert(mode)
        if reduceMotion {
            store.activeMode = mode
        } else {
            withAnimation(EditorialMotion.quick) {
                store.activeMode = mode
            }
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
        case .hackage, .patterns, .flashcards:
            compactTab = .reference
            if compactMorePath.last != mode {
                compactMorePath = [mode]
            }
        }
    }

    private func progressBadgeText(for mode: AppMode) -> String? {
        switch mode {
        case .reader:
            return "\(store.completedChapterCount)/\(totalChapters)"
        case .reduction:
            let count = repository.reductionScenarios.count
            return count > 0 ? "\(count) 组" : nil
        case .typeclass:
            let count = repository.typeclassGraph.nodes.count
            return count > 0 ? "\(count) 类" : nil
        case .hackage:
            let count = repository.hackageSignatures.count
            return count > 0 ? "\(count)+ 签名" : nil
        case .patterns:
            let count = repository.fpPatterns.count
            return count > 0 ? "\(count) 篇" : nil
        case .flashcards:
            let total = repository.flashcards.count
            return total > 0 ? "\(store.masteredFlashcardCount)/\(total)" : nil
        }
    }
}

// MARK: - Compact Tab Identifier

private enum CompactRootTab: Hashable {
    case reader
    case reduction
    case typeclass
    case reference
}

// MARK: - Calm Static Editorial Loading Splash (Zero Spinning Icons)

struct EditorialLoadingSplashView: View {
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        VStack(spacing: 16) {
            EditorialStaticBrandMark(size: 72)

            VStack(spacing: 6) {
                Text("λ Haskell")
                    .font(EditorialFonts.chapterTitle)
                    .foregroundStyle(palette.ink)

                Text("正在准备纯函数式精读专著与归约工作区…")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
    }
}
