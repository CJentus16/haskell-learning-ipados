import SwiftUI
#if DEBUG
import UIKit
#endif

// MARK: - Application Entry Point

@main
struct HaskellLearningApp: App {
    @State private var store: AppStateStore
    @State private var repository = CurriculumRepository()

    init() {
        let initialStore = AppStateStore()
        #if DEBUG
        Self.applyDebugLaunchArguments(to: initialStore)
        #endif
        _store = State(initialValue: initialStore)
    }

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

    #if DEBUG
    /// Supports deterministic QA & screenshot capture on iPad Simulator:
    ///   -launchMode <reader|reduction|typeclass|hackage|patterns|flashcards>
    ///   -appearance <system|light|paper|dark>
    ///   -hideSidebar
    ///   -landscape
    ///   -chapter <1..18>
    ///   -flipCard
    ///   -selectFlashcard <0-based index>
    ///   -showAppearancePopover
    @MainActor
    private static func applyDebugLaunchArguments(to store: AppStateStore) {
        let args = ProcessInfo.processInfo.arguments

        if let modeIndex = args.firstIndex(of: "-launchMode"), modeIndex + 1 < args.count {
            let rawMode = args[modeIndex + 1].lowercased()
            if let mode = AppMode(rawValue: rawMode) {
                store.activeMode = mode
            }
        }

        if let appearanceIndex = args.firstIndex(of: "-appearance"), appearanceIndex + 1 < args.count {
            let rawAppearance = args[appearanceIndex + 1].lowercased()
            if let appearance = ReaderAppearance(rawValue: rawAppearance) {
                store.readerAppearance = appearance
            }
        }

        if args.contains("-hideSidebar") {
            store.initialHideSidebar = true
        }

        if let chapterIndex = args.firstIndex(of: "-chapter"), chapterIndex + 1 < args.count,
           let chapterId = Int(args[chapterIndex + 1]), chapterId >= 1 {
            store.activeChapterId = chapterId
        }

        if args.contains("-flipCard") {
            store.debugAutoFlipCard = true
        }

        if let cardIndexArg = args.firstIndex(of: "-selectFlashcard"), cardIndexArg + 1 < args.count,
           let cardIndex = Int(args[cardIndexArg + 1]), cardIndex >= 0 {
            store.debugFlashcardIndex = cardIndex
        }

        if args.contains("-showAppearancePopover") {
            store.debugShowAppearancePopover = true
        }
    }
    #endif
}

// MARK: - Live Adaptive Studio Theme & Environment Wrapper

private struct EditorialSceneContainer<Content: View>: View {
    let store: AppStateStore
    let repository: CurriculumRepository
    private let content: Content

    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    #if DEBUG
    @State private var didRequestDebugLandscape: Bool = false
    #endif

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
        EditorialPalette.forAppearance(
            store.readerAppearance,
            systemScheme: systemColorScheme,
            highContrast: colorSchemeContrast == .increased
        )
    }

    var body: some View {
        let palette = resolvedPalette

        content
            .environment(store)
            .environment(repository)
            .environment(\.editorialPalette, palette)
            .preferredColorScheme(store.readerAppearance.preferredColorScheme)
            .tint(palette.accent)
            .task {
                await repository.loadCoreDatasetsIfNeeded()
                #if DEBUG
                requestDebugLandscapeIfNeeded()
                #endif
            }
            #if DEBUG
            .onAppear {
                requestDebugLandscapeIfNeeded()
            }
            #endif
    }

    #if DEBUG
    @MainActor
    private func requestDebugLandscapeIfNeeded() {
        guard !didRequestDebugLandscape,
              ProcessInfo.processInfo.arguments.contains("-landscape") else { return }
        if let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first {
            didRequestDebugLandscape = true
            windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
        }
    }
    #endif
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

            Menu("外观主题") {
                ForEach(ReaderAppearance.studioSwatches) { appearance in
                    Button {
                        store.readerAppearance = appearance
                    } label: {
                        Label(appearance.displayName, systemImage: appearance.iconName)
                    }
                }
            }

            Button("切换外观主题") {
                store.readerAppearance.cycle()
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
            }
        }
    }
}
