import SwiftUI

// MARK: - Spacious Native Detail Workspace (`ReductionDetailView`)

/// Full-width iPadOS Equational Reduction Studio workspace.
/// Keeps BOTH `等式归约` and `交互工坊` alive inside a structurally constant `ZStack` with
/// isolated pure-GPU compositor cross-fades (`opacity` over `0.16s .easeOut`), shared pre-seeded
/// viewport width measurement (eliminating `quantizedWidth == 0` double-layout storms), calm 1.2s
/// background pre-warming of `交互工坊` + off-main-thread generic metadata prewarm, and 100% preserved
/// Wave 20 Focus-toggle zero-clipping & CoreAudio shutdown guarantees.
public struct ReductionDetailView: View {
    @State private var resetNonce: Int = 0
    @State private var canReset: Bool = false
    @State private var hasActiveScenario: Bool = true
    @State private var viewportWidth: CGFloat = 0

    public init() {}

    public var body: some View {
        // Measure the real detail column width ONCE on a zero-minimum-width layout probe decoupled
        // from both ScrollViews so fixed/wide inner layouts can NEVER ratchet a stale width across
        // sidebar visibility transitions, AND `InteractivePlaygroundsDetailView` receives the real
        // viewport width on Frame 0 (zero narrow -> wide teardown storm!).
        Color.clear
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { proxy in
                let w = proxy.size.width
                guard w.isFinite, w > 0 else { return 0 }
                return floor(w)
            } action: { width in
                guard width > 0, abs(viewportWidth - width) >= 1 else { return }
                if viewportWidth == 0 {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        viewportWidth = width
                    }
                } else {
                    viewportWidth = width
                }
            }
            .overlay {
                ZStack {
                    ReductionEquationalDetailPane(
                        viewportWidth: viewportWidth,
                        resetNonce: resetNonce,
                        onCanResetChange: { resettable in
                            if canReset != resettable {
                                canReset = resettable
                            }
                        },
                        onHasActiveScenarioChange: { hasScenario in
                            if hasActiveScenario != hasScenario {
                                hasActiveScenario = hasScenario
                            }
                        }
                    )
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .modifier(
                        ReductionSubmodeVisibilityModifier(
                            owningSubmode: .equational,
                            duration: 0.16,
                            inactiveScale: 1.0,
                            scaleAnchor: .center,
                            fadeInOnAppear: false
                        )
                    )

                    ReductionPlaygroundsDetailHost(containerWidth: viewportWidth)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            }
            .toolbar {
                ReductionResetToolbarContent(
                    isDisabled: !hasActiveScenario || !canReset,
                    resetNonce: $resetNonce
                )
            }
    }
}

/// Lazily mounts & keeps `InteractivePlaygroundsDetailView` alive inside a persistent `ZStack` slot.
/// Pre-warms Swift generic metadata off-main-thread at +300ms and mounts the lightweight shell +
/// active lab quietly 1.2s after `归约` settles (paused if actively scrolling) so even the VERY FIRST
/// tap to `交互工坊` cross-fades instantaneously on the GPU with zero mount hitch, while preserving
/// immediate Strudel CoreAudio shutdown (`ReductionActiveModeAudioGuard` + `.onChange(of: store.reductionSubmode)`).
private struct ReductionPlaygroundsDetailHost: View {
    @Environment(AppStateStore.self) private var store

    let containerWidth: CGFloat

    @State private var isMounted: Bool = false
    @State private var didCompleteInitialAppear: Bool = false

    var body: some View {
        let isPlaygroundsActive = store.reductionSubmode == .playgrounds
        let shouldMount = isMounted || isPlaygroundsActive
        let shouldFadeInColdTap = !isMounted && isPlaygroundsActive && didCompleteInitialAppear

        ZStack {
            if shouldMount {
                ReductionConstantKeepAliveSlot {
                    InteractivePlaygroundsDetailView(containerWidth: containerWidth)
                }
                .modifier(
                    ReductionSubmodeVisibilityModifier(
                        owningSubmode: .playgrounds,
                        duration: 0.16,
                        inactiveScale: 1.0,
                        scaleAnchor: .center,
                        fadeInOnAppear: shouldFadeInColdTap
                    )
                )
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .onAppear {
            if isPlaygroundsActive && !isMounted {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isMounted = true
                }
            }
            didCompleteInitialAppear = true
        }
        .onChange(of: isPlaygroundsActive) { _, active in
            if active && !isMounted {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isMounted = true
                }
            }
        }
        .background {
            if !isMounted {
                ReductionPlaygroundsPrewarmTrigger(isMounted: $isMounted)
            }
        }
    }
}

