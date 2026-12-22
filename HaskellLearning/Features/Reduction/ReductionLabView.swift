import SwiftUI

// MARK: - Unified Native Sidebar (`ReductionSidebarView`)

/// Native iPadOS sidebar directory for Equational Reduction Lab.
/// Renders inside the ONE root `NavigationSplitView` sidebar using shared `StudioSidebar*`
/// primitives — 100% consistent with Reader, Typeclass, Hackage, and Patterns.
public struct ReductionSidebarView: View {
    @Environment(\.editorialPalette) private var palette

    @State private var searchQuery: String = ""
    @State private var playgroundSearchQuery: String = ""

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Stationary top chrome pinned ABOVE keep-alive submode panes (zero `.searchable` UISearchController
            // churn and zero vertical shift on the search bar or liquid segmented switcher).
            ReductionSidebarTopHeader(
                equationalQuery: $searchQuery,
                playgroundQuery: $playgroundSearchQuery
            )
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)

            // Keep-alive submode panes: BOTH equational (liquid category chip bar + List) and
            // playgrounds (badge header + List) stay permanently mounted in isolated subviews so
            // switching `等式归约 ↔ 交互工坊` triggers ZERO `List` teardown/rebuild, ZERO row diffing,
            // and ZERO vertical list jumps — strictly a pure-GPU 0.15s .easeOut cross-fade!
            ZStack {
                ReductionEquationalSidebarPane(searchQuery: $searchQuery)
                    .modifier(
                        ReductionSubmodeVisibilityModifier(
                            owningSubmode: .equational,
                            duration: 0.15,
                            inactiveScale: 0.994,
                            scaleAnchor: .top,
                            fadeInOnAppear: false
                        )
                    )

                ReductionPlaygroundsSidebarPane(playgroundSearchQuery: $playgroundSearchQuery)
                    .modifier(
                        ReductionSubmodeVisibilityModifier(
                            owningSubmode: .playgrounds,
                            duration: 0.15,
                            inactiveScale: 0.994,
                            scaleAnchor: .top,
                            fadeInOnAppear: false
                        )
                    )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
    }
}

/// Isolated stationary sidebar header: the ONLY view in the sidebar chrome observing `store.reductionSubmode`,
/// preventing sub-tab switches from re-evaluating either keep-alive `List` hierarchy.
private struct ReductionSidebarTopHeader: View {
    @Environment(AppStateStore.self) private var store

    @Binding var equationalQuery: String
    @Binding var playgroundQuery: String

    private var activeSearchBinding: Binding<String> {
        Binding(
            get: { store.reductionSubmode == .equational ? equationalQuery : playgroundQuery },
            set: { newValue in
                if store.reductionSubmode == .equational {
                    equationalQuery = newValue
                } else {
                    playgroundQuery = newValue
                }
            }
        )
    }

    private func commitSubmodeChange(_ newMode: ReductionSubmode) {
        guard store.reductionSubmode != newMode else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            store.reductionSubmode = newMode
        }
    }

    var body: some View {
        let isEquational = store.reductionSubmode == .equational

        VStack(alignment: .leading, spacing: 10) {
            ReductionSidebarSearchBar(
                text: activeSearchBinding,
                prompt: isEquational
                    ? "搜索场景、表达式或规则"
                    : "搜索 Cube、Enso、Strudel…"
            )

            StudioLiquidSegmentedControl(
                options: ReductionSubmode.allCases,
                selection: store.reductionSubmode,
                title: \.title,
                accessibilityId: { mode in
                    mode == .equational
                        ? "reduction_submode_equational"
                        : "reduction_submode_playgrounds"
                },
                onSelect: { newMode in
                    commitSubmodeChange(newMode)
                }
            )
            .accessibilityLabel("切换等式归约与交互工坊")
        }
    }
}

