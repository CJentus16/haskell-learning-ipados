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
            .onOpenURL { url in
                handleIncomingURL(url)
            }
        }

        // Secondary Multi-Window Scene: Independent Chapter Reader (Side-by-Side Comparison)
        WindowGroup("章节精读窗口", id: "chapter-window", for: Int.self) { $chapterId in
            EditorialSceneContainer(store: store, repository: repository) {
                StandaloneChapterWindowView(chapterId: chapterId ?? 1)
            }
        }
    }

    @MainActor
    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "haskelllearning" else { return }

        let host = url.host?.lowercased() ?? ""
        let pathComponents = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

        func queryValue(_ names: String...) -> String? {
            for name in names {
                if let val = queryItems.first(where: { $0.name.lowercased() == name })?.value {
                    let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { return trimmed }
                }
            }
            return nil
        }

        let route: String
        let args: [String]
        if !host.isEmpty {
            route = host
            args = pathComponents
        } else if let first = pathComponents.first {
            route = first.lowercased()
            args = Array(pathComponents.dropFirst())
        } else {
            return
        }

        func performInstant(_ action: () -> Void) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction, action)
        }

        switch route {
        case "chapter":
            let rawChapterId = args.first ?? queryValue("id")
            guard let rawChapterId, let chapterId = Int(rawChapterId) else { return }
            let maxId = max(repository.chapters.last?.id ?? 20, 20)
            let clamped = min(max(chapterId, 1), maxId)
            let sectionId = (args.count >= 2 ? args[1] : queryValue("section", "sec"))?
                .trimmingCharacters(in: .whitespacesAndNewlines)

            performInstant {
                if let sectionId, !sectionId.isEmpty {
                    store.jumpToSection(chapterId: clamped, sectionId: sectionId)
                } else {
                    store.jumpToChapter(clamped)
                }
            }

        case "reduction":
            guard let scenarioId = (args.first ?? queryValue("id"))?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !scenarioId.isEmpty else { return }
            Task { @MainActor in
                await repository.loadCoreDatasetsIfNeeded()
                let resolvedId = repository.reductionScenario(id: scenarioId)?.id
                    ?? repository.reductionScenarios.first(where: { $0.id.caseInsensitiveCompare(scenarioId) == .orderedSame })?.id
                    ?? scenarioId
                performInstant {
                    store.jumpToReduction(resolvedId)
                }
            }

        case "typeclass":
            guard let nodeId = (args.first ?? queryValue("id"))?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !nodeId.isEmpty else { return }
            Task { @MainActor in
                await repository.ensureCoreSecondaryLoaded()
                let resolvedId = repository.typeclassNode(id: nodeId)?.id
                    ?? repository.typeclassGraph.nodes.first(where: { $0.id.caseInsensitiveCompare(nodeId) == .orderedSame })?.id
                    ?? nodeId
                performInstant {
                    store.jumpToTypeclass(resolvedId)
                }
            }

        case "typedhole", "typed-hole", "hole":
            guard let holeId = (args.first ?? queryValue("id"))?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !holeId.isEmpty else { return }
            Task { @MainActor in
                await repository.ensureCoreSecondaryLoaded()
                let resolvedId = repository.typedHole(id: holeId)?.id
                    ?? repository.typeclassGraph.typedHoles.first(where: { $0.id.caseInsensitiveCompare(holeId) == .orderedSame })?.id
                    ?? holeId
                performInstant {
                    store.jumpToTypedHole(resolvedId)
                }
            }

        case "hackage":
            let rawTarget = args.isEmpty ? queryValue("id", "q", "query") : args.joined(separator: "/")
            guard let target = rawTarget?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !target.isEmpty else { return }
            Task { @MainActor in
                await repository.loadCoreDatasetsIfNeeded()
                let curatedMatch = repository.hackageSignature(id: target)
                    ?? repository.hackageSignatures.first(where: { $0.id.caseInsensitiveCompare(target) == .orderedSame })
                performInstant {
                    if let curatedMatch {
                        store.jumpToHackageCurated(id: curatedMatch.id)
                    } else {
                        store.jumpToHackage(query: target)
                    }
                }
            }

        case "pattern", "patterns":
            guard let patternId = (args.first ?? queryValue("id"))?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !patternId.isEmpty else { return }
            Task { @MainActor in
                await repository.ensureCoreSecondaryLoaded()
                let resolvedId = repository.fpPattern(id: patternId)?.id
                    ?? repository.fpPatterns.first(where: { $0.id.caseInsensitiveCompare(patternId) == .orderedSame })?.id
                    ?? patternId
                performInstant {
                    store.jumpToPattern(resolvedId)
                }
            }

        default:
            break
        }
    }

    #if DEBUG
    /// Supports deterministic QA & screenshot capture on iPad Simulator:
    ///   -launchMode <reader|reduction|typeclass|hackage|patterns>
    ///   -appearance <light|dark> (legacy "paper" / "system" cleanly map to .light)
    ///   -fontScale <compact|standard|large>
    ///   -typeclassSubmode <graph|typedHoles>
    ///   -reductionSubmode <equational|playgrounds>
    ///   -playground <cube|enso|strudel>
    ///   -reductFading <visual|hybrid|code>
    ///   -hideSidebar
    ///   -landscape
    ///   -chapter <1..20>
    ///   -showAppearancePopover
    ///   -openTypeclassSheet
    ///   -focusReading
    ///   -reductionPredictMode
    ///   -scrollToCheckpoint
    ///   -showHudDemo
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
            let rawAppearance = args[appearanceIndex + 1]
            store.readerAppearance = ReaderAppearance.fromStored(rawAppearance)
        }

        if let fontScaleIndex = args.firstIndex(of: "-fontScale"), fontScaleIndex + 1 < args.count {
            let rawScale = args[fontScaleIndex + 1]
            store.readerFontScale = ReaderFontScale.fromStored(rawScale)
        }

        if let submodeIndex = args.firstIndex(of: "-typeclassSubmode"), submodeIndex + 1 < args.count {
            let rawSubmode = args[submodeIndex + 1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch rawSubmode {
            case "typedholes", "typed_holes", "holes":
                store.typeclassSubmode = .typedHoles
            case "graph":
                store.typeclassSubmode = .graph
            default:
                break
            }
        }

        if let reductionSubIndex = args.firstIndex(of: "-reductionSubmode"), reductionSubIndex + 1 < args.count,
           let parsed = ReductionSubmode.fromLaunchArgument(args[reductionSubIndex + 1]) {
            store.reductionSubmode = parsed
        }

        if let playgroundIndex = args.firstIndex(of: "-playground"), playgroundIndex + 1 < args.count,
           let parsed = InteractivePlaygroundKind.fromLaunchArgument(args[playgroundIndex + 1]) {
            store.selectedPlayground = parsed
        }

        if let fadingIndex = args.firstIndex(of: "-reductFading"), fadingIndex + 1 < args.count,
           let parsed = ReductFadingLevel.fromLaunchArgument(args[fadingIndex + 1]) {
            store.reductFadingLevel = parsed
        }

        if args.contains("-hideSidebar") {
            store.initialHideSidebar = true
        }

        if let chapterIndex = args.firstIndex(of: "-chapter"), chapterIndex + 1 < args.count,
           let chapterId = Int(args[chapterIndex + 1]), chapterId >= 1 {
            store.activeChapterId = chapterId
        }

        if args.contains("-showAppearancePopover") {
            store.debugShowAppearancePopover = true
        }

        if args.contains("-openTypeclassSheet") {
            store.debugOpenTypeclassSheet = true
        }

        if args.contains("-focusReading") {
            store.isFocusReadingMode = true
            store.initialHideSidebar = true
        }

        if args.contains("-reductionPredictMode") {
            store.debugReductionPredictMode = true
            store.prefersReductionPredictMode = true
        }

        if args.contains("-scrollToCheckpoint") {
            store.debugScrollToCheckpoint = true
        }

        if args.contains("-showHudDemo") {
            store.debugShowHudDemo = true
        }
    }
    #endif
}

// MARK: - Live Adaptive Studio Theme & Environment Wrapper

private struct EditorialSceneContainer<Content: View>: View {
    let store: AppStateStore
    let repository: CurriculumRepository
    private let content: Content

    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.scenePhase) private var scenePhase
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
        EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: colorSchemeContrast == .increased
        )
    }

    var body: some View {
        let palette = resolvedPalette

        content
            .environment(store)
            .environment(repository)
            .environment(\.editorialPalette, palette)
            .environment(\.studioFontScale, store.readerFontScale)
            .preferredColorScheme(store.readerAppearance.preferredColorScheme)
            .tint(palette.accent)
            .task {
                await repository.loadCoreDatasetsIfNeeded()
                if store.activeMode != .reader {
                    await repository.ensureCoreSecondaryLoaded()
                }
                #if DEBUG
                requestDebugLandscapeIfNeeded()
                #endif
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    store.flushPendingSaves()
                }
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
        repository.chapters.last?.id ?? 20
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

                ToolbarItem(placement: .topBarTrailing) {
                    StudioAppearanceButton()
                }
            }
        }
    }
}
