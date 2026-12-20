import SwiftUI

// MARK: - Application Entry Point

@main
struct HaskellLearningApp: App {
    @State private var store = AppStateStore()
    @State private var repository = CurriculumRepository()

    var body: some Scene {
        // Primary iPadOS Workspace Scene
        WindowGroup("λ Haskell") {
            EditorialSceneContainer(store: store, repository: repository) {
                RootShellView()
            }
        }
        .commands {
            HaskellLearningCommands(store: store, repository: repository)
        }

        // Secondary Multi-Window Scene: Independent Chapter Reader (Side-by-Side Comparison)
        WindowGroup("章节精读窗口", id: "chapter-window", for: Int.self) { $chapterId in
            EditorialSceneContainer(store: store, repository: repository) {
                StandaloneChapterWindowView(chapterId: chapterId ?? 1)
            }
        }
    }
}

// MARK: - Live Theme & Environment Wrapper

/// Resolves a precomputed `EditorialPalette` dynamically per scene so `@Environment(\.colorSchemeContrast)`
/// (iPadOS Increase Contrast) and `store.readerTheme` (Warm Paper / Deep Ink) update live with zero allocations.
private struct EditorialSceneContainer<Content: View>: View {
    let store: AppStateStore
    let repository: CurriculumRepository
    private let content: Content

    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    init(
        store: AppStateStore,
        repository: CurriculumRepository,
        @ViewBuilder content: () -> Content
    ) {
        self.store = store
        self.repository = repository
        self.content = content()
    }

    private var resolvedPalette: EditorialPalette {
        EditorialPalette.forTheme(
            store.readerTheme,
            highContrast: colorSchemeContrast == .increased
        )
    }

    var body: some View {
        let palette = resolvedPalette

        content
            .environment(store)
            .environment(repository)
            .environment(\.editorialPalette, palette)
            .preferredColorScheme(store.readerTheme == .ink ? .dark : .light)
            .tint(palette.accent)
            .task {
                await repository.loadCoreDatasetsIfNeeded()
            }
    }
}

// MARK: - iPadOS Hardware Keyboard Commands (Cmd-Hold Overlay)

private struct HaskellLearningCommands: Commands {
    let store: AppStateStore
    let repository: CurriculumRepository
    @Environment(\.openWindow) private var openWindow

    private var maxChapterId: Int {
        repository.chapters.last?.id ?? 18
    }

    var body: some Commands {
        CommandMenu("学习模式") {
            ForEach(AppMode.allCases) { mode in
                Button {
                    store.activeMode = mode
                } label: {
                    Label(mode.title, systemImage: mode.systemImage)
                }
                .keyboardShortcut(mode.shortcutDigit, modifiers: .command)
            }
        }

        CommandMenu("工作区与阅读") {
            Button("上一章") {
                store.activeMode = .reader
                store.activeChapterId = max(1, store.activeChapterId - 1)
            }
            .keyboardShortcut("[", modifiers: .command)
            .disabled(store.activeChapterId <= 1)

            Button("下一章") {
                store.activeMode = .reader
                store.activeChapterId = min(maxChapterId, store.activeChapterId + 1)
            }
            .keyboardShortcut("]", modifiers: .command)
            .disabled(store.activeChapterId >= maxChapterId)

            Divider()

            Button(store.readerTheme == .paper ? "切换至深墨 Ink 主题" : "切换至暖纸 Paper 主题") {
                store.readerTheme.toggle()
            }
            .keyboardShortcut("t", modifiers: .command)

            Button(store.showScratchpad ? "关闭 Pencil 演算板" : "打开 Pencil 演算板") {
                store.showScratchpad.toggle()
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])

            Divider()

            Button("在新窗口精读当前章节") {
                openWindow(id: "chapter-window", value: store.activeChapterId)
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
        }
    }
}

// MARK: - Secondary Scene: Independent Chapter Window

struct StandaloneChapterWindowView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette

    @State private var currentChapterId: Int
    @State private var scrollTargetSectionId: String? = nil
    @State private var showLocalScratchpad: Bool = false

    init(chapterId: Int) {
        _currentChapterId = State(initialValue: max(chapterId, 1))
    }

    private var maxChapterId: Int {
        repository.chapters.last?.id ?? 18
    }

    private var windowTitle: String {
        if let chapter = repository.chapter(id: currentChapterId) {
            return "第 \(chapter.formattedNumber) 章 · \(chapter.title)"
        }
        return "第 \(String(format: "%02d", currentChapterId)) 章精读"
    }

    var body: some View {
        NavigationStack {
            Group {
                if repository.isCoreLoaded {
                    ChapterReaderView(
                        chapterIdOverride: currentChapterId,
                        scrollTargetSectionId: $scrollTargetSectionId
                    )
                    .id(currentChapterId)
                } else {
                    EditorialLoadingSplashView()
                }
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle(windowTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        currentChapterId = max(1, currentChapterId - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(currentChapterId <= 1)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("上一章")

                    Button {
                        currentChapterId = min(maxChapterId, currentChapterId + 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(currentChapterId >= maxChapterId)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("下一章")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        store.readerTheme.toggle()
                    } label: {
                        Image(systemName: store.readerTheme == .paper ? "moon.stars" : "sun.max")
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel(store.readerTheme == .paper ? "切换至深墨 Ink 主题" : "切换至暖纸 Paper 主题")

                    Button {
                        showLocalScratchpad = true
                    } label: {
                        Image(systemName: "pencil.tip.crop.circle")
                    }
                    .hoverEffect(.highlight)
                    .accessibilityLabel("打开本章 Apple Pencil 演算板")
                }
            }
        }
        .sheet(isPresented: $showLocalScratchpad) {
            PencilScratchpadView(chapterId: currentChapterId)
                .presentationDetents([.large])
        }
    }
}