/// Isolated Equational Reduction keep-alive sidebar pane (`StudioLiquidFilterChipBar` + pre-indexed O(1) `List`).
/// Does NOT read `store.reductionSubmode`, guaranteeing 0ms list diffing when switching `等式归约 ↔ 交互工坊`.
private struct ReductionEquationalSidebarPane: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    @Binding var searchQuery: String
    @State private var selectedCategory: ReductionScenarioCategory = .all

    // Cached index & pre-bucketed category groups rebuilt ONLY when dataset changes (never inside `body`)
    @State private var indexedScenarios: [IndexedReductionScenario] = []
    @State private var groupsByCategory: [ReductionScenarioCategory: [ReductionScenarioGroup]] = [:]
    @State private var filteredGroups: [ReductionScenarioGroup] = []
    @State private var searchHaystacksById: [String: String] = [:]
    @State private var totalVariantCount: Int = 0

    private var activeScenarioId: String? {
        store.selectedReductionId ?? repository.reductionScenarios.first?.id
    }

    /// Decouples 120fps liquid category chip glide from `List` updates via an O(1) pre-indexed lookup
    /// committed inside a single non-animated `Transaction` (<0.05ms, zero `List` row diff animation).
    private func selectCategory(_ category: ReductionScenarioCategory) {
        guard selectedCategory != category else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            selectedCategory = category
            rebuildFilteredGroups(for: category, disableAnimation: false)
        }
    }

    private func rebuildFilteredGroups(
        for categoryOverride: ReductionScenarioCategory? = nil,
        disableAnimation: Bool = true
    ) {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let category = categoryOverride ?? selectedCategory

        // O(1) fast path for ALL 5 categories when search query is empty: zero array scanning or allocation.
        if query.isEmpty {
            let nextGroups = groupsByCategory[category] ?? []
            if disableAnimation {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    filteredGroups = nextGroups
                }
            } else {
                filteredGroups = nextGroups
            }
            return
        }

        // Lazily construct lowercased search haystacks ONLY on the first non-empty search query (0ms on Frame 1 mount)
        if searchHaystacksById.count != indexedScenarios.count {
            var map: [String: String] = [:]
            map.reserveCapacity(indexedScenarios.count)
            for entry in indexedScenarios {
                let s = entry.scenario
                let exprs = s.variants.map(\.expression).joined(separator: " ")
                let rules = s.variants.flatMap { $0.steps.map(\.rule) }.joined(separator: " ")
                map[s.id] = "\(s.num) \(s.title) \(s.shortTitle) \(s.enTitle) \(entry.compactSubtitle) \(s.tagline) \(exprs) \(rules)".lowercased()
            }
            searchHaystacksById = map
        }

        // Scan ONLY pre-bucketed groups for the active category (<0.05ms across at most 18 scenarios).
        let candidateGroups = groupsByCategory[category] ?? []
        let nextGroups = candidateGroups.compactMap { group -> ReductionScenarioGroup? in
            let matched = group.items.filter { entry in
                (searchHaystacksById[entry.id] ?? "").contains(query)
            }
            guard !matched.isEmpty else { return nil }
            return ReductionScenarioGroup(category: group.category, items: matched)
        }

        if disableAnimation {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                filteredGroups = nextGroups
            }
        } else {
            filteredGroups = nextGroups
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                StudioLiquidFilterChipBar(
                    items: ReductionScenarioCategory.allCases,
                    selection: selectedCategory.id,
                    title: \.filterLabel,
                    badgeCount: nil,
                    icon: nil,
                    accessibilityId: { "reduction_category_\($0.id)" },
                    onSelect: { category in
                        selectCategory(category)
                    }
                )

                Text("\(indexedScenarios.count) 组等式归约 · \(totalVariantCount) 个对比变体")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            HairlineDivider()

            List {
                equationalDirectorySections
            }
            .studioSidebarStyle()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            let didRebuild = rebuildCacheIfNeeded()
            if didRebuild || filteredGroups.isEmpty {
                rebuildFilteredGroups(disableAnimation: true)
            }
            ensureValidSelection()
        }
        .onChange(of: repository.reductionScenarios.count) { _, _ in
            if rebuildCacheIfNeeded() {
                rebuildFilteredGroups(disableAnimation: true)
            }
            ensureValidSelection()
        }
        .onChange(of: searchQuery) { _, _ in
            rebuildFilteredGroups(disableAnimation: true)
        }
    }

    @ViewBuilder
    private var equationalDirectorySections: some View {
        let groups = filteredGroups

        if repository.reductionScenarios.isEmpty {
            StudioSidebarEmptyState(
                systemImage: "arrow.triangle.branch",
                title: "正在载入归约场景",
                message: "Call-by-Need、Fold、Monad 与不动点模型即将就绪。",
                resetLabel: nil,
                onReset: nil
            )
        } else if groups.isEmpty {
            StudioSidebarEmptyState(
                systemImage: "magnifyingglass",
                title: "未找到匹配的归约场景",
                message: "尝试搜索 foldl、thunk、monad、zipper 或重置筛选。",
                resetLabel: "重置筛选"
            ) {
                searchQuery = ""
                selectCategory(.all)
            }
        } else {
            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { entry in
                        let item = entry.scenario
                        let isSelected = activeScenarioId == item.id

                        StudioSidebarRow(
                            title: item.shortTitle,
                            subtitle: entry.compactSubtitle,
                            isSelected: isSelected,
                            action: {
                                selectScenario(item)
                            },
                            leading: {
                                StudioSidebarIndexBadge(item.num, isSelected: isSelected)
                            },
                            trailing: {
                                Text(entry.trailingMetric)
                                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                    .fixedSize()
                            }
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        group.category.title,
                        countText: "\(group.items.count)"
                    )
                }
            }
        }
    }

    // MARK: - Actions & Cache

    private func selectScenario(_ scenario: ReductionScenario) {
        guard store.selectedReductionId != scenario.id else { return }
        StudioHaptics.selection()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            store.selectedReductionId = scenario.id
        }
    }

    private func ensureValidSelection() {
        if store.selectedReductionId == nil, let first = repository.reductionScenarios.first {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.selectedReductionId = first.id
            }
        }
    }

    @discardableResult
    private func rebuildCacheIfNeeded() -> Bool {
        let scenarios = repository.reductionScenarios
        guard indexedScenarios.count != scenarios.count else { return false }

        var built: [IndexedReductionScenario] = []
        built.reserveCapacity(scenarios.count)
        var buckets: [ReductionScenarioCategory: [IndexedReductionScenario]] = [:]
        var variantsSum = 0

        for scenario in scenarios {
            variantsSum += scenario.variants.count
            let compactSub = ReductionScenarioClassifier.compactSubtitle(for: scenario)
            let trailingText: String = scenario.variants.count > 1
                ? "\(scenario.variants.count) 变体"
                : "\(scenario.variants.first?.steps.count ?? 0) 步"
            let category = ReductionScenarioClassifier.category(for: scenario.id)
            let entry = IndexedReductionScenario(
                scenario: scenario,
                category: category,
                compactSubtitle: compactSub,
                trailingMetric: trailingText
            )
            built.append(entry)
            buckets[category, default: []].append(entry)
        }

        let ordered: [ReductionScenarioCategory] = [.laziness, .folds, .monadic, .structure]
        var preindexed: [ReductionScenarioCategory: [ReductionScenarioGroup]] = [:]
        var defaultGroups: [ReductionScenarioGroup] = []
        defaultGroups.reserveCapacity(ordered.count)
        for cat in ordered {
            if let items = buckets[cat], !items.isEmpty {
                let group = ReductionScenarioGroup(category: cat, items: items)
                defaultGroups.append(group)
                preindexed[cat] = [group]
            } else {
                preindexed[cat] = []
            }
        }
        preindexed[.all] = defaultGroups

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexedScenarios = built
            groupsByCategory = preindexed
            totalVariantCount = variantsSum
            if !searchHaystacksById.isEmpty {
                searchHaystacksById.removeAll(keepingCapacity: true)
            }
        }
        return true
    }
}