/// One-shot off-main-thread Swift generic metadata prewarmer for `InteractivePlaygroundsDetailView`
/// and all 5 interactive lab views so first-time SwiftUI `Body` witness lookup never stalls Frame 0.
private enum ReductionPlaygroundsMetadataPrewarmer {
    private static let lock = NSLock()
    private static var didRun: Bool = false

    static func prewarmOnceIfNeeded() {
        let shouldRun: Bool = lock.withLock {
            guard !didRun else { return false }
            didRun = true
            return true
        }
        guard shouldRun else { return }

        Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 300_000_000)
            _ = String(reflecting: InteractivePlaygroundsDetailView.Body.self)
            _ = String(reflecting: CubeComposerLabView.Body.self)
            _ = String(reflecting: EnsoDataflowLabView.Body.self)
            _ = String(reflecting: OpticsLensLabView.Body.self)
            _ = String(reflecting: StrudelRhythmLabView.Body.self)
            _ = String(reflecting: StrudelSongStudioView.Body.self)
        }
    }
}

/// Structurally constant container isolating keep-alive child views from parent state re-evaluations.
private struct ReductionConstantKeepAliveSlot<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }
}

/// Isolated zero-layout pre-warm timer mounted strictly until `InteractivePlaygroundsDetailView` is warm.
/// Observes `store.activeMode` without forcing `ReductionDetailView` or `ReductionEquationalDetailPane`
/// to re-evaluate on top-level tab switches.
private struct ReductionPlaygroundsPrewarmTrigger: View {
    @Environment(AppStateStore.self) private var store
    @Binding var isMounted: Bool

    @State private var prewarmTask: Task<Void, Never>? = nil

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                scheduleIfNeeded(activeMode: store.activeMode)
            }
            .onChange(of: store.activeMode) { _, newMode in
                scheduleIfNeeded(activeMode: newMode)
            }
            .onDisappear {
                prewarmTask?.cancel()
                prewarmTask = nil
            }
    }

    private func scheduleIfNeeded(activeMode: AppMode) {
        guard !isMounted else {
            prewarmTask?.cancel()
            prewarmTask = nil
            return
        }
        if activeMode == .reduction {
            ReductionPlaygroundsMetadataPrewarmer.prewarmOnceIfNeeded()
            guard prewarmTask == nil else { return }
            prewarmTask = Task {
                // Calm 1.2s idle prewarm after Reduction tab settle so `InteractivePlaygroundsDetailView`
                // + default active lab is already warm in the hidden ZStack slot before first tap.
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard !Task.isCancelled else { return }
                // Defer briefly if user is actively scrolling or interacting with appearance popover.
                while !Task.isCancelled {
                    let isBusy = await MainActor.run {
                        store.isReaderActivelyScrolling || store.isAppearancePopoverPresented
                    }
                    if !isBusy { break }
                    try? await Task.sleep(nanoseconds: 400_000_000)
                }
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard store.activeMode == .reduction, !isMounted else { return }
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        isMounted = true
                    }
                }
            }
        } else {
            prewarmTask?.cancel()
            prewarmTask = nil
        }
    }
}

