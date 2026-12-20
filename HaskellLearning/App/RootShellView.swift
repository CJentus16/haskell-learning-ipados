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

    // Compact size class navigation state (Slide Over & 1/3 Split View)
    @State private var compactTab: CompactRootTab = .reader
    @State private var compactMorePath: [AppMode] = []
    @State private var showCompactChapterSheet: Bool = false

    private static let coreModes: [AppMode] = [.reader, .reduction, .typeclass, .h99]
    private static let advancedModes: [AppMode] = [.patterns, .flashcards, .sandbox, .hackage]

    private var inspectorPresentedBinding: Binding<Bool> {
        Binding(
            get: { store.showGhciInspector && store.activeMode != .sandbox },
            set: { store.showGhciInspector = $0 }
        )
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
                        withAnimation(.easeOut(duration: 0.2)) {
                            store.dismissCelebration()
                        }
                    }
                }
                .padding(.top, 12)
                .padding(.horizontal, 20)
                .zIndex(100)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: store.celebrationMessage)
        .sheet(isPresented: scratchpadPresentedBinding) {
            PencilScratchpadView(chapterId: store.activeChapterId)
                .presentationDetents([.large])
        }
        .onChange(of: store.activeMode) { _, newMode in
            syncCompactNavigation(for: newMode)
        }
        .onAppear {
            syncCompactNavigation(for: store.activeMode)
        }
    }

    // MARK: - Regular Width Layout (NavigationSplitView + Trailing GHCi Inspector)

    private var regularWorkspace: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            regularSidebar
                .navigationSplitViewColumnWidth(min: 268, ideal: 304, max: 356)
                .toolbar(.hidden, for: .navigationBar)
        } detail: {
            activeWorkspaceView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.ignoresSafeArea())
                .navigationTitle(detailNavigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    regularDetailToolbar
                }
        }
        .navigationSplitViewStyle(.balanced)
        .inspector(isPresented: inspectorPresentedBinding) {
            GhciWorkbenchView(isEmbedded: false)
                .inspectorColumnWidth(min: 320, ideal: 390, max: 480)
        }
    }

    private var regularSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            sidebarMasthead

            HairlineDivider()

            if store.activeMode == .reader {
                // Compact 2-column mode grid keeps all 8 modes one tap away
                // while reserving generous vertical space for the 14-chapter outline.
                compactModeGridInSidebar
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)

                HairlineDivider(structural: true)

                ChapterSidebarView(selectedSectionId: $scrollTargetSectionId)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        sidebarModeSection(title: "核心学习", modes: Self.coreModes)
                        sidebarModeSection(title: "进阶与工具", modes: Self.advancedModes)
                        sidebarQuickResumeCard
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 14)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(palette.folio.ignoresSafeArea())
    }

    private var sidebarMasthead: some View {
        HStack(spacing: 10) {
            LottieAnimationView(
                name: "lambda_masthead_pulse",
                loopMode: .loop,
                speed: 0.9,
                isPlaying: true,
                isDarkTheme: palette.isDark
            )
            .frame(width: 38, height: 38)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("λ Haskell")
                    .font(EditorialFonts.subheading)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)

                Text("已精读 \(store.completedChapterIds.count)/14 章 · H-99 \(store.solvedH99Ids.count) 题")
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
            sidebarGridGroup(label: "核心学习", modes: Self.coreModes)
            sidebarGridGroup(label: "进阶与工具", modes: Self.advancedModes)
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
                    GridItem(.flexible(), spacing: 6)
                ],
                spacing: 6
            ) {
                ForEach(modes) { mode in
                    let isSelected = store.activeMode == mode
                    Button {
                        selectMode(mode)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: mode.systemImage)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                                .frame(width: 16)

                            Text(mode.shortTitle)
                                .font(EditorialFonts.footnote)
                                .fontWeight(EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ))
                                .foregroundStyle(isSelected ? palette.ink : palette.secondaryInk)
                                .lineLimit(1)

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                .fill(isSelected ? palette.accentTint : palette.canvas.opacity(0.65))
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
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)
                .padding(.horizontal, 8)

            VStack(spacing: 4) {
                ForEach(modes) { mode in
                    let isSelected = store.activeMode == mode
                    Button {
                        selectMode(mode)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: mode.systemImage)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                                .frame(width: 22)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.title)
                                    .font(EditorialFonts.captionProse)
                                    .fontWeight(EditorialFonts.weight(
                                        for: legibilityWeight,
                                        regular: isSelected ? .semibold : .medium,
                                        bold: .bold
                                    ))
                                    .foregroundStyle(isSelected ? palette.ink : palette.secondaryInk)

                                Text(mode.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            if let badgeText = progressBadgeText(for: mode) {
                                Text(badgeText)
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? palette.accentTint : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent.opacity(palette.isHighContrast ? 0.85 : 0.42) : Color.clear,
                                    lineWidth: 1
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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

    private var sidebarQuickResumeCard: some View {
        let currentChapter = repository.chapter(id: store.activeChapterId)
        return VStack(alignment: .leading, spacing: 8) {
            HairlineDivider()

            Text("继续精读")
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)
                .padding(.horizontal, 8)

            Button {
                store.activeMode = .reader
            } label: {
                HStack(spacing: 10) {
                    Text(String(format: "%02d", store.activeChapterId))
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(currentChapter?.title ?? "第 \(store.activeChapterId) 章")
                            .font(EditorialFonts.footnote)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)

                        Text(currentChapter?.lyahTitle ?? "返回 LYAH 精读正文")
                            .font(.caption2)
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.accent)
                }
                .padding(10)
                .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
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
        if mode == .sandbox {
            Button("打开独立 GHCi 窗口", systemImage: "macwindow.badge.plus") {
                openWindow(id: "ghci-window")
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

            if store.activeMode != .sandbox {
                Button {
                    store.showGhciInspector.toggle()
                } label: {
                    Label(
                        store.showGhciInspector ? "收起 GHCi" : "GHCi 侧栏",
                        systemImage: store.showGhciInspector ? "sidebar.trailing" : "terminal"
                    )
                }
                .hoverEffect(.highlight)
                .accessibilityLabel(store.showGhciInspector ? "收起右侧 GHCi 侧栏" : "展开右侧 GHCi 侧栏")
            }

            Button {
                openWindow(id: "ghci-window")
            } label: {
                Label("独立 GHCi 窗口", systemImage: "macwindow.badge.plus")
            }
            .hoverEffect(.highlight)
            .accessibilityLabel("打开独立 GHCi 窗口")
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

            // Tab 4: Tools & Practice Hub (H-99, Patterns, Flashcards, GHCi, Hackage)
            NavigationStack(path: $compactMorePath) {
                compactToolsHubView
                    .navigationTitle("练习与工具")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        compactTrailingToolbar
                    }
                    .navigationDestination(for: AppMode.self) { mode in
                        workspaceView(for: mode)
                            .navigationTitle(mode.title)
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                compactTrailingToolbar
                            }
                    }
            }
            .tabItem {
                Label("工具", systemImage: "square.grid.2x2")
            }
            .tag(CompactRootTab.tools)
        }
        .onChange(of: compactTab) { _, newTab in
            switch newTab {
            case .reader:
                if store.activeMode != .reader { store.activeMode = .reader }
            case .reduction:
                if store.activeMode != .reduction { store.activeMode = .reduction }
            case .typeclass:
                if store.activeMode != .typeclass { store.activeMode = .typeclass }
            case .tools:
                if let top = compactMorePath.last, store.activeMode != top {
                    store.activeMode = top
                }
            }
        }
        .sheet(isPresented: $showCompactChapterSheet) {
            NavigationStack {
                ChapterSidebarView(selectedSectionId: $scrollTargetSectionId)
                    .navigationTitle("14 章精读目录")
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
        .sheet(isPresented: inspectorPresentedBinding) {
            NavigationStack {
                GhciWorkbenchView(isEmbedded: false)
                    .navigationTitle("GHCi 交互求值")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("关闭") {
                                store.showGhciInspector = false
                            }
                            .hoverEffect(.highlight)
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var compactToolsHubView: some View {
        let toolModes: [AppMode] = [.h99, .patterns, .flashcards, .sandbox, .hackage]

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(
                    eyebrow: "λ HASKELL WORKBENCH",
                    title: "进阶练习与速查工具",
                    subtitle: "适配分屏与侧拉模式的完整功能入口"
                )

                ForEach(toolModes) { mode in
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

                HairlineDivider()
                    .padding(.top, 4)

                Button {
                    openWindow(id: "ghci-window")
                } label: {
                    Label("在独立窗口打开 GHCi 工作台", systemImage: "macwindow.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(EditorialOutlineButtonStyle())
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
                store.showGhciInspector.toggle()
            } label: {
                Image(systemName: "terminal")
            }
            .hoverEffect(.highlight)
            .accessibilityLabel("打开 GHCi 面板")

            Button {
                store.readerTheme.toggle()
            } label: {
                Image(systemName: store.readerTheme == .paper ? "moon.stars" : "sun.max")
            }
            .hoverEffect(.highlight)
            .accessibilityLabel(store.readerTheme == .paper ? "切换至深墨 Ink 主题" : "切换至暖纸 Paper 主题")
        }
    }

    // MARK: - Active Workspace Router

    @ViewBuilder
    private var activeWorkspaceView: some View {
        workspaceView(for: store.activeMode)
    }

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
        case .h99:
            H99ArenaView()
        case .patterns:
            PatternsCheatsheetView()
        case .flashcards:
            FlashcardsStudyView()
        case .sandbox:
            GhciWorkbenchView(isEmbedded: true)
        case .hackage:
            HackageExplorerView()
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
        if reduceMotion {
            store.activeMode = mode
        } else {
            withAnimation(.easeInOut(duration: 0.16)) {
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
        case .h99, .patterns, .flashcards, .sandbox, .hackage:
            compactTab = .tools
            if compactMorePath.last != mode {
                compactMorePath = [mode]
            }
        }
    }

    private func progressBadgeText(for mode: AppMode) -> String? {
        switch mode {
        case .reader:
            return "\(store.completedChapterIds.count)/14"
        case .h99:
            let total = repository.h99Dataset.problems.count
            return total > 0 ? "\(store.solvedH99Ids.count)/\(total)" : nil
        case .flashcards:
            let total = repository.flashcards.count
            let mastered = store.flashcardMastery.values.filter { $0 == 3 }.count
            return total > 0 ? "\(mastered)/\(total)" : nil
        case .patterns:
            let count = repository.fpPatterns.count
            return count > 0 ? "\(count) 篇" : nil
        default:
            return nil
        }
    }
}

// MARK: - Compact Tab Identifier

private enum CompactRootTab: Hashable {
    case reader
    case reduction
    case typeclass
    case tools
}

// MARK: - Calm Editorial Loading Splash

struct EditorialLoadingSplashView: View {
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        VStack(spacing: 18) {
            LottieAnimationView(
                name: "lambda_masthead_pulse",
                loopMode: .loop,
                speed: 1.0,
                isPlaying: true,
                isDarkTheme: palette.isDark
            )
            .frame(width: 96, height: 96)
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("λ Haskell")
                    .font(EditorialFonts.displayTitle)
                    .foregroundStyle(palette.ink)

                Text("Learn You a Haskell · iPadOS 交互式中文专著")
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.secondaryInk)
            }

            HStack(spacing: 10) {
                ProgressView()
                    .tint(palette.accent)
                Text("正在载入 14 章专著、归约引擎与 H-99 题库…")
                    .font(EditorialFonts.footnote)
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.top, 6)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("正在载入 Haskell 交互式学习专著")
    }
}