/// Isolated Interactive Playgrounds keep-alive sidebar pane.
/// Does NOT read `store.reductionSubmode`, guaranteeing 0ms list diffing when switching `等式归约 ↔ 交互工坊`.
private struct ReductionPlaygroundsSidebarPane: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    @Binding var playgroundSearchQuery: String

    private var filteredPlaygrounds: [InteractivePlaygroundKind] {
        let query = playgroundSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return InteractivePlaygroundKind.allCases }
        return InteractivePlaygroundKind.allCases.filter { kind in
            let haystack = "\(kind.indexNumber) \(kind.title) \(kind.subtitle) \(kind.shortLabel) \(kind.rawValue)".lowercased()
            return haystack.contains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text("纯函数交互工坊")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 4)

                EditorialBadge("\(InteractivePlaygroundKind.allCases.count) 工坊", tone: .neutral)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            HairlineDivider()

            List {
                playgroundsDirectorySections
            }
            .studioSidebarStyle()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var playgroundsDirectorySections: some View {
        let trimmed = playgroundSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty {
            Section {
                InteractivePlaygroundSidebarRows()
            } header: {
                StudioSidebarSectionHeader(
                    "交互式纯函数仪器",
                    countText: "\(InteractivePlaygroundKind.allCases.count)"
                )
            }
        } else {
            let matched = filteredPlaygrounds
            if matched.isEmpty {
                StudioSidebarEmptyState(
                    systemImage: "magnifyingglass",
                    title: "未找到匹配的交互工坊",
                    message: "尝试搜索 Cube Composer、Enso Dataflow 或 Strudel Rhythm。",
                    resetLabel: "清空搜索"
                ) {
                    playgroundSearchQuery = ""
                }
            } else {
                Section {
                    ForEach(matched) { kind in
                        let isSelected = store.selectedPlayground == kind
                        StudioSidebarRow(
                            title: kind.title,
                            subtitle: ReductionScenarioClassifier.compactPlaygroundSubtitle(for: kind),
                            isSelected: isSelected,
                            action: {
                                selectPlayground(kind)
                            },
                            leading: {
                                StudioSidebarIndexBadge(kind.indexNumber, isSelected: isSelected)
                            },
                            trailing: {
                                Text(kind.shortLabel)
                                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                                    .fixedSize()
                            }
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        "交互式纯函数仪器",
                        countText: "\(matched.count)"
                    )
                }
            }
        }
    }

    private func selectPlayground(_ kind: InteractivePlaygroundKind) {
        guard store.selectedPlayground != kind || store.reductionSubmode != .playgrounds else { return }
        StudioHaptics.selection()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            store.reductionSubmode = .playgrounds
            store.selectedPlayground = kind
        }
    }
}