/// Pure-GPU keep-alive visibility modifier driving `.opacity` + subtle `.scaleEffect` + optional directional
/// `.offset(x:)` strictly on the compositor wrapper, NEVER animating child layouts and NEVER suppressed when
/// `store.reductionSubmode` mutates inside a non-animated `Transaction`.
internal struct ReductionSubmodeVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let owningSubmode: ReductionSubmode
    let duration: Double
    let inactiveScale: CGFloat
    let slideOffsetX: CGFloat
    let useSpring: Bool
    let scaleAnchor: UnitPoint
    let fadeInOnAppear: Bool

    @State private var visualActive: Bool?

    init(
        owningSubmode: ReductionSubmode,
        duration: Double,
        inactiveScale: CGFloat,
        slideOffsetX: CGFloat = 0,
        useSpring: Bool = false,
        scaleAnchor: UnitPoint = .center,
        fadeInOnAppear: Bool = false
    ) {
        self.owningSubmode = owningSubmode
        self.duration = duration
        self.inactiveScale = inactiveScale
        self.slideOffsetX = slideOffsetX
        self.useSpring = useSpring
        self.scaleAnchor = scaleAnchor
        self.fadeInOnAppear = fadeInOnAppear
        self._visualActive = State(initialValue: fadeInOnAppear ? false : nil)
    }

    private var transitionAnimation: Animation {
        useSpring
            ? .spring(response: 0.28, dampingFraction: 0.86)
            : .easeOut(duration: duration)
    }

    func body(content: Content) -> some View {
        let isActive = store.reductionSubmode == owningSubmode
        let shown = visualActive ?? isActive

        content
            .scaleEffect(
                (!reduceMotion && inactiveScale != 1.0 && !shown) ? inactiveScale : 1.0,
                anchor: scaleAnchor
            )
            .offset(x: (!reduceMotion && slideOffsetX != 0 && !shown) ? slideOffsetX : 0)
            .opacity(shown ? 1.0 : 0.0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .onAppear {
                if fadeInOnAppear && isActive && !reduceMotion {
                    withAnimation(transitionAnimation) {
                        visualActive = true
                    }
                } else if visualActive != isActive {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        visualActive = isActive
                    }
                }
            }
            .onChange(of: isActive) { _, active in
                guard visualActive != active else { return }
                if reduceMotion {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        visualActive = active
                    }
                } else {
                    withAnimation(transitionAnimation) {
                        visualActive = active
                    }
                }
            }
    }
}

