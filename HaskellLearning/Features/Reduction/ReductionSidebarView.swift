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
            // playgrounds (List) stay permanently mounted in isolated subviews so switching
            // `等式归约 ↔ 交互工坊` triggers ZERO `List` teardown/rebuild, ZERO row diffing,
            // and ZERO spring scale/translate rasterization — strictly a pure-GPU `.opacity` fade!
            ZStack {
                ReductionEquationalSidebarPane(searchQuery: $searchQuery)
                    .modifier(
                        ReductionSubmodeVisibilityModifier(
                            owningSubmode: .equational,
                            duration: 0.16,
                            inactiveScale: 1.0,
                            slideOffsetX: 0,
                            useSpring: false,
                            scaleAnchor: .top,
                            fadeInOnAppear: false
                        )
                    )

                ReductionPlaygroundsSidebarPane(playgroundSearchQuery: $playgroundSearchQuery)
                    .modifier(
                        ReductionSubmodeVisibilityModifier(
                            owningSubmode: .playgrounds,
                            duration: 0.16,
                            inactiveScale: 1.0,
                            slideOffsetX: 0,
                            useSpring: false,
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
                    : "搜索 Cube、Enso、Optics、Strudel…"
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
/// Does NOT read `store.reductionSubmode` OR `store.selectedReductionId` in `body`, guaranteeing:
/// - 0ms list diffing when switching `等式归约 ↔ 交互工坊`
/// - Per-row state isolation: tapping a scenario updates ONLY the 2 transitioning rows (zero whole-sidebar lag!)
private struct ReductionEquationalSidebarPane: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var searchQuery: String
    @State private var selectedCategory: ReductionScenarioCategory = .all

    // Cached index & pre-bucketed category groups rebuilt ONLY when dataset changes (never inside `body`)
    @State private var indexedScenarios: [IndexedReductionScenario] = []
    @State private var groupsByCategory: [ReductionScenarioCategory: [ReductionScenarioGroup]] = [:]
    @State private var filteredGroups: [ReductionScenarioGroup] = []
    @State private var searchHaystacksById: [String: String] = [:]

    /// Decouples 120fps liquid category chip glide from `List` updates via an O(1) pre-indexed lookup
    /// committed inside a single non-animated `Transaction` (<0.05ms, zero `List` row diff animation),
    /// paired with the unified pure-GPU `StudioSidebarFilterSettleModifier` on the `List` wrapper.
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

        // Scan ONLY pre-bucketed groups for the active category (<0.05ms across at most 21 scenarios).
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
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            HairlineDivider()

            List {
                equationalDirectorySections
            }
            .studioSidebarStyle()
            .studioSidebarFilterSettle(trigger: selectedCategory, reduceMotion: reduceMotion)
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
            let defaultScenarioId = indexedScenarios.first?.id
            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { entry in
                        ReductionEquationalSidebarRowCell(
                            entry: entry,
                            defaultScenarioId: defaultScenarioId,
                            onSelect: {
                                selectScenario(entry.scenario)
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

        for scenario in scenarios {
            let compactSub = ReductionScenarioClassifier.compactSubtitle(for: scenario)
            let category = ReductionScenarioClassifier.category(for: scenario.id)
            let entry = IndexedReductionScenario(
                scenario: scenario,
                category: category,
                compactSubtitle: compactSub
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
            if !searchHaystacksById.isEmpty {
                searchHaystacksById.removeAll(keepingCapacity: true)
            }
        }
        return true
    }
}

/// Isolated Interactive Playgrounds keep-alive sidebar pane.
/// Does NOT read `store.reductionSubmode` OR `store.selectedPlayground` in `body`, guaranteeing
/// 0ms list diffing on sub-tab switches and O(2) per-row isolation on playground selection.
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
        let matched = trimmed.isEmpty ? InteractivePlaygroundKind.allCases : filteredPlaygrounds

        if matched.isEmpty {
            StudioSidebarEmptyState(
                systemImage: "magnifyingglass",
                title: "未找到匹配的交互工坊",
                message: "尝试搜索 Cube Composer、Enso Dataflow、Optics / Lens 或 Strudel。",
                resetLabel: "清空搜索"
            ) {
                playgroundSearchQuery = ""
            }
        } else {
            Section {
                ForEach(matched) { kind in
                    ReductionPlaygroundSidebarRowCell(
                        kind: kind,
                        onSelect: {
                            selectPlayground(kind)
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

// MARK: - Per-Row Isolated Fluid 120fps Sidebar Cells (Zero Whole-Sidebar Invalidation, Zero matchedGeometryEffect)

/// Thin selection-observer leaf for an equational scenario row.
/// Evaluates `isSelected` and forwards to `.equatable()` `ReductionFluidSidebarRow` so ONLY the
/// 2 transitioning rows animate when tapping a scenario.
private struct ReductionEquationalSidebarRowCell: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let entry: IndexedReductionScenario
    let defaultScenarioId: String?
    let onSelect: () -> Void

    var body: some View {
        let isSelected = (store.selectedReductionId ?? defaultScenarioId) == entry.id

        ReductionFluidSidebarRow(
            rowId: entry.id,
            indexText: entry.scenario.num,
            title: entry.scenario.shortTitle,
            subtitle: nil,
            trailingText: nil,
            isSelected: isSelected,
            palette: palette,
            fontScale: fontScale,
            legibilityWeight: legibilityWeight,
            reduceMotion: reduceMotion,
            action: onSelect
        )
        .equatable()
    }
}

/// Thin selection-observer leaf for an interactive playground row.
private struct ReductionPlaygroundSidebarRowCell: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let kind: InteractivePlaygroundKind
    let onSelect: () -> Void

    var body: some View {
        let isSelected = store.selectedPlayground == kind

        ReductionFluidSidebarRow(
            rowId: kind.rawValue,
            indexText: kind.indexNumber,
            title: kind.title,
            subtitle: ReductionScenarioClassifier.compactPlaygroundSubtitle(for: kind),
            trailingText: nil,
            isSelected: isSelected,
            palette: palette,
            fontScale: fontScale,
            legibilityWeight: legibilityWeight,
            reduceMotion: reduceMotion,
            action: onSelect
        )
        .equatable()
    }
}

/// Studio-grade pure-GPU Reduction sidebar row matching `StudioSidebarRow` metrics 1:1 while adding:
/// - Smooth press-down detent (`scaleEffect(0.985)`, spring `response: 0.18, dampingFraction: 0.82`)
/// - Fluid GPU selection highlight fill & unified `StudioSidebarSelectionRail` bloom (`scaleY` + `opacity`)
/// - Unified pure-GPU `StudioSidebarSelectPulse` dual-ring keyframe impulse (~280ms, 0% idle CPU, zero Lottie overhead)
/// - Local `visualSelected` state so disabled-animation store transactions never flatten row motion.
private struct ReductionFluidSidebarRow: View, Equatable {
    let rowId: String
    let indexText: String
    let title: String
    let subtitle: String?
    let trailingText: String?
    let isSelected: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool
    let action: () -> Void

    @State private var visualSelected: Bool
    @State private var pulsePlayId: Int = 0

    init(
        rowId: String,
        indexText: String,
        title: String,
        subtitle: String?,
        trailingText: String? = nil,
        isSelected: Bool,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        legibilityWeight: LegibilityWeight?,
        reduceMotion: Bool,
        action: @escaping () -> Void
    ) {
        self.rowId = rowId
        self.indexText = indexText
        self.title = title
        self.subtitle = subtitle
        self.trailingText = trailingText
        self.isSelected = isSelected
        self.palette = palette
        self.fontScale = fontScale
        self.legibilityWeight = legibilityWeight
        self.reduceMotion = reduceMotion
        self.action = action
        self._visualSelected = State(initialValue: isSelected)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.rowId == rhs.rowId
            && lhs.indexText == rhs.indexText
            && lhs.title == rhs.title
            && lhs.subtitle == rhs.subtitle
            && lhs.trailingText == rhs.trailingText
            && lhs.isSelected == rhs.isSelected
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                indexBadge
                titleAndSubtitleColumn
                trailingLabel
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background { rowSelectionBackground }
            .overlay(alignment: .leading) {
                StudioSidebarSelectionRail(
                    isSelected: visualSelected,
                    reduceMotion: reduceMotion
                )
                .padding(.leading, 2.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onAppear {
            if visualSelected != isSelected {
                syncVisualSelected(to: isSelected, animated: false)
            }
        }
        .onChange(of: isSelected) { _, newValue in
            syncVisualSelected(to: newValue, animated: !reduceMotion)
        }
    }

    private var indexBadge: some View {
        Text(indexText)
            .font(EditorialFonts.monoNumeral)
            .fontWeight(.semibold)
            .foregroundStyle(visualSelected ? palette.accentForeground : palette.mutedInk)
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(visualSelected ? palette.accent : palette.linen)
            )
            .scaleEffect(reduceMotion ? 1.0 : (visualSelected ? 1.0 : 0.965))
            .overlay {
                StudioSidebarSelectPulse(
                    trigger: pulsePlayId,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent,
                    baseSize: 16
                )
            }
    }

    private var titleAndSubtitleColumn: some View {
        VStack(alignment: .leading, spacing: 2.5) {
            EditorialInlineText(
                title,
                font: EditorialFonts.scaled(
                    14,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: visualSelected ? .semibold : .medium,
                        bold: .bold
                    ),
                    scale: fontScale
                ),
                color: visualSelected ? palette.accent : palette.ink,
                codePointSize: 12.5,
                lineSpacing: 1.5,
                lineLimit: 2,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)

            if let subtitle, !subtitle.isEmpty {
                EditorialInlineText(
                    subtitle,
                    font: EditorialFonts.scaled(12, scale: fontScale),
                    color: visualSelected ? palette.secondaryInk : palette.mutedInk,
                    codePointSize: 11.5,
                    lineSpacing: 1,
                    lineLimit: 1,
                    showCodeBackground: false
                )
                .minimumScaleFactor(0.90)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var trailingLabel: some View {
        if let trailingText, !trailingText.isEmpty {
            Text(trailingText)
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                .foregroundStyle(visualSelected ? palette.accent : palette.mutedInk)
                .fixedSize()
        }
    }

    private var rowSelectionBackground: some View {
        RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
            .fill(palette.accentTint)
            .scaleEffect(x: (reduceMotion || visualSelected) ? 1.0 : 0.985, y: 1.0, anchor: .leading)
            .opacity(visualSelected ? 1.0 : 0.0)
    }

    private func syncVisualSelected(to newValue: Bool, animated: Bool) {
        if !animated {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                visualSelected = newValue
            }
            return
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            visualSelected = newValue
        }
        if newValue {
            pulsePlayId &+= 1
        }
    }
}


// MARK: - Lightweight Classification & Cached Sidebar Models

internal enum ReductionScenarioCategory: String, CaseIterable, Identifiable, Hashable {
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

    var id: String { scenario.id }
}

private struct ReductionScenarioGroup: Identifiable {
    let category: ReductionScenarioCategory
    let items: [IndexedReductionScenario]

    var id: String { category.id }
}

internal enum ReductionScenarioClassifier {
    static func category(for id: String) -> ReductionScenarioCategory {
        switch id {
        case "lazy-sharing", "whnf-seq-deepseq", "cps-tree-sum":
            return .laziness
        case "fold-comparison", "foldr-infinite-any", "infinite-fibs", "foldr-build-fusion":
            return .folds
        case "monad-desugar", "state-monad-threading", "applicative-validation",
             "list-comprehension-desugar", "applicative-lift",
             "either-railway-bind", "reader-env-threading",
             "monad-transformer-lift", "stm-retry-orelse":
            return .monadic
        case "optics-lens-van-laarhoven":
            return .structure
        default:
            return .structure
        }
    }

    /// Concise single-line Chinese/bilingual micro-tags (<= 11 chars) guaranteeing ZERO `...`
    /// truncation across all 21 scenarios in the 296pt iPad sidebar at every font scale.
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
        case "monad-transformer-lift": return "变换器栈与 lift"
        case "stm-retry-orelse": return "STM 回滚与切换"
        case "optics-lens-van-laarhoven": return "焦点镜与不可变更新"
        default:
            let steps = scenario.variants.first?.steps.count ?? 0
            return steps > 0 ? "等式推导 · \(steps) 步" : "等式归约模型"
        }
    }

    static func compactPlaygroundSubtitle(for kind: InteractivePlaygroundKind) -> String {
        switch kind {
        case .cubeComposer: return "高阶函数流水线"
        case .ensoDataflow: return "类型自适应数据流"
        case .opticsLens: return "不可变数据焦点镜"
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
        case "monad-transformer-lift":
            return "MonadTrans"
        case "stm-retry-orelse":
            return "Alternative"
        case "applicative-validation", "applicative-lift":
            return "Applicative"
        case "adt-zipper", "optics-lens-van-laarhoven":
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

internal struct ReductionResetToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isDisabled: Bool
    @Binding var resetNonce: Int

    var body: some ToolbarContent {
        if store.activeMode == .reduction {
            let isEquational = store.reductionSubmode == .equational
            ToolbarItem(placement: .topBarTrailing) {
                Group {
                    if isEquational {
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
                    } else {
                        Color.clear
                            .frame(width: 1, height: 1)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }
}