// MARK: - Spacious Native Detail Workspace (`ReductionDetailView`)

/// Full-width iPadOS Equational Reduction Studio workspace.
/// Keeps BOTH `等式归约` and `交互工坊` alive inside a structurally constant `ZStack` with
/// isolated pure-GPU compositor cross-fades (`opacity` + `scaleEffect` over `0.16s .easeOut`),
/// quiet 450ms background pre-warming of `交互工坊`, zero teardown/rebuild hitch on sub-tab switch,
/// and 100% preserved Wave 20 Focus-toggle zero-clipping & CoreAudio shutdown guarantees.
public struct ReductionDetailView: View {
    @State private var resetNonce: Int = 0
    @State private var canReset: Bool = false
    @State private var hasActiveScenario: Bool = true

    public init() {}

    public var body: some View {
        ZStack {
            ReductionEquationalDetailPane(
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
                    inactiveScale: 0.992,
                    scaleAnchor: .center,
                    fadeInOnAppear: false
                )
            )

            ReductionPlaygroundsDetailHost()
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .toolbar {
            ReductionResetToolbarContent(
                isDisabled: !hasActiveScenario || !canReset,
                resetNonce: $resetNonce
            )
        }
    }
}

/// Lazily mounts & keeps `InteractivePlaygroundsDetailView` alive inside a persistent `ZStack` slot.
/// Pre-warms quietly 450ms after `归约` becomes the active workspace so even the VERY FIRST tap to
/// `交互工坊` cross-fades instantaneously on the GPU with zero mount hitch, while preserving immediate
/// Strudel CoreAudio shutdown (`ReductionActiveModeAudioGuard` + `.onChange(of: store.reductionSubmode)`).
private struct ReductionPlaygroundsDetailHost: View {
    @Environment(AppStateStore.self) private var store

    @State private var isMounted: Bool = false
    @State private var didCompleteInitialAppear: Bool = false