/// Isolated Equational Reduction detail workspace kept alive inside `ReductionDetailView`'s `ZStack`.
/// Does NOT read `store.reductionSubmode` or `store.activeMode` inside `body`, guaranteeing 0ms view-tree
/// diffing on both top-tab and sub-tab switches while preserving Focus-toggle zero-clipping geometry.
private struct ReductionEquationalDetailPane: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let viewportWidth: CGFloat
    let resetNonce: Int
    let onCanResetChange: (Bool) -> Void
    let onHasActiveScenarioChange: (Bool) -> Void

    @State private var preparedScenario: PreparedReductionScenario? = nil
    @State private var neighborPrewarmTask: Task<Void, Never>? = nil
    #if DEBUG
    @State private var debugStressTask: Task<Void, Never>? = nil
    #endif

    private var activeScenario: ReductionScenario? {
        if let selectedId = store.selectedReductionId,
           let matched = repository.reductionScenario(id: selectedId) {
            return matched
        }
        return repository.reductionScenarios.first
    }

    private var activeScenarioId: String? {
        activeScenario?.id
    }

    /// Resolves an already-prepared scenario synchronously on Frame 1 when cached (0ms hitch, 0 flash),
    /// or returns `nil` for a cold/uncached scenario so `EditorialLottieLoadingView` appears immediately.
    private var resolvedPreparedScenario: PreparedReductionScenario? {
        guard let scenario = activeScenario else { return nil }
        if let preparedScenario, preparedScenario.scenarioId == scenario.id {
            return preparedScenario
        }
        if let cached = PreparedReductionScenarioCache.cached(for: scenario.id) {
            return cached
        }
        return nil
    }

    private var predictModeBinding: Binding<Bool> {
        Binding(
            get: {
                #if DEBUG
                if store.debugReductionPredictMode {
                    return true
                }
                #endif
                return store.prefersReductionPredictMode
            },
            set: { newValue in
                #if DEBUG
                store.debugReductionPredictMode = false
                #endif
                store.prefersReductionPredictMode = newValue
            }
        )
    }

    private var reductFadingBinding: Binding<ReductFadingLevel> {
        Binding(
            get: { store.reductFadingLevel },
            set: { newLevel in
                guard store.reductFadingLevel != newLevel else { return }
                // Decouple from SwiftUI group opacity animations so switching `纯代码 ⇄ 图形块 ⇄ 混合`
                // never forces RenderBox software `CGContextBeginTransparencyLayer` compositing on A10X.
                // (`StudioLiquidSegmentedControl` still glides its liquid thumb independently at 120fps.)
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.reductFadingLevel = newLevel
                }
            }
        )
    }

    var body: some View {
        equationalDetailContent
            .background {
                if neighborPrewarmTask != nil {
                    ReductionSubmodeLeaveEquationalGuard {
                        neighborPrewarmTask?.cancel()
                        neighborPrewarmTask = nil
                    }
                }
            }
            .onAppear {
                applyDebugPredictModeIfNeeded()
                onHasActiveScenarioChange(activeScenario != nil)
                // Pre-decode our custom Lottie loader asset off-main-thread so cold switches render on frame 1
                if LottieCache.shared.cachedAnimation(named: "chapter_loading_lambda") == nil {
                    Task.detached(priority: .utility) {
                        _ = LottieCache.shared.animation(named: "chapter_loading_lambda")
                    }
                }
            }
            .onDisappear {
                neighborPrewarmTask?.cancel()
                neighborPrewarmTask = nil
                #if DEBUG
                debugStressTask?.cancel()
                debugStressTask = nil
                #endif
            }
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.reduction.runStress"))) { _ in
                startDebugReductionStressRun()
            }
            #endif
            .onChange(of: store.debugReductionPredictMode) { _, _ in
                applyDebugPredictModeIfNeeded()
            }
            .onChange(of: activeScenarioId) { _, newId in
                onHasActiveScenarioChange(newId != nil)
            }
            .onChange(of: store.selectedReductionId) { _, _ in
                neighborPrewarmTask?.cancel()
                neighborPrewarmTask = nil
                onCanResetChange(false)
            }
    }

    private var equationalDetailContent: some View {
        ZStack {
            if let scenario = activeScenario {
                if let prepared = resolvedPreparedScenario {
                    equationalScrollCanvas(scenario: scenario, prepared: prepared)
                        .transition(.opacity)
                } else {
                    EditorialLottieLoadingView(
                        title: "等式归约",
                        subtitle: "正在构建「\(scenario.title)」推导步骤…"
                    )
                    .transition(.opacity)
                }
            } else if !repository.isCoreLoaded {
                EditorialLottieLoadingView(
                    title: "等式归约",
                    subtitle: "正在载入等式归约模型…"
                )
            } else {
                emptyDetailPlaceholder
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: activeScenarioId) {
            await prepareActiveScenarioIfNeeded()
        }
    }

    @ViewBuilder
    private func equationalScrollCanvas(
        scenario: ReductionScenario,
        prepared: PreparedReductionScenario
    ) -> some View {
        let horizontalPadding: CGFloat = horizontalSizeClass == .regular ? 28 : 16
        let maxContentWidth: CGFloat = 1240
        let availableContentWidth: CGFloat? = viewportWidth > horizontalPadding * 2
            ? min(viewportWidth - horizontalPadding * 2, maxContentWidth)
            : nil
        let containerMaxWidth: CGFloat = availableContentWidth ?? maxContentWidth
        let category = ReductionScenarioClassifier.category(for: scenario.id)
        let suggestedTypeclassId = ReductionScenarioClassifier.suggestedTypeclass(for: scenario.id)
        let relatedChapter = repository.chapter(id: scenario.relatedChapterId)
        let relatedTypeclass = suggestedTypeclassId.flatMap { repository.typeclassNode(id: $0) }
        let conceptAnimations = repository.conceptAnimations(forReductionScenarioId: scenario.id)
        let chapterLinkTitle: String = {
            if let ch = relatedChapter {
                return "第 \(ch.formattedNumber) 章 · \(ch.title)"
            }
            return scenario.relatedChapterLabel
        }()

        ScrollViewReader { scrollProxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ReductionStepperView(
                        scenario: scenario,
                        prepared: prepared,
                        categoryTitle: category.title,
                        resetNonce: resetNonce,
                        lockedCanvasWidth: availableContentWidth,
                        relatedChapterTitle: chapterLinkTitle,
                        relatedTypeclassId: relatedTypeclass?.id,
                        relatedTypeclassKind: relatedTypeclass?.kindShort,
                        isPredictMode: predictModeBinding,
                        reductFadingLevel: reductFadingBinding,
                        onActiveVariantChange: nil,
                        onCanResetChange: { resettable in
                            onCanResetChange(resettable)
                        },
                        onJumpToChapter: { chapterId in
                            store.jumpToChapter(chapterId)
                        },
                        onJumpToTypeclass: { typeclassId in
                            store.jumpToTypeclass(typeclassId)
                        }
                    )
                    .frame(width: containerMaxWidth, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .id("reduction-detail-top")

                    if !conceptAnimations.isEmpty {
                        ReductionConceptMediaDrawer(
                            scenarioId: scenario.id,
                            animations: conceptAnimations,
                            containerWidth: containerMaxWidth
                        )
                        .frame(width: containerMaxWidth, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, horizontalPadding)
                .padding(.top, 18)
                .padding(.bottom, 40)
            }
            .onChange(of: prepared.scenarioId) { _, _ in
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    scrollProxy.scrollTo("reduction-detail-top", anchor: .top)
                }
            }
        }
    }

    // MARK: - Off-Main-Thread Scenario Preparation & Neighbor Prewarming

    private func prepareActiveScenarioIfNeeded() async {
        guard let scenario = activeScenario else { return }

        // Fast path: already cached in memory -> sync instantaneously with zero flash, then prewarm neighbors.
        if let hit = PreparedReductionScenarioCache.cached(for: scenario.id) {
            if preparedScenario?.scenarioId != hit.scenarioId {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    preparedScenario = hit
                }
            }
            scheduleNeighborPrewarm(around: scenario.id)
            return
        }

        // Cold path: build AST & highlights strictly off-main-thread.
        // Read `store.activeMode` inside async `.task` (NOT in `body`) so background pre-mounts run quietly
        // at `.utility` priority with zero loader sleep and zero main-thread animation churn.
        let isVisible = store.activeMode == .reduction
        let startUptimeNanos = DispatchTime.now().uptimeNanoseconds
        let built = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            PreparedReductionScenarioCache.build(scenario)
        }.value

        // Cache the completed pure build even if the user switched quickly so revisiting is instant.
        PreparedReductionScenarioCache.store(built)
        guard !Task.isCancelled else { return }

        // Calm ~120ms minimum display floor ONLY when visibly showing the cold loader (never during background pre-mount).
        if isVisible && !reduceMotion && store.activeMode == .reduction {
            let elapsedNanos = DispatchTime.now().uptimeNanoseconds - startUptimeNanos
            let minDisplayNanos: UInt64 = 120_000_000
            if elapsedNanos < minDisplayNanos {
                try? await Task.sleep(nanoseconds: minDisplayNanos - elapsedNanos)
            }
        }

        guard !Task.isCancelled, activeScenario?.id == scenario.id else { return }

        if reduceMotion || store.activeMode != .reduction {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                preparedScenario = built
            }
        } else {
            withAnimation(.easeOut(duration: 0.14)) {
                preparedScenario = built
            }
        }

        scheduleNeighborPrewarm(around: scenario.id)
    }

    /// Asynchronously prewarms adjacent scenarios (`index + 1`, `index - 1`) at `.utility` priority
    /// right after the active scenario settles so neighbor switches are 0ms instantaneous.
    private func scheduleNeighborPrewarm(around scenarioId: String) {
        neighborPrewarmTask?.cancel()
        let scenarios = repository.reductionScenarios
        guard let currentIndex = scenarios.firstIndex(where: { $0.id == scenarioId }) else { return }

        let candidateIndices = [currentIndex + 1, currentIndex - 1].filter { scenarios.indices.contains($0) }
        let pendingNeighbors: [ReductionScenario] = candidateIndices.compactMap { idx in
            let item = scenarios[idx]
            return PreparedReductionScenarioCache.contains(item.id) ? nil : item
        }
        guard !pendingNeighbors.isEmpty else { return }

        neighborPrewarmTask = Task { [pendingNeighbors] in
            // Allow active scenario paint & touch interaction to settle completely first
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }

            for neighbor in pendingNeighbors {
                guard !Task.isCancelled else { return }
                await PreparedReductionScenarioCache.prewarm(neighbor)
            }
        }
    }

    private func applyDebugPredictModeIfNeeded() {
        #if DEBUG
        if store.debugReductionPredictMode && !store.prefersReductionPredictMode {
            store.prefersReductionPredictMode = true
        }
        #endif
    }

    #if DEBUG
    /// Automated live UI stress runner driven by `Notification.Name("w24.reduction.runStress")`.
    /// Exercises both Wave 24 real-device fixes on `@MainActor` with 180–220ms frame-commit yields:
    /// 1. Four live expand/collapse cycles of `原理动态演示` (verifying zero iPadOS 17 hang).
    /// 2. Live Reduct fading transitions (`纯代码` → `图形块` → `混合` → `纯代码`) plus two forward
    ///    reduction steps in both `图形块` and `混合` across Scenarios 0, 1, and 2 (verifying zero crash).
    private func startDebugReductionStressRun() {
        debugStressTask?.cancel()
        debugStressTask = Task { @MainActor in
            let originalScenarioId = store.selectedReductionId
            let originalFading = store.reductFadingLevel

            if store.reductionSubmode != .equational {
                applyDebugTransaction { store.reductionSubmode = .equational }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }

            let scenarios = Array(repository.reductionScenarios.prefix(3))
            guard let firstScenario = scenarios.first else {
                postDebugStressDone(scenariosTested: 0, principleToggles: 0, fadingSwitches: 0)
                return
            }

            await prepareDebugStressScenario(firstScenario.id, resetToCodeMode: true)
            let principleToggles = await runDebugPrincipleTogglePhase(scenarioId: firstScenario.id)

            var scenariosTested = 0
            var fadingSwitches = 0
            for scenario in scenarios {
                guard !Task.isCancelled else { return }
                let switches = await runDebugFadingScenarioPass(scenarioId: scenario.id)
                fadingSwitches += switches
                scenariosTested += 1
            }

            applyDebugTransaction {
                store.reductFadingLevel = originalFading
                if let originalScenarioId {
                    store.selectedReductionId = originalScenarioId
                }
            }
            try? await Task.sleep(nanoseconds: 180_000_000)

            postDebugStressDone(
                scenariosTested: scenariosTested,
                principleToggles: principleToggles,
                fadingSwitches: fadingSwitches
            )
            debugStressTask = nil
        }
    }

    private func applyDebugTransaction(_ mutation: () -> Void) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            mutation()
        }
    }

    private func prepareDebugStressScenario(_ scenarioId: String, resetToCodeMode: Bool) async {
        if store.selectedReductionId != scenarioId {
            applyDebugTransaction { store.selectedReductionId = scenarioId }
        }
        if resetToCodeMode && store.reductFadingLevel != .code {
            applyDebugTransaction { store.reductFadingLevel = .code }
        }
        for _ in 0..<8 {
            guard !Task.isCancelled else { return }
            if resolvedPreparedScenario?.scenarioId == scenarioId { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        try? await Task.sleep(nanoseconds: 180_000_000)
    }

    private func runDebugPrincipleTogglePhase(scenarioId: String) async -> Int {
        var principleToggles = 0
        for targetExpanded in [true, false, true, false] {
            guard !Task.isCancelled else { return principleToggles }
            NotificationCenter.default.post(
                name: Notification.Name("w24.reduction.debugSetPrincipleExpanded"),
                object: nil,
                userInfo: ["expanded": targetExpanded, "scenarioId": scenarioId]
            )
            principleToggles += 1
            try? await Task.sleep(nanoseconds: targetExpanded ? 240_000_000 : 200_000_000)
        }
        return principleToggles
    }

    private func runDebugFadingScenarioPass(scenarioId: String) async -> Int {
        await prepareDebugStressScenario(scenarioId, resetToCodeMode: false)
        var switches = 0

        for targetLevel in [ReductFadingLevel.visual, ReductFadingLevel.hybrid] {
            guard !Task.isCancelled else { return switches }
            applyDebugTransaction { store.reductFadingLevel = targetLevel }
            switches += 1
            try? await Task.sleep(nanoseconds: 220_000_000)

            for _ in 0..<2 {
                guard !Task.isCancelled else { return switches }
                NotificationCenter.default.post(
                    name: Notification.Name("w24.reduction.debugStepForward"),
                    object: nil,
                    userInfo: ["scenarioId": scenarioId]
                )
                try? await Task.sleep(nanoseconds: 180_000_000)
            }
        }

        applyDebugTransaction { store.reductFadingLevel = .code }
        switches += 1
        try? await Task.sleep(nanoseconds: 180_000_000)
        return switches
    }

    private func postDebugStressDone(scenariosTested: Int, principleToggles: Int, fadingSwitches: Int) {
        NotificationCenter.default.post(
            name: Notification.Name("w24.reduction.stressDone"),
            object: nil,
            userInfo: [
                "status": "PASS",
                "scenariosTested": scenariosTested,
                "principleToggles": principleToggles,
                "fadingSwitches": fadingSwitches
            ]
        )
    }
    #endif

    private var emptyDetailPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.triangle.branch")
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)
            Text("请选择一组等式归约场景")
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
        }
        .padding(.top, 100)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}


internal struct ReductionSubmodeLeaveEquationalGuard: View {
    @Environment(AppStateStore.self) private var store
    let onLeaveEquational: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.reductionSubmode) { _, newSubmode in
                if newSubmode != .equational {
                    onLeaveEquational()
                }
            }
    }
}