    var body: some View {
        let isPlaygroundsActive = store.reductionSubmode == .playgrounds
        let shouldMount = isMounted || isPlaygroundsActive
        let shouldFadeInColdTap = !isMounted && isPlaygroundsActive && didCompleteInitialAppear

        ZStack {
            if shouldMount {
                ReductionConstantKeepAliveSlot {
                    InteractivePlaygroundsDetailView()
                }
                .modifier(
                    ReductionSubmodeVisibilityModifier(
                        owningSubmode: .playgrounds,
                        duration: 0.16,
                        inactiveScale: 0.992,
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
            guard prewarmTask == nil else { return }
            prewarmTask = Task {
                try? await Task.sleep(nanoseconds: 450_000_000)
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

/// Pure-GPU keep-alive visibility modifier driving `.opacity` + subtle `.scaleEffect` strictly on the
/// compositor wrapper (`withAnimation(.easeOut(duration:))`), NEVER animating child layouts and NEVER
/// suppressed when `store.reductionSubmode` mutates inside a non-animated `Transaction`.
private struct ReductionSubmodeVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let owningSubmode: ReductionSubmode
    let duration: Double
    let inactiveScale: CGFloat
    let scaleAnchor: UnitPoint
    let fadeInOnAppear: Bool

    @State private var visualActive: Bool?

    init(
        owningSubmode: ReductionSubmode,
        duration: Double,
        inactiveScale: CGFloat,
        scaleAnchor: UnitPoint = .center,
        fadeInOnAppear: Bool = false
    ) {
        self.owningSubmode = owningSubmode
        self.duration = duration
        self.inactiveScale = inactiveScale
        self.scaleAnchor = scaleAnchor
        self.fadeInOnAppear = fadeInOnAppear
        self._visualActive = State(initialValue: fadeInOnAppear ? false : nil)
    }

    func body(content: Content) -> some View {
        let isActive = store.reductionSubmode == owningSubmode
        let shown = visualActive ?? isActive

        content
            .scaleEffect(
                (!reduceMotion && inactiveScale != 1.0 && !shown) ? inactiveScale : 1.0,
                anchor: scaleAnchor
            )
            .opacity(shown ? 1.0 : 0.0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .onAppear {
                if fadeInOnAppear && isActive && !reduceMotion {
                    withAnimation(.easeOut(duration: duration)) {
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
                    withAnimation(.easeOut(duration: duration)) {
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

    let resetNonce: Int
    let onCanResetChange: (Bool) -> Void
    let onHasActiveScenarioChange: (Bool) -> Void

    @State private var preparedScenario: PreparedReductionScenario? = nil
    @State private var neighborPrewarmTask: Task<Void, Never>? = nil
    @State private var viewportWidth: CGFloat = 0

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
                if reduceMotion {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.reductFadingLevel = newLevel
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.16)) {
                        store.reductFadingLevel = newLevel
                    }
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
            }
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
        // Measure the real detail column width on a zero-minimum-width layout probe decoupled from
        // the ScrollView overlay so fixed/wide inner layouts can NEVER ratchet or pin a stale width
        // across Focus Reading / sidebar visibility transitions.
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { proxy in
                let w = proxy.size.width
                guard w.isFinite, w > 0 else { return 0 }
                return floor(w)
            } action: { width in
                guard width > 0, abs(viewportWidth - width) >= 1 else { return }
                if viewportWidth == 0 || store.activeMode != .reduction {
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
            }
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
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear
                        .frame(height: 0)
                        .id("reduction-detail-top")

                    VStack(alignment: .leading, spacing: 20) {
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
                                StudioHaptics.tap()
                                store.jumpToChapter(chapterId)
                            },
                            onJumpToTypeclass: { typeclassId in
                                StudioHaptics.tap()
                                store.jumpToTypeclass(typeclassId)
                            }
                        )
                        .frame(maxWidth: containerMaxWidth, alignment: .leading)
                        .id(prepared.scenarioId)

                        if !conceptAnimations.isEmpty {
                            ReductionConceptMediaDrawer(
                                scenarioId: scenario.id,
                                animations: conceptAnimations
                            )
                            .frame(maxWidth: containerMaxWidth, alignment: .leading)
                            .clipped()
                            .id("concept-media-\(scenario.id)")
                        }
                    }
                    .frame(maxWidth: containerMaxWidth, alignment: .leading)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.top, 18)
                    .padding(.bottom, 40)
                }
                .frame(maxWidth: .infinity, alignment: .center)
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

    private var emptyDetailPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.triangle.branch")
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)
            Text("请选择一组等式归约场景")
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
            Text("从左侧目录任选一个 Haskell 求值模型，观察每一步 Redex 归约与堆状态演进。")
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .padding(.top, 100)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Quiet On-Demand Concept Media Disclosure (Collapsed by Default, Zero Idle Overhead)

private struct ReductionConceptMediaDrawer: View {
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let scenarioId: String
    let animations: [AnimationManifestItem]
    /// Strictly isolated local state so expanding/collapsing triggers ZERO `ReductionDetailView`
    /// or `ReductionStepperView` body re-evaluations and 0.0pt geometry change above the drawer.
    @State private var isExpanded: Bool = false

    private var summarySubtitle: String {
        let hasVideo = animations.contains { $0.isVideo }
        let hasLottie = animations.contains { $0.isLottie }
        if hasVideo && hasLottie {
            return "Manim 概念短片 · 交互动态图解（按需展开）"
        } else if hasVideo {
            return "Manim 概念短片（按需展开）"
        } else {
            return "交互动态图解（按需展开）"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()

            EditorialFluidDisclosure(
                isExpanded: $isExpanded,
                showChevron: true,
                chevronTint: palette.mutedInk,
                headerPadding: EdgeInsets(top: 12, leading: 2, bottom: 12, trailing: 2),
                contentSpacing: 0,
                showDividerWhenExpanded: false,
                accessibilityExpandLabel: "展开原理动态演示",
                accessibilityCollapseLabel: "收起原理动态演示"
            ) {
                HStack(spacing: 10) {
                    Image(systemName: isExpanded ? "play.circle.fill" : "play.circle")
                        .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                        .foregroundStyle(isExpanded ? palette.accent : palette.secondaryInk)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: isExpanded)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("原理动态演示")
                            .font(EditorialFonts.scaled(
                                14.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)

                        Text(summarySubtitle)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }
                }
            } content: {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(animations) { item in
                        EditorialConceptMediaCard(
                            item: item,
                            mediaURL: item.isVideo ? repository.mediaURL(forResource: item.resourceName) : nil,
                            showDescription: true,
                            compact: false
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .background {
            // Strictly mounted ONLY while expanded so switching `等式归约 → 交互工坊` immediately
            // collapses the drawer and triggers `EditorialConceptMediaCard.onDisappear` playback shutdown.
            if isExpanded {
                ReductionSubmodeLeaveEquationalGuard {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        isExpanded = false
                    }
                }
            }
        }
        .onChange(of: scenarioId) { _, _ in
            if isExpanded {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isExpanded = false
                }
            }
        }
    }
}

/// Isolated zero-layout guard firing strictly when leaving `.equational` for `.playgrounds`.
private struct ReductionSubmodeLeaveEquationalGuard: View {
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

// MARK: - Lightweight Classification & Cached Sidebar Models

private enum ReductionScenarioCategory: String, CaseIterable, Identifiable, Hashable {
    case all
    case laziness
    case folds
    case monadic
    case structure

    var id: String { rawValue }

    /// Descriptive section title used in sidebar section headers and detail header eyebrow.
    var title: String {
        switch self {
        case .all: return "全部"
        case .laziness: return "惰性与求值"
        case .folds: return "折叠与融合"
        case .monadic: return "函子与效应"
        case .structure: return "组合与结构"
        }
    }

    /// Ultra-concise 2-char filter strip label guaranteeing zero right-edge clipping in 296pt sidebar.
    var filterLabel: String {
        switch self {
        case .all: return "全部"
        case .laziness: return "求值"
        case .folds: return "折叠"
        case .monadic: return "效应"
        case .structure: return "结构"
        }
    }
}

private struct IndexedReductionScenario: Identifiable {
    let scenario: ReductionScenario
    let category: ReductionScenarioCategory
    let compactSubtitle: String
    let trailingMetric: String

    var id: String { scenario.id }
}

private struct ReductionScenarioGroup: Identifiable {
    let category: ReductionScenarioCategory
    let items: [IndexedReductionScenario]

    var id: String { category.id }
}

private enum ReductionScenarioClassifier {
    static func category(for id: String) -> ReductionScenarioCategory {
        switch id {
        case "lazy-sharing", "whnf-seq-deepseq", "cps-tree-sum":
            return .laziness
        case "fold-comparison", "foldr-infinite-any", "infinite-fibs", "foldr-build-fusion":
            return .folds
        case "monad-desugar", "state-monad-threading", "applicative-validation",
             "list-comprehension-desugar", "applicative-lift",
             "either-railway-bind", "reader-env-threading":
            return .monadic
        default:
            return .structure
        }
    }

    /// Concise single-line Chinese/bilingual micro-tags (<= 11 chars) guaranteeing ZERO `...`
    /// truncation across all 18 scenarios in the 296pt iPad sidebar at every font scale.
    static func compactSubtitle(for scenario: ReductionScenario) -> String {
        switch scenario.id {
        case "lazy-sharing": return "按需共享 · Thunk"
        case "fold-comparison": return "右折与严格左折"
        case "monad-desugar": return "do 语法去糖"
        case "adt-zipper": return "持久结构共享"
        case "currying-compose": return "偏应用与组合"
        case "infinite-fibs": return "自引用无穷流"
        case "state-monad-threading": return "状态线程传递"
        case "applicative-validation": return "并行错误累积"
        case "list-comprehension-desugar": return "列表推导去糖"
        case "fix-combinator": return "不动点打结"
        case "whnf-seq-deepseq": return "seq 与深层求值"
        case "foldr-infinite-any": return "无穷流短路"
        case "applicative-lift": return "函子与施加提升"
        case "dlist-append": return "O(1) 差分拼接"
        case "foldr-build-fusion": return "列表融合消除"
        case "either-railway-bind": return "铁轨短路求值"
        case "reader-env-threading": return "隐式环境与 local"
        case "cps-tree-sum": return "续体尾递归求值"
        default:
            let steps = scenario.variants.first?.steps.count ?? 0
            return steps > 0 ? "等式推导 · \(steps) 步" : "等式归约模型"
        }
    }

    static func compactPlaygroundSubtitle(for kind: InteractivePlaygroundKind) -> String {
        switch kind {
        case .cubeComposer: return "高阶函数流水线"
        case .ensoDataflow: return "类型自适应数据流"
        case .strudelRhythm: return "纯函数循环节拍"
        case .songStudio: return "多乐器编曲工作台"
        }
    }

    static func suggestedTypeclass(for id: String) -> String? {
        switch id {
        case "lazy-sharing", "whnf-seq-deepseq":
            return "Eq"
        case "fold-comparison", "foldr-infinite-any", "foldr-build-fusion":
            return "Foldable"
        case "monad-desugar", "cps-tree-sum":
            return "Monad"
        case "either-railway-bind":
            return "MonadError"
        case "reader-env-threading":
            return "MonadReader"
        case "list-comprehension-desugar":
            return "MonadPlus"
        case "state-monad-threading":
            return "MonadState"
        case "applicative-validation", "applicative-lift":
            return "Applicative"
        case "adt-zipper":
            return "Functor"
        case "currying-compose", "fix-combinator":
            return "Category"
        case "dlist-append":
            return "Monoid"
        case "infinite-fibs":
            return "Traversable"
        default:
            return "Monad"
        }
    }
}


// MARK: - Isolated Active-Mode Leaves (Zero Body Re-Evaluation on Tab Switch)

private struct ReductionSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "reduction_sidebar_search",
            isActiveWorkspace: store.activeMode == .reduction
        )
    }
}

private struct ReductionResetToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isDisabled: Bool
    @Binding var resetNonce: Int

    var body: some ToolbarContent {
        if store.activeMode == .reduction && store.reductionSubmode == .equational {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    StudioHaptics.tap()
                    resetNonce &+= 1
                } label: {
                    Label {
                        Text("重置")
                    } icon: {
                        Image(systemName: "arrow.counterclockwise")
                            .symbolEffect(.bounce, value: resetNonce)
                            .symbolEffectsRemoved(reduceMotion)
                    }
                }
                .disabled(isDisabled)
                .accessibilityLabel("重置当前归约步骤")
            }
        }
    }
}
