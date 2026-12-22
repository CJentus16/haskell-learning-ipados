import Observation
import QuartzCore
import SwiftUI

// MARK: - Cross-Column Typeclass Studio State (Scoped to Typeclass Module)

@MainActor
@Observable
private final class TypeclassStudioCoordinator {
    static let shared = TypeclassStudioCoordinator()

    // Graph filter & camera focus coordination between Sidebar and Detail
    var selectedClusterFilter: String = "ALL"
    var focusRequestToken: Int = 0
    var focusRequestNodeId: String? = nil

    // Typed Holes ephemeral UI session state (candidate selections & solved state persist in `AppStateStore`)
    var revealedStepsCountByHole: [String: Int] = [:]
    var showGhcHintByHole: [String: Bool] = [:]
    var wrongShakeTriggerByKey: [String: Int] = [:]

    private init() {}

    func requestFocus(on nodeId: String, in repository: CurriculumRepository) {
        if selectedClusterFilter != "ALL",
           let node = repository.typeclassNode(id: nodeId),
           node.cluster != selectedClusterFilter {
            selectedClusterFilter = "ALL"
        }
        focusRequestNodeId = nodeId
        focusRequestToken += 1
    }
}

/// Narrowly-scoped observable telemetry so live 120fps pinch zoom percentages update ONLY the
/// single `TypeclassZoomPercentReadout` leaf text without re-evaluating `TypeclassDetailView`.
@MainActor
@Observable
private final class TypeclassCameraHUDState {
    var zoomPercent: Int = 100
}

/// Non-observable cluster-filter switch controller for `TypeclassSidebarView`:
/// yields one main-actor turn so Frame 0 belongs 100% to the 120fps liquid chip glide
/// and O(1) non-animated sidebar swap, while cancelling superseded rapid taps.
@MainActor
private final class TypeclassSwitchController {
    private var clusterFilterTask: Task<Void, Never>?
    private var pendingClusterFilter: String?

    func scheduleClusterFilter(_ newFilter: String, studio: TypeclassStudioCoordinator) {
        clusterFilterTask?.cancel()
        clusterFilterTask = nil
        guard studio.selectedClusterFilter != newFilter else {
            pendingClusterFilter = nil
            return
        }
        pendingClusterFilter = newFilter
        clusterFilterTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard !Task.isCancelled else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                studio.selectedClusterFilter = newFilter
            }
            self?.pendingClusterFilter = nil
            self?.clusterFilterTask = nil
        }
    }

    func cancelClusterFilterIfExternalChange(to newFilter: String) {
        if let pending = pendingClusterFilter, pending != newFilter {
            clusterFilterTask?.cancel()
            clusterFilterTask = nil
            pendingClusterFilter = nil
        }
    }

    func cancelAll() {
        clusterFilterTask?.cancel()
        clusterFilterTask = nil
        pendingClusterFilter = nil
    }
}

/// Pure-GPU keep-alive cross-fade wrapper for sub-tab panes.
/// Animates ONLY its own outer `.opacity` and optional `.scaleEffect` layers in an isolated
/// `.easeOut` transaction so child `List`s, `ScrollView`s, and `Canvas` layers receive ZERO
/// layout-diff animation churn even when `store.typeclassSubmode` mutates inside a non-animated transaction.
private struct TypeclassCrossfadeLayer<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isActive: Bool
    let duration: Double
    let inactiveScale: CGFloat
    let disableWhenInactive: Bool
    let animateInitialAppear: Bool
    private let content: Content

    @State private var animatedActive: Bool

    init(
        isActive: Bool,
        duration: Double = 0.16,
        inactiveScale: CGFloat = 0.992,
        disableWhenInactive: Bool = false,
        animateInitialAppear: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.isActive = isActive
        self.duration = duration
        self.inactiveScale = inactiveScale
        self.disableWhenInactive = disableWhenInactive
        self.animateInitialAppear = animateInitialAppear
        self.content = content()
        self._animatedActive = State(initialValue: animateInitialAppear ? false : isActive)
    }

    var body: some View {
        content
            .scaleEffect(reduceMotion || inactiveScale == 1.0 ? 1.0 : (animatedActive ? 1.0 : inactiveScale))
            .opacity(animatedActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .disabled(disableWhenInactive && !isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .onAppear {
                guard animateInitialAppear, isActive, !animatedActive else { return }
                if reduceMotion {
                    animatedActive = true
                } else {
                    withAnimation(.easeOut(duration: duration)) {
                        animatedActive = true
                    }
                }
            }
            .onChange(of: isActive) { _, next in
                guard animatedActive != next else { return }
                if reduceMotion {
                    animatedActive = next
                } else {
                    withAnimation(.easeOut(duration: duration)) {
                        animatedActive = next
                    }
                }
            }
    }
}

private struct IndexedTypeclassSidebarNode: Identifiable {
    let node: TypeclassNode
    let compactModule: String
    let searchText: String

    var id: String { node.id }
}

private struct TypeclassSidebarGroup: Identifiable {
    let cluster: TypeclassCluster
    let items: [IndexedTypeclassSidebarNode]

    var id: String { cluster.id }
}

private struct IndexedTypedHoleSidebarItem: Identifiable {
    let holeId: String
    let indexText: String
    let displayTitle: String
    let fullTitle: String
    let compactSignature: String
    let allowsTwoLineSignature: Bool
    let searchText: String

    var id: String { holeId }
}

/// Single-identity modal destination so tapping related nodes inside the sheet
/// smoothly morphs monograph content without dismissing & re-presenting the sheet.
private enum TypeclassSheetDestination: Identifiable {
    case specimen

    var id: String { "specimen" }
}

/// Architectural cluster short labels for Typeclassopedia sidebar filters.
/// Strictly monochrome — no competing rainbow cluster hues.
private enum TypeclassClusterStyle {
    static func shortTitle(for cluster: TypeclassCluster) -> String {
        switch cluster.id {
        case "value-algebra": return "代数"
        case "container-effect": return "效应脊柱"
        case "mtl-effects": return "MTL"
        case "traversal-dual": return "遍历/对偶"
        case "generalised-morphism": return "范畴/态射"
        default: return cluster.labelZh
        }
    }
}

// MARK: - Layout-Stable Tactile Button Styles (Zero Bounds Shift)

private struct ConstellationTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var pressedScale: CGFloat = 0.955
    var pressedOpacity: Double = 0.80

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? pressedScale : 1.0))
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

/// Weighted Apple-native tactile spring press style (GPU-only scale + opacity, zero layout shift)
/// calibrated for primary floating specimen actions.
private struct ConstellationWeightedButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var pressedScale: CGFloat = 0.965
    var pressedOpacity: Double = 0.88

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? pressedScale : 1.0))
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

// MARK: - Unified Native Sidebar (`TypeclassSidebarView`)

/// Native iPadOS sidebar for the Typeclass Graph & Typed Holes studio.
/// Pinned stationary header (search field + submode switch + lightweight cluster chips) sits ABOVE `List`
/// so scrolling and searching stay locked at 120fps with zero `.searchable` / `UISearchController` churn,
/// zero synchronous filtering in `var body`, and zero auto-selection mutations while typing.
public struct TypeclassSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var switchController = TypeclassSwitchController()
    @State private var localClusterFilter: String = TypeclassStudioCoordinator.shared.selectedClusterFilter
    @State private var graphSearchQuery: String = ""
    @State private var holeSearchQuery: String = ""

    // Pre-indexed sidebar caches updated strictly once on mount & on debounced search changes
    // (NEVER filtered inside `var body`; cluster chip switching is O(1) dictionary lookup < 0.05ms)
    @State private var indexedNodes: [IndexedTypeclassSidebarNode] = []
    @State private var unfilteredNodeGroups: [TypeclassSidebarGroup] = []
    @State private var unfilteredGroupsByClusterId: [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)] = [:]
    @State private var indexedHoles: [IndexedTypedHoleSidebarItem] = []
    @State private var filteredNodeGroups: [TypeclassSidebarGroup] = []
    @State private var filteredVisibleGraphCount: Int = 0
    @State private var filteredHoles: [IndexedTypedHoleSidebarItem] = []
    @State private var cachedClusterFilterOptions: [StudioSidebarFilterOption] = []
    @State private var lastAppliedGraphQuery: String = ""
    @State private var lastAppliedHoleQuery: String = ""
    @State private var lastAppliedGraphTaskKey: String = ""
    @State private var lastAppliedHoleTaskKey: String = ""
    @State private var hasInitializedCache: Bool = false

    public init() {}

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var defaultNodeId: String? {
        repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
    }

    private var defaultHoleId: String? {
        dataset.typedHoles.first?.id
    }

    private var activeSearchBinding: Binding<String> {
        Binding(
            get: { store.typeclassSubmode == .graph ? graphSearchQuery : holeSearchQuery },
            set: { newValue in
                if store.typeclassSubmode == .graph {
                    graphSearchQuery = newValue
                } else {
                    holeSearchQuery = newValue
                }
            }
        )
    }

    private var graphFilterTaskKey: String {
        "\(graphSearchQuery)|\(localClusterFilter)|\(dataset.nodes.count)"
    }

    private var holeFilterTaskKey: String {
        "\(holeSearchQuery)|\(dataset.typedHoles.count)"
    }

    private func buildClusterFilterOptions() -> [StudioSidebarFilterOption] {
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(
                id: "ALL",
                title: "全部",
                count: dataset.nodes.count,
                systemImage: "square.grid.2x2"
            )
        ]
        var seenIds: Set<String> = ["ALL"]
        for cluster in dataset.clusters {
            let count = repository.typeclassClusterNodeCount(for: cluster.id)
            guard count > 0, seenIds.insert(cluster.id).inserted else { continue }
            options.append(
                StudioSidebarFilterOption(
                    id: cluster.id,
                    title: TypeclassClusterStyle.shortTitle(for: cluster),
                    count: count
                )
            )
        }
        return options
    }

    private func buildIndexedNodes() -> [IndexedTypeclassSidebarNode] {
        dataset.nodes.map { node in
            IndexedTypeclassSidebarNode(
                node: node,
                compactModule: Self.compactModuleDisplay(for: node.module),
                searchText: "\(node.id) \(node.module) \(node.kind) \(node.intuition) \(node.minimalDefinition)".lowercased()
            )
        }
    }

    private func buildIndexedHoles() -> [IndexedTypedHoleSidebarItem] {
        dataset.typedHoles.enumerated().map { idx, hole in
            let sig = Self.compactHoleSignature(for: hole.inferredHoleType)
            return IndexedTypedHoleSidebarItem(
                holeId: hole.id,
                indexText: String(format: "%02d", idx + 1),
                displayTitle: Self.compactHoleSidebarTitle(for: hole.title),
                fullTitle: hole.title,
                compactSignature: sig,
                allowsTwoLineSignature: sig.count > 36,
                searchText: "\(hole.title) \(hole.conceptTag) \(hole.inferredHoleType) \(hole.relatedTypeclass ?? "") \(hole.fullTemplate)".lowercased()
            )
        }
    }

    private func computeGraphGroups(
        from entries: [IndexedTypeclassSidebarNode],
        clusterFilter: String,
        query: String
    ) -> (groups: [TypeclassSidebarGroup], visibleCount: Int) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var byCluster: [String: [IndexedTypeclassSidebarNode]] = [:]
        var visibleCount = 0

        for entry in entries {
            if clusterFilter != "ALL" && entry.node.cluster != clusterFilter {
                continue
            }
            if !trimmed.isEmpty && !entry.searchText.contains(trimmed) {
                continue
            }
            byCluster[entry.node.cluster, default: []].append(entry)
            visibleCount += 1
        }

        var groups: [TypeclassSidebarGroup] = []
        groups.reserveCapacity(dataset.clusters.count)
        for cluster in dataset.clusters {
            if let list = byCluster[cluster.id], !list.isEmpty {
                groups.append(TypeclassSidebarGroup(cluster: cluster, items: list))
            }
        }
        return (groups, visibleCount)
    }

    private func buildUnfilteredGroupsByClusterId(
        from allGroups: [TypeclassSidebarGroup],
        totalCount: Int
    ) -> [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)] {
        var map: [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)] = [:]
        map.reserveCapacity(allGroups.count + 1)
        map["ALL"] = (allGroups, totalCount)
        for group in allGroups {
            map[group.cluster.id] = ([group], group.items.count)
        }
        return map
    }

    private func fastGraphGroups(
        forClusterFilter clusterFilter: String,
        query: String,
        nodes: [IndexedTypeclassSidebarNode]? = nil,
        byClusterMap: [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)]? = nil
    ) -> (groups: [TypeclassSidebarGroup], visibleCount: Int) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let lookup = byClusterMap ?? unfilteredGroupsByClusterId
            if let hit = lookup[clusterFilter] {
                return hit
            }
        }
        return computeGraphGroups(
            from: nodes ?? indexedNodes,
            clusterFilter: clusterFilter,
            query: trimmed
        )
    }

    private func computeFilteredHoles(
        from entries: [IndexedTypedHoleSidebarItem],
        query: String
    ) -> [IndexedTypedHoleSidebarItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return entries }
        return entries.filter { $0.searchText.contains(trimmed) }
    }

    private func rebuildInitialSidebarCache() {
        let needsNodes = indexedNodes.count != dataset.nodes.count || (unfilteredNodeGroups.isEmpty && !dataset.nodes.isEmpty)
        let needsHoles = indexedHoles.count != dataset.typedHoles.count

        guard needsNodes || needsHoles || !hasInitializedCache else { return }

        let activeFilter = studio.selectedClusterFilter
        let nodes = needsNodes ? buildIndexedNodes() : indexedNodes
        let clusterOptions = (cachedClusterFilterOptions.isEmpty || needsNodes)
            ? buildClusterFilterOptions()
            : cachedClusterFilterOptions
        let allGroupsResult = (needsNodes || unfilteredNodeGroups.isEmpty)
            ? computeGraphGroups(from: nodes, clusterFilter: "ALL", query: "")
            : (groups: unfilteredNodeGroups, visibleCount: nodes.count)
        let clusterMap = (needsNodes || unfilteredGroupsByClusterId.isEmpty)
            ? buildUnfilteredGroupsByClusterId(from: allGroupsResult.groups, totalCount: allGroupsResult.visibleCount)
            : unfilteredGroupsByClusterId
        let activeGraphResult = fastGraphGroups(
            forClusterFilter: activeFilter,
            query: graphSearchQuery,
            nodes: nodes,
            byClusterMap: clusterMap
        )
        let graphTaskKey = "\(graphSearchQuery)|\(activeFilter)|\(dataset.nodes.count)"

        let holes = needsHoles ? buildIndexedHoles() : indexedHoles
        let holeResult = computeFilteredHoles(from: holes, query: holeSearchQuery)
        let holeTaskKey = holeFilterTaskKey

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            localClusterFilter = activeFilter
            indexedNodes = nodes
            unfilteredNodeGroups = allGroupsResult.groups
            unfilteredGroupsByClusterId = clusterMap
            cachedClusterFilterOptions = clusterOptions
            filteredNodeGroups = activeGraphResult.groups
            filteredVisibleGraphCount = activeGraphResult.visibleCount
            lastAppliedGraphQuery = graphSearchQuery
            lastAppliedGraphTaskKey = graphTaskKey

            indexedHoles = holes
            filteredHoles = holeResult
            lastAppliedHoleQuery = holeSearchQuery
            lastAppliedHoleTaskKey = holeTaskKey
            hasInitializedCache = true
        }
    }

    private func selectClusterFilter(_ newFilter: String) {
        guard localClusterFilter != newFilter else { return }
        let result = fastGraphGroups(forClusterFilter: newFilter, query: graphSearchQuery)
        let nextTaskKey = "\(graphSearchQuery)|\(newFilter)|\(dataset.nodes.count)"

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            localClusterFilter = newFilter
            filteredNodeGroups = result.groups
            filteredVisibleGraphCount = result.visibleCount
            lastAppliedGraphQuery = graphSearchQuery
            lastAppliedGraphTaskKey = nextTaskKey
        }
        switchController.scheduleClusterFilter(newFilter, studio: studio)
    }

    private func applyDebouncedGraphFilter() async {
        let taskKey = graphFilterTaskKey
        guard taskKey != lastAppliedGraphTaskKey else { return }

        let query = graphSearchQuery
        if hasInitializedCache && query != lastAppliedGraphQuery && !query.isEmpty {
            try? await Task.sleep(nanoseconds: 130_000_000)
            guard !Task.isCancelled else { return }
        }

        let needsNodeRebuild = indexedNodes.count != dataset.nodes.count || (cachedClusterFilterOptions.isEmpty && !dataset.nodes.isEmpty)
        let sourceNodes = needsNodeRebuild ? buildIndexedNodes() : indexedNodes
        let clusterOptions = needsNodeRebuild ? buildClusterFilterOptions() : cachedClusterFilterOptions
        let defaultGroups = (needsNodeRebuild || (unfilteredNodeGroups.isEmpty && !sourceNodes.isEmpty))
            ? computeGraphGroups(from: sourceNodes, clusterFilter: "ALL", query: "").groups
            : unfilteredNodeGroups
        let clusterMap = (needsNodeRebuild || unfilteredGroupsByClusterId.isEmpty)
            ? buildUnfilteredGroupsByClusterId(from: defaultGroups, totalCount: sourceNodes.count)
            : unfilteredGroupsByClusterId

        let result = fastGraphGroups(
            forClusterFilter: localClusterFilter,
            query: query,
            nodes: sourceNodes,
            byClusterMap: clusterMap
        )
        guard !Task.isCancelled else { return }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if needsNodeRebuild {
                indexedNodes = sourceNodes
                unfilteredNodeGroups = defaultGroups
                unfilteredGroupsByClusterId = clusterMap
            } else if unfilteredNodeGroups.isEmpty && !defaultGroups.isEmpty {
                unfilteredNodeGroups = defaultGroups
                unfilteredGroupsByClusterId = clusterMap
            }
            if cachedClusterFilterOptions != clusterOptions {
                cachedClusterFilterOptions = clusterOptions
            }
            filteredNodeGroups = result.groups
            filteredVisibleGraphCount = result.visibleCount
            lastAppliedGraphQuery = query
            lastAppliedGraphTaskKey = taskKey
            hasInitializedCache = true
        }
    }

    private func applyDebouncedHoleFilter() async {
        let taskKey = holeFilterTaskKey
        guard taskKey != lastAppliedHoleTaskKey else { return }

        let query = holeSearchQuery
        if hasInitializedCache && query != lastAppliedHoleQuery && !query.isEmpty {
            try? await Task.sleep(nanoseconds: 130_000_000)
            guard !Task.isCancelled else { return }
        }

        let sourceHoles: [IndexedTypedHoleSidebarItem]
        if indexedHoles.count != dataset.typedHoles.count {
            sourceHoles = buildIndexedHoles()
        } else {
            sourceHoles = indexedHoles
        }

        let result = computeFilteredHoles(from: sourceHoles, query: query)
        guard !Task.isCancelled else { return }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if indexedHoles.count != sourceHoles.count {
                indexedHoles = sourceHoles
            }
            filteredHoles = result
            lastAppliedHoleQuery = query
            lastAppliedHoleTaskKey = taskKey
            hasInitializedCache = true
        }
    }

    public var body: some View {
        let isGraphSubmode = store.typeclassSubmode == .graph

        VStack(spacing: 0) {
            // Stationary fixed-height top chrome: never changes vertical height on submode toggle
            // so BOTH keep-alive sidebar `List`s experience 0.0pt frame jump and 0 UICollectionView relayout.
            VStack(alignment: .leading, spacing: 10) {
                TypeclassSidebarSearchBar(
                    text: activeSearchBinding,
                    prompt: isGraphSubmode
                        ? "搜索 Functor、Monad、模块…"
                        : "搜索空洞类型、概念标签…"
                )

                StudioLiquidSegmentedControl(
                    options: TypeclassSubmode.allCases,
                    selection: store.typeclassSubmode,
                    title: \.title,
                    accessibilityId: { "typeclass_submode_\($0.rawValue)" },
                    onSelect: { newMode in
                        guard store.typeclassSubmode != newMode else { return }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            store.typeclassSubmode = newMode
                        }
                    }
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(palette.sidebarBackground)

            // Keep-alive sub-tab ZStack: both `代数图谱` and `Typed Holes` sidebar Lists stay
            // mounted permanently and cross-fade purely on GPU (0.15s .easeOut, zero List teardown!).
            ZStack {
                TypeclassCrossfadeLayer(
                    isActive: isGraphSubmode,
                    duration: 0.15,
                    inactiveScale: 1.0,
                    disableWhenInactive: true
                ) {
                    VStack(spacing: 0) {
                        graphSubheaderStrip
                        HairlineDivider()
                        List {
                            graphDirectorySections(groups: filteredNodeGroups)
                        }
                    }
                }

                TypeclassCrossfadeLayer(
                    isActive: !isGraphSubmode,
                    duration: 0.15,
                    inactiveScale: 1.0,
                    disableWhenInactive: true
                ) {
                    VStack(spacing: 0) {
                        typedHolesSubheaderStrip
                        HairlineDivider()
                        List {
                            typedHolesDirectorySections(items: filteredHoles)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .studioSidebarStyle()
        .onAppear {
            rebuildInitialSidebarCache()
        }
        .onDisappear {
            switchController.cancelAll()
        }
        .task(id: graphFilterTaskKey) {
            await applyDebouncedGraphFilter()
        }
        .task(id: holeFilterTaskKey) {
            await applyDebouncedHoleFilter()
        }
        .onChange(of: studio.selectedClusterFilter) { _, newFilter in
            switchController.cancelClusterFilterIfExternalChange(to: newFilter)
            guard localClusterFilter != newFilter else { return }
            let result = fastGraphGroups(forClusterFilter: newFilter, query: graphSearchQuery)
            let nextTaskKey = "\(graphSearchQuery)|\(newFilter)|\(dataset.nodes.count)"
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                localClusterFilter = newFilter
                filteredNodeGroups = result.groups
                filteredVisibleGraphCount = result.visibleCount
                lastAppliedGraphQuery = graphSearchQuery
                lastAppliedGraphTaskKey = nextTaskKey
            }
        }
    }

    private var graphSubheaderStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text("\(dataset.nodes.count) 个类型类 · \(dataset.edges.count) 条关系")
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("\(filteredVisibleGraphCount) 项")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }

            if !cachedClusterFilterOptions.isEmpty {
                StudioLiquidFilterChipBar(
                    items: cachedClusterFilterOptions,
                    selection: localClusterFilter,
                    title: \.title,
                    badgeCount: \.count,
                    icon: nil,
                    accessibilityId: { "typeclass_cluster_chip_\($0.id)" },
                    onSelect: { option in
                        selectClusterFilter(option.id)
                    }
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .background(palette.sidebarBackground)
    }

    private var typedHolesSubheaderStrip: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Hindley-Milner 类型推导")
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            Spacer(minLength: 4)

            let total = dataset.typedHoles.count
            let visible = filteredHoles.count
            Text(visible == total ? "\(total) 题" : "\(visible) / \(total) 题")
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .background(palette.sidebarBackground)
    }

    @ViewBuilder
    private func graphDirectorySections(groups: [TypeclassSidebarGroup]) -> some View {
        let fallbackNodeId = defaultNodeId

        if dataset.nodes.isEmpty {
            Section {
                StudioSidebarEmptyState(
                    systemImage: "point.3.connected.trianglepath.dotted",
                    title: "正在载入代数图谱",
                    message: "核心类型类层级数据即将就绪。",
                    resetLabel: nil,
                    onReset: nil
                )
            }
        } else if groups.isEmpty {
            Section {
                StudioSidebarEmptyState(
                    systemImage: "magnifyingglass",
                    title: "未找到匹配的类型类",
                    message: "请尝试清空关键词或切换回“全部”分类。"
                ) {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        graphSearchQuery = ""
                        localClusterFilter = "ALL"
                        studio.selectedClusterFilter = "ALL"
                        filteredNodeGroups = unfilteredNodeGroups
                        filteredVisibleGraphCount = indexedNodes.count
                        lastAppliedGraphQuery = ""
                        lastAppliedGraphTaskKey = "|ALL|\(dataset.nodes.count)"
                    }
                }
            }
        } else {
            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { entry in
                        TypeclassGraphSidebarRow(
                            node: entry.node,
                            compactModule: entry.compactModule,
                            defaultNodeId: fallbackNodeId,
                            studio: studio
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(group.cluster.labelZh, countText: "\(group.items.count)")
                }
            }
        }
    }

    @ViewBuilder
    private func typedHolesDirectorySections(items: [IndexedTypedHoleSidebarItem]) -> some View {
        let fallbackHoleId = defaultHoleId

        if dataset.typedHoles.isEmpty {
            Section {
                StudioSidebarEmptyState(
                    systemImage: "questionmark.square.dashed",
                    title: "暂无 Typed Holes 练习",
                    message: "类型推导数据集尚未加载。",
                    resetLabel: nil,
                    onReset: nil
                )
            }
        } else if items.isEmpty {
            Section {
                StudioSidebarEmptyState(
                    systemImage: "questionmark.square.dashed",
                    title: "没有匹配的推导题",
                    message: "请尝试清空搜索词以查看全部题目。"
                ) {
                    holeSearchQuery = ""
                }
            }
        } else {
            Section {
                ForEach(items) { entry in
                    TypedHoleSidebarRow(
                        item: entry,
                        defaultHoleId: fallbackHoleId
                    )
                }
            } header: {
                StudioSidebarSectionHeader("Hindley-Milner 推导题", countText: "\(items.count)")
            }
        }
    }

    /// Strips redundant ` / Prelude` and trailing package parentheticals (e.g. `(mtl)`, `(transformers)`)
    /// so every Haskell module path fits cleanly in the iPad sidebar without mid-token `...` truncation.
    private static func compactModuleDisplay(for rawModule: String) -> String {
        var result = rawModule.trimmingCharacters(in: .whitespacesAndNewlines)
        if let slashRange = result.range(of: " / ") {
            result = String(result[..<slashRange.lowerBound])
        }
        if let parenRange = result.range(of: " ("), result.hasSuffix(")") {
            result = String(result[..<parenRange.lowerBound])
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Trims redundant trailing "空洞" suffix inside the Typed Holes list so concise 1-line titles
    /// remain completely readable without ellipsis across all 20 challenges and font scales.
    private static func compactHoleSidebarTitle(for rawTitle: String) -> String {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("空洞") && trimmed.count > 4 {
            return String(trimmed.dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    /// Normalizes whitespace around the inferred hole type for crisp zero-truncation monospaced display.
    private static func compactHoleSignature(for rawType: String) -> String {
        let collapsed = rawType
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return "_ :: \(collapsed)"
    }
}

// MARK: - Zero-Truncation Isolated Sidebar Rows (`TypeclassGraphSidebarRow` & `TypedHoleSidebarRow`)

private struct TypeclassGraphSidebarRow: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let node: TypeclassNode
    let compactModule: String
    let defaultNodeId: String?
    let studio: TypeclassStudioCoordinator

    var body: some View {
        let currentSelectedId = store.selectedTypeclassId ?? defaultNodeId
        let isSelected = currentSelectedId == node.id
        let relationLabel: String? = {
            guard let currentSelectedId, node.id != currentSelectedId else { return nil }
            if repository.typeclassAncestors(for: currentSelectedId).contains(node.id) { return "超类" }
            if repository.typeclassDescendants(for: currentSelectedId).contains(node.id) { return "子类" }
            if repository.typeclassCompanions(for: currentSelectedId).contains(node.id) { return "关联" }
            return nil
        }()

        Button {
            StudioHaptics.selection()
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.selectedTypeclassId = node.id
            }
            studio.requestFocus(on: node.id, in: repository)
        } label: {
            HStack(alignment: .center, spacing: 9) {
                RoundedRectangle(cornerRadius: 1.25, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent
                            : (relationLabel != nil ? palette.secondaryInk.opacity(0.60) : palette.structuralRule.opacity(0.65))
                    )
                    .frame(width: isSelected ? 3.0 : 2.0, height: max(14, round(14 * fontScale.scaleMultiplier)))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(node.id)
                            .font(EditorialFonts.scaledCode(
                                13.5,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ))
                            .foregroundStyle(isSelected ? palette.accent : palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.80)
                            .allowsTightening(true)
                            .layoutPriority(2)

                        Spacer(minLength: 4)

                        if let relationLabel {
                            Text(relationLabel)
                                .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.linen))
                                .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                        } else {
                            Text(node.kindShort)
                                .font(EditorialFonts.scaledCode(10.5, weight: .regular, scale: fontScale))
                                .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                                .allowsTightening(true)
                                .layoutPriority(1)
                        }
                    }

                    Text(compactModule)
                        .font(EditorialFonts.scaledCode(10.5, weight: .regular, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.74)
                        .allowsTightening(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 9)
            .padding(.trailing, 8)
            .padding(.vertical, 7.5)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(alignment: .leading) {
                if isSelected {
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: 2.5, height: 18)
                        .padding(.leading, 2.5)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("\(node.id)，模块 \(node.module)，种类 \(node.kindShort)\(relationLabel.map { "，\($0)" } ?? "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct TypedHoleSidebarRow: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let item: IndexedTypedHoleSidebarItem
    let defaultHoleId: String?

    var body: some View {
        let isSelected = (store.selectedTypedHoleId ?? defaultHoleId) == item.holeId
        let isSolved = store.solvedTypedHoleIds.contains(item.holeId)

        Button {
            guard !isSelected else { return }
            StudioHaptics.selection()
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.selectedTypedHoleId = item.holeId
            }
        } label: {
            HStack(alignment: .center, spacing: 8) {
                StudioSidebarIndexBadge(
                    item.indexText,
                    isSelected: isSelected,
                    isCompleted: isSolved
                )

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(item.displayTitle)
                        .font(EditorialFonts.scaled(
                            13.5,
                            weight: EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: isSelected ? .semibold : .medium,
                                bold: .bold
                            ),
                            scale: fontScale
                        ))
                        .foregroundStyle(isSelected ? palette.accent : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .allowsTightening(true)

                    Text(item.compactSignature)
                        .font(EditorialFonts.scaledCode(11.0, weight: .regular, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                        .lineLimit(item.allowsTwoLineSignature ? 2 : 1)
                        .minimumScaleFactor(item.allowsTwoLineSignature ? 0.82 : 0.70)
                        .allowsTightening(true)
                        .fixedSize(horizontal: false, vertical: item.allowsTwoLineSignature)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isSolved {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accent : palette.verified)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, 9)
            .padding(.trailing, 8)
            .padding(.vertical, 7.5)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(alignment: .leading) {
                if isSelected {
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: 2.5, height: 18)
                        .padding(.leading, 2.5)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("第 \(item.indexText) 题，\(item.fullTitle)\(isSolved ? "，已完成推导" : "")，推断类型 \(item.compactSignature)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Isolated 120fps Zoom Readout Leaf

private struct TypeclassZoomPercentReadout: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let hud: TypeclassCameraHUDState

    var body: some View {
        Text("\(hud.zoomPercent)%")
            .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
            .foregroundStyle(palette.secondaryInk)
            .contentTransition(.numericText())
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: hud.zoomPercent
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 38)
            .accessibilityLabel("当前缩放比例 \(hud.zoomPercent)%")
    }
}

// MARK: - Full-Bleed Spatial Graph Studio & Zero-Lag Typed Holes Detail (`TypeclassDetailView`)

/// Full-bleed iPadOS spatial studio for the Typeclassopedia Algebraic Graph & Typed Holes Workbench:
/// - Clean architectural world-space infinite drafting dot grid over RootShellView's shared studio canvas (ZERO circular rings).
/// - Apple Freeform / Maps-grade 1:1 pixel-locked pan, two-finger focal-point pinch zoom & damped inertial deceleration.
/// - Keep-alive graph host + pre-warmed keep-alive Typed Holes host so switching holes NEVER re-evaluates
///   the hidden Canvas and switching `代数图谱 <-> Typed Holes` cross-fades cleanly on GPU (0.16s `.easeOut`)
///   with zero teardown/rebuild hitch.
/// - Weighted spring specimen card / spatial sheet & `EditorialFluidDisclosure` GHC diagnostics with full `\.studioFontScale` scaling.
public struct TypeclassDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    // Keep-alive sub-tab mount flags: both `TypeclassGraphStageHost` (24-node algebra graph) and
    // `TypedHolesWorkbenchView` (20 Typed Holes) remain cleanly alive inside a single ZStack.
    // `TypedHolesWorkbenchView` quietly pre-warms ~450ms after Typeclass activates so even the
    // very FIRST tap to `Typed Holes` glides at 120fps with zero mount hitch and zero Lottie flash.
    @State private var hasMountedGraph: Bool = false
    @State private var hasMountedHoles: Bool = false
    @State private var hasPrewarmedGecko: Bool = false
    @State private var stageWidth: CGFloat = 900

    public init() {}

    public var body: some View {
        let isGraphActive = store.typeclassSubmode == .graph
        let isHolesActive = store.typeclassSubmode == .typedHoles
        let shouldMountGraph = hasMountedGraph || isGraphActive
        let shouldMountHoles = hasMountedHoles || isHolesActive

        ZStack {
            if shouldMountGraph {
                TypeclassCrossfadeLayer(
                    isActive: isGraphActive,
                    duration: 0.16,
                    inactiveScale: 0.992,
                    animateInitialAppear: hasMountedHoles && isGraphActive
                ) {
                    TypeclassGraphStageHost(
                        stageWidth: stageWidth,
                        isGraphActive: isGraphActive
                    )
                }
            }

            if shouldMountHoles {
                TypeclassCrossfadeLayer(
                    isActive: isHolesActive,
                    duration: 0.16,
                    inactiveScale: 0.992,
                    animateInitialAppear: hasMountedGraph && isHolesActive
                ) {
                    TypeclassHolesWorkspaceHost(
                        stageWidth: stageWidth,
                        isHolesActive: isHolesActive
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            TypeclassDetailPrewarmObserver(
                isHolesActive: isHolesActive,
                hasMountedGraph: hasMountedGraph,
                hasMountedHoles: hasMountedHoles,
                onMountGraph: {
                    guard !hasMountedGraph else { return }
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        hasMountedGraph = true
                    }
                },
                onMountHoles: {
                    guard !hasMountedHoles else { return }
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        hasMountedHoles = true
                    }
                }
            )
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            let w = proxy.size.width
            guard w.isFinite, w > 0 else { return 900 }
            return (w / 16.0).rounded() * 16.0
        } action: { nextWidth in
            if abs(stageWidth - nextWidth) >= 16 {
                stageWidth = nextWidth
            }
        }
        .toolbar {
            TypeclassDetailToolbarContent()
        }
        .onAppear {
            syncInitialSelections()
            if store.debugOpenTypeclassSheet && store.typeclassSubmode != .graph {
                store.typeclassSubmode = .graph
            }
            recordMountedSubmode(store.typeclassSubmode)
            let dataset = repository.typeclassGraph
            if !hasPrewarmedGecko && !dataset.nodes.isEmpty {
                hasPrewarmedGecko = true
                Task.detached(priority: .utility) {
                    GeckoTypeSignatureParser.prewarm(dataset: dataset)
                }
            }
        }
        .onChange(of: store.typeclassSubmode) { _, newMode in
            recordMountedSubmode(newMode)
        }
    }

    private func recordMountedSubmode(_ mode: TypeclassSubmode) {
        switch mode {
        case .graph:
            if !hasMountedGraph {
                hasMountedGraph = true
            }
        case .typedHoles:
            if !hasMountedHoles {
                hasMountedHoles = true
            }
        }
    }

    private func syncInitialSelections() {
        let dataset = repository.typeclassGraph
        let needsTC = store.selectedTypeclassId == nil
        let needsHole = store.selectedTypedHoleId == nil
        guard needsTC || needsHole else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if needsTC {
                store.selectedTypeclassId = repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
            }
            if needsHole {
                store.selectedTypedHoleId = dataset.typedHoles.first?.id
            }
        }
    }
}

/// Isolated `ToolbarContent` leaf so `TypeclassDetailView.body` never re-evaluates when `store.activeMode` changes.
private struct TypeclassDetailToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store

    var body: some ToolbarContent {
        if store.activeMode == .typeclass && store.typeclassSubmode == .typedHoles {
            ToolbarItem(placement: .topBarTrailing) {
                TypedHoleRelatedToolbarButton()
            }
        }
    }
}

/// Narrowly-scoped toolbar button leaf so switching between the 20 Typed Holes never invalidates `TypeclassDetailView.body`.
private struct TypedHoleRelatedToolbarButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    @State private var studio = TypeclassStudioCoordinator.shared

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId, let matched = repository.typedHole(id: id) {
            return matched
        }
        return repository.typeclassGraph.typedHoles.first
    }

    var body: some View {
        if let hole = activeHole,
           let relatedTC = hole.relatedTypeclass,
           repository.typeclassNode(id: relatedTC) != nil {
            Button {
                StudioHaptics.selection()
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    store.selectedTypeclassId = relatedTC
                    store.typeclassSubmode = .graph
                }
                studio.requestFocus(on: relatedTC, in: repository)
            } label: {
                Label("查看 \(relatedTC)", systemImage: "point.3.connected.trianglepath.dotted")
            }
            .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
        }
    }
}

/// Isolated keep-alive host for the 120fps Spatial Graph Canvas, floating specimen dock, and monograph sheet.
/// Never re-evaluates while the learner switches between Typed Holes.
private struct TypeclassGraphStageHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.legibilityWeight) private var legibilityWeight

    let stageWidth: CGFloat
    let isGraphActive: Bool

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var cameraHUD = TypeclassCameraHUDState()

    private static let sheetMediumDetent: PresentationDetent = .fraction(0.64)

    // Full-bleed graph camera & spatial sheet state
    @State private var showConceptualEdges: Bool = true
    @State private var cameraRequest: GraphCameraRequest? = nil
    @State private var pendingFocusNodeId: String? = nil
    @State private var lastHandledFocusToken: Int = 0
    @State private var presentedSheet: TypeclassSheetDestination? = nil
    @State private var sheetDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent
    @State private var asyncLayoutByKey: [String: PrecomputedTypeclassLayout] = [:]

    // Zero-latency single-tap selection + double-tap sheet open tracking
    @State private var lastTappedNodeId: String? = nil
    @State private var lastNodeTapTime: Date = .distantPast

    // Discrete SF Symbol micro-bounce tokens for HUD controls
    @State private var zoomOutBounceCount: Int = 0
    @State private var zoomInBounceCount: Int = 0
    @State private var focusBounceCount: Int = 0
    @State private var fitBounceCount: Int = 0

    // MARK: - O(1) Derived Lookups (Zero Main-Thread Layout or DFS)

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var layoutCacheKey: String {
        TypeclassLayoutCache.shared.cacheKey(
            clusterFilter: studio.selectedClusterFilter,
            nodeCount: dataset.nodes.count,
            edgeCount: dataset.edges.count
        )
    }

    /// Strictly non-blocking O(1) lookup backed by process-wide `TypeclassLayoutCache.shared` (~0.05ms warm hit).
    /// NEVER computes `TypeclassLayoutEngine.compute` synchronously on `@MainActor` inside `body`!
    private var resolvedLayout: PrecomputedTypeclassLayout? {
        if let hit = TypeclassLayoutCache.shared.cachedLayout(
            forClusterFilter: studio.selectedClusterFilter,
            nodeCount: dataset.nodes.count,
            edgeCount: dataset.edges.count
        ) {
            return hit
        }
        return asyncLayoutByKey[layoutCacheKey]
    }

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? dataset.nodes.first
    }

    private var activeAncestors: Set<String> {
        guard let id = selectedNode?.id else { return [] }
        return repository.typeclassAncestors(for: id)
    }

    private var activeDescendants: Set<String> {
        guard let id = selectedNode?.id else { return [] }
        return repository.typeclassDescendants(for: id)
    }

    private var activeCompanions: Set<String> {
        guard let id = selectedNode?.id else { return [] }
        return repository.typeclassCompanions(for: id)
    }

    var body: some View {
        graphStudioStage(isGraphActive: isGraphActive)
            .background {
                if presentedSheet != nil {
                    WorkspaceActiveModeGuard(owningMode: .typeclass) {
                        presentedSheet = nil
                    }
                }
            }
            .sheet(item: $presentedSheet) { _ in
                TypeclassSpecimenSheetView(
                    node: selectedNode,
                    dataset: dataset,
                    repository: repository,
                    orderedAncestors: orderedAncestors(for: selectedNode),
                    activeDescendantsCount: activeDescendants.count,
                    onSelectRelatedNode: { targetId in
                        selectNode(targetId, focusOnCanvas: true)
                    },
                    onOpenChapter: { chapterId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToChapter(chapterId)
                    },
                    onOpenHackage: { query in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToHackage(query: query)
                    },
                    onOpenPattern: { patternId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToPattern(patternId)
                    },
                    onOpenTypedHole: { holeId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToTypedHole(holeId)
                    }
                )
                .environment(\.editorialPalette, palette)
                .environment(\.studioFontScale, fontScale)
                .preferredColorScheme(palette.theme.preferredColorScheme)
                .presentationDetents([Self.sheetMediumDetent, .large], selection: $sheetDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: Self.sheetMediumDetent))
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(24)
                .presentationBackground(palette.folio)
            }
            .onAppear {
                consumeDebugSheetFlagIfNeeded()
                consumeFocusRequestIfNeeded()
            }
            .onChange(of: store.debugOpenTypeclassSheet) { _, shouldOpen in
                if shouldOpen {
                    consumeDebugSheetFlagIfNeeded()
                }
            }
            .onChange(of: isGraphActive) { _, active in
                if !active && presentedSheet != nil {
                    presentedSheet = nil
                }
            }
            .task(id: layoutCacheKey) {
                let currentDataset = dataset
                guard !currentDataset.nodes.isEmpty else { return }
                let filter = studio.selectedClusterFilter
                let key = layoutCacheKey

                if let hit = TypeclassLayoutCache.shared.cachedLayout(
                    forClusterFilter: filter,
                    nodeCount: currentDataset.nodes.count,
                    edgeCount: currentDataset.edges.count
                ) {
                    if asyncLayoutByKey[key] == nil {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            asyncLayoutByKey[key] = hit
                        }
                    }
                    return
                }

                // Cold miss: compute DAG layout strictly off-main-thread without blocking `@MainActor`
                let isVisible = store.activeMode == .typeclass && isGraphActive
                let computed = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
                    TypeclassLayoutCache.shared.layout(for: currentDataset, clusterFilter: filter)
                }.value
                guard !Task.isCancelled else { return }

                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    asyncLayoutByKey[key] = computed
                }
            }
            .onChange(of: resolvedLayout?.layoutKey) { _, _ in
                guard let layout = resolvedLayout else { return }
                if let pendingId = pendingFocusNodeId, layout.nodesById[pendingId] != nil {
                    pendingFocusNodeId = nil
                    cameraRequest = .focusNode(pendingId)
                } else {
                    cameraRequest = .fitToScreen
                }
            }
            .onChange(of: studio.focusRequestToken) { _, _ in
                consumeFocusRequestIfNeeded()
            }
            .onChange(of: store.selectedTypeclassId) { _, newId in
                guard let newId, isGraphActive else { return }
                if studio.selectedClusterFilter != "ALL",
                   let node = repository.typeclassNode(id: newId),
                   node.cluster != studio.selectedClusterFilter {
                    pendingFocusNodeId = newId
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        studio.selectedClusterFilter = "ALL"
                    }
                }
            }
    }

    // MARK: - Full-Bleed Architectural Graph Stage

    @ViewBuilder
    private func graphStudioStage(isGraphActive: Bool) -> some View {
        if dataset.nodes.isEmpty {
            ContentUnavailableView(
                "正在载入 Typeclassopedia 代数图谱",
                systemImage: "point.3.connected.trianglepath.dotted",
                description: Text("核心类型类节点与超类关系即将就绪。")
            )
        } else if let layout = resolvedLayout {
            let isSheetOpen = presentedSheet != nil

            ZStack {
                TypeclassGraphStageView(
                    layout: layout,
                    selectedNodeId: selectedNode?.id,
                    ancestors: activeAncestors,
                    descendants: activeDescendants,
                    companions: activeCompanions,
                    showConceptualEdges: showConceptualEdges,
                    isDetailSheetOpen: isSheetOpen,
                    isGraphActive: isGraphActive,
                    cameraHUD: cameraHUD,
                    cameraRequest: $cameraRequest,
                    onTapNode: { nodeId in
                        handleNodeTap(nodeId)
                    }
                )
                .ignoresSafeArea(edges: .bottom)

                // Floating Spatial Specimen Card + Camera Control Pill (smooth weighted spring hide/reveal with sheet)
                VStack {
                    Spacer(minLength: 0)
                    floatingBottomDock(isSheetOpen: isSheetOpen)
                }
                .opacity(isSheetOpen ? 0 : 1)
                .offset(y: reduceMotion ? 0 : (isSheetOpen ? 22 : 0))
                .scaleEffect(reduceMotion ? 1.0 : (isSheetOpen ? 0.96 : 1.0), anchor: .bottom)
                .allowsHitTesting(!isSheetOpen)
                .accessibilityHidden(isSheetOpen)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                    value: isSheetOpen
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // Cold layout computing off-main-thread (< 8ms); zero main-thread block on early cold tap
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Floating Spatial Specimen Dock + Camera Pill (Single-Tier Width Routing — Zero Multi-Glass Cloning)

    @ViewBuilder
    private func floatingBottomDock(isSheetOpen: Bool) -> some View {
        let wideCardMax: CGFloat = fontScale == .large ? 464 : 420
        let medCardMax: CGFloat = fontScale == .large ? 412 : 380
        let availableWidth = max(stageWidth - 32, 240)

        let dockContent = Group {
            if availableWidth >= 780 {
                // 1. Wide (Full-bleed portrait >= 812pt & Landscape): Specimen Card leading + full-label Camera Pill trailing
                HStack(alignment: .bottom, spacing: 10) {
                    if let node = selectedNode {
                        floatingSpecimenCard(for: node, compact: false, isSheetOpen: isSheetOpen)
                            .frame(minWidth: 356, idealWidth: wideCardMax - 16, maxWidth: wideCardMax, alignment: .leading)
                    }
                    Spacer(minLength: 6)
                    floatingCameraControlPill(compactLabels: false, iconOnlyConceptual: false)
                }
            } else if availableWidth >= 650 {
                // 2. Medium (~682pt...811pt): Compact Specimen Card leading + icon-led Camera Pill trailing
                HStack(alignment: .bottom, spacing: 8) {
                    if let node = selectedNode {
                        floatingSpecimenCard(for: node, compact: true, isSheetOpen: isSheetOpen)
                            .frame(minWidth: 304, idealWidth: medCardMax - 18, maxWidth: medCardMax, alignment: .leading)
                    }
                    Spacer(minLength: 6)
                    floatingCameraControlPill(compactLabels: true, iconOnlyConceptual: false)
                }
            } else if availableWidth >= 390 {
                // 3. Narrow Split / Sidebar Open (~422pt...681pt): Clean vertical stack with 12pt glass-halo clearance
                VStack(alignment: .trailing, spacing: 12) {
                    if let node = selectedNode {
                        floatingSpecimenCard(for: node, compact: false, isSheetOpen: isSheetOpen)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    floatingCameraControlPill(compactLabels: false, iconOnlyConceptual: false)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                // 4. Compact Slide Over (< 422pt): Compact Specimen Card + compact icon-only Camera Pill with 12pt clearance
                VStack(alignment: .trailing, spacing: 12) {
                    if let node = selectedNode {
                        floatingSpecimenCard(for: node, compact: true, isSheetOpen: isSheetOpen)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    floatingCameraControlPill(compactLabels: true, iconOnlyConceptual: true)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)

        if #available(iOS 26.0, *), !reduceTransparency {
            GlassEffectContainer(spacing: 16) {
                dockContent
            }
        } else {
            dockContent
        }
    }

    private func specimenLineageReadout(for node: TypeclassNode) -> String {
        let anc = activeAncestors.count
        let desc = activeDescendants.count
        if anc > 0 || desc > 0 {
            return "超类 \(anc) · 子类 \(desc)"
        }
        let comp = activeCompanions.count
        if comp > 0 {
            return "关联 \(comp) · \(node.laws.count) 定律"
        }
        return "\(node.laws.count) 条定律"
    }

    /// Crisp 1-line summary tailored for the bottom-left floating specimen dock so text never
    /// clips mid-parenthesis (e.g., `通过 (...`); the full intuition prose remains inside the sheet.
    private static func conciseSpecimenSummary(for node: TypeclassNode) -> String {
        switch node.id {
        case "Eq": return "定义值之间的等价关系 · (==) 与 (/=)"
        case "Ord": return "在等价之上建立全序 · 排序与有序集合"
        case "Show": return "将值序列化为合法 Haskell 表达式"
        case "Semigroup": return "满足结合律的二元合并操作 (<>)"
        case "Monoid": return "带单位元 mempty 的可结合二元合并"
        case "Functor": return "不破坏结构，在上下文中映射纯函数"
        case "Applicative": return "将多元纯函数提升到独立上下文组合"
        case "Alternative": return "Applicative 维度上的 Monoid · (<|>)"
        case "Monad": return "支持“值依赖控制流”的顺序计算抽象"
        case "MonadFail": return "do 块可失败模式匹配的安全收尾协议"
        case "MonadPlus": return "兼具顺序依赖与选择/失败分支的抽象"
        case "MonadTrans": return "Monad 变换器的统一提升接口 · lift"
        case "MonadIO": return "将底层 IO 动作直接嵌入 Monad 栈"
        case "MonadReader": return "以约束声明只读环境依赖与局部覆写"
        case "MonadState": return "纯函数式可组合的状态读写接口"
        case "MonadWriter": return "沿计算流只追加累积 Monoid 日志"
        case "MonadError": return "把可预期业务错误显式编码进类型"
        case "Contravariant": return "预处理输入以适配消费者的逆变函子"
        case "Bifunctor": return "双类型参数的协变函子 · bimap"
        case "Foldable": return "可逐元素压扁为单一汇总值的容器"
        case "Traversable": return "保持形状并带效应遍历翻转上下文"
        case "Category": return "推广恒等态射 id 与复合 (.) 的抽象"
        case "Arrow": return "可分叉、可并行分轨的静态数据流管道"
        case "Profunctor": return "带逆变输入与协变输出的转换器抽象"
        default:
            let raw = node.intuition.trimmingCharacters(in: .whitespacesAndNewlines)
            for separator in ["：", "；", "。"] {
                if let range = raw.range(of: separator) {
                    let prefix = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if prefix.count >= 6 {
                        return prefix
                    }
                }
            }
            return raw
        }
    }

    private func floatingSpecimenCard(
        for node: TypeclassNode,
        compact: Bool,
        isSheetOpen: Bool
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let lineageText = specimenLineageReadout(for: node)
        let summaryText = Self.conciseSpecimenSummary(for: node)

        let cardBody = HStack(alignment: .center, spacing: compact ? 10 : 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 7) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(palette.accent)
                        .frame(width: 3, height: 14)
                        .accessibilityHidden(true)

                    Text(node.id)
                        .font(EditorialFonts.scaledCode(compact ? 15.5 : 16.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .layoutPriority(2)

                    Text(node.kindShort)
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.80)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule()
                                .fill(palette.linen)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .layoutPriority(1)

                    if !compact {
                        Text(lineageText)
                            .font(EditorialFonts.scaled(12, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                            .contentTransition(.numericText())
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                                value: lineageText
                            )
                            .lineLimit(1)
                            .minimumScaleFactor(0.80)
                    }
                }

                EditorialInlineText(
                    summaryText,
                    font: EditorialFonts.scaledFootnote(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 12,
                    lineSpacing: 1,
                    lineLimit: 1,
                    showCodeBackground: false
                )
                .minimumScaleFactor(0.88)
                .allowsTightening(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Weighted Spring Primary Capsule Action (>= 44pt tap target) opening the Spatial Detail Sheet
            Button {
                openDetailSheet()
            } label: {
                HStack(spacing: 4) {
                    Text("定律与定义")
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Image(systemName: "chevron.up")
                        .font(.system(size: max(10, round(10 * fontScale.scaleMultiplier)), weight: .bold))
                        .rotationEffect(.degrees(isSheetOpen ? 180 : 0))
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                            value: isSheetOpen
                        )
                        .accessibilityHidden(true)
                }
                .foregroundStyle(palette.accentForeground)
                .padding(.horizontal, compact ? 12 : 14)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(
                    Capsule()
                        .fill(palette.accent)
                )
                .contentShape(Capsule())
            }
            .buttonStyle(ConstellationWeightedButtonStyle())
            .hoverEffect(.highlight)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("查看 \(node.id) 的定律与定义")
            .accessibilityHint("打开悬浮详情抽屉，查看超类关系、最小完整定义、代数定律与经典实例")
        }
        .padding(.horizontal, compact ? 12 : 14)
        .padding(.vertical, 10)

        return Group {
            if reduceTransparency {
                cardBody
                    .background(palette.elevatedSurface, in: shape)
                    .overlay(
                        shape
                            .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                    )
            } else if #available(iOS 26.0, *) {
                cardBody
                    .glassEffect(.regular, in: shape)
            } else {
                cardBody
                    .background(.regularMaterial, in: shape)
                    .overlay(
                        shape
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func floatingCameraControlPill(
        compactLabels: Bool,
        iconOnlyConceptual: Bool
    ) -> some View {
        let controlLabelFont = EditorialFonts.scaled(12, weight: .medium, scale: fontScale)
        let activeLabelFont = EditorialFonts.scaled(12, weight: .semibold, scale: fontScale)

        let controlsRow = HStack(spacing: 1) {
            // Conceptual edges toggle (>= 44x44pt hit target) — calm architectural monochrome
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    showConceptualEdges.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "link")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(showConceptualEdges ? palette.ink : palette.mutedInk)
                        .symbolEffect(.bounce, value: showConceptualEdges)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)

                    if !iconOnlyConceptual {
                        Text("概念边")
                            .font(showConceptualEdges ? activeLabelFont : controlLabelFont)
                            .foregroundStyle(showConceptualEdges ? palette.ink : palette.mutedInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(
                    Capsule()
                        .fill(showConceptualEdges ? palette.linen : Color.clear)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(showConceptualEdges ? palette.hairline : Color.clear, lineWidth: 0.5)
                )
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: showConceptualEdges
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(ConstellationTactileButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel(showConceptualEdges ? "隐藏概念关联连线" : "显示概念关联连线")
            .accessibilityAddTraits(showConceptualEdges ? .isSelected : [])

            hudDivider

            // Zoom out (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                zoomOutBounceCount &+= 1
                cameraRequest = .zoomBy(-0.2)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .symbolEffect(.bounce, value: zoomOutBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ConstellationTactileButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel("缩小图谱")

            // Isolated 120fps zoom percentage readout leaf
            TypeclassZoomPercentReadout(hud: cameraHUD)

            // Zoom in (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                zoomInBounceCount &+= 1
                cameraRequest = .zoomBy(0.2)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .symbolEffect(.bounce, value: zoomInBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ConstellationTactileButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel("放大图谱")

            hudDivider

            // Focus selected node (>= 44x44pt hit target)
            if let node = selectedNode, resolvedLayout?.nodesById[node.id] != nil {
                Button {
                    StudioHaptics.selection()
                    focusBounceCount &+= 1
                    cameraRequest = .focusNode(node.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "scope")
                            .font(.caption.weight(.semibold))
                            .symbolEffect(.bounce, value: focusBounceCount)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(!compactLabels)
                        if !compactLabels {
                            Text("聚焦")
                                .font(controlLabelFont)
                                .lineLimit(1)
                                .minimumScaleFactor(0.86)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, compactLabels ? 0 : 8)
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Capsule())
                }
                .buttonStyle(ConstellationTactileButtonStyle())
                .hoverEffect(.highlight)
                .accessibilityLabel("将视图聚焦到 \(node.id)")
            }

            // Fit panorama (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                fitBounceCount &+= 1
                cameraRequest = .fitToScreen
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .symbolEffect(.bounce, value: fitBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(!compactLabels)
                    if !compactLabels {
                        Text("全景")
                            .font(controlLabelFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, compactLabels ? 0 : 8)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(ConstellationTactileButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel("缩放图谱以完整显示全景")
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .fixedSize(horizontal: true, vertical: false)

        return Group {
            if reduceTransparency {
                controlsRow
                    .background(palette.elevatedSurface, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                    )
            } else if #available(iOS 26.0, *) {
                controlsRow
                    .glassEffect(.regular, in: Capsule())
            } else {
                controlsRow
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var hudDivider: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(width: 1, height: 18)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }

    // MARK: - Actions & Helpers

    private func consumeFocusRequestIfNeeded() {
        guard studio.focusRequestToken != lastHandledFocusToken,
              let targetId = studio.focusRequestNodeId else { return }
        lastHandledFocusToken = studio.focusRequestToken
        if store.typeclassSubmode != .graph {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.typeclassSubmode = .graph
            }
        }
        if resolvedLayout?.nodesById[targetId] != nil {
            cameraRequest = .focusNode(targetId)
        } else {
            pendingFocusNodeId = targetId
        }
    }

    private func consumeDebugSheetFlagIfNeeded() {
        guard store.debugOpenTypeclassSheet else { return }
        store.debugOpenTypeclassSheet = false
        if store.typeclassSubmode != .graph {
            store.typeclassSubmode = .graph
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            openDetailSheet(initialDetent: .large)
        }
    }

    private func openDetailSheet(initialDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent) {
        dismissStudioKeyboard()
        StudioHaptics.tap()
        sheetDetent = initialDetent
        if reduceMotion {
            presentedSheet = .specimen
        } else {
            withAnimation(EditorialMotion.disclosure) {
                presentedSheet = .specimen
            }
        }
    }

    /// O(1) lookup for transitive superclass ancestors in canonical root-to-parent topological order.
    private func orderedAncestors(for node: TypeclassNode?) -> [String] {
        guard let node else { return [] }
        return repository.typeclassOrderedAncestors(for: node.id)
    }

    private func handleNodeTap(_ nodeId: String) {
        let now = Date()
        let isDoubleTap = (lastTappedNodeId == nodeId) && (now.timeIntervalSince(lastNodeTapTime) <= 0.42)
        lastTappedNodeId = nodeId
        lastNodeTapTime = now

        selectNode(nodeId, focusOnCanvas: false)
        if isDoubleTap {
            openDetailSheet()
        }
    }

    private func selectNode(_ id: String, focusOnCanvas: Bool) {
        guard let node = repository.typeclassNode(id: id) else { return }
        if store.selectedTypeclassId != id {
            StudioHaptics.selection()
        }
        let needsFilterReset = studio.selectedClusterFilter != "ALL" && node.cluster != studio.selectedClusterFilter
        if needsFilterReset {
            if focusOnCanvas {
                pendingFocusNodeId = id
            }
        }

        // Commit selection in a non-animated transaction so sidebar rows and specimen dock update
        // crisply on Frame 1 while `TypeclassGraphStageView` drives smooth 120fps GPU lineage reveal.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if needsFilterReset {
                studio.selectedClusterFilter = "ALL"
            }
            store.selectedTypeclassId = id
        }

        if focusOnCanvas && !needsFilterReset {
            cameraRequest = .focusNode(id)
        }
    }
}

/// Isolated host for the Typed Holes Workbench.
/// Consumes strictly non-blocking `cachedPreparedTypedHole` lookups so cold entries render
/// `EditorialLottieLoadingView` on Frame 1 while all 20 holes prewarm asynchronously off-main-thread.
private struct TypeclassHolesWorkspaceHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let stageWidth: CGFloat
    let isHolesActive: Bool

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var lastRenderedPreparedHole: PreparedTypedHole? = nil

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId, let matched = repository.typedHole(id: id) {
            return matched
        }
        return dataset.typedHoles.first
    }

    private var activePreparedHole: PreparedTypedHole? {
        guard let hole = activeHole else { return nil }
        if let cached = repository.cachedPreparedTypedHole(
            id: hole.id,
            isHighContrast: palette.isHighContrast,
            fontScale: fontScale
        ) {
            return cached
        }
        if let fallback = lastRenderedPreparedHole, fallback.id == hole.id {
            return fallback
        }
        return nil
    }

    var body: some View {
        let hole = activeHole
        let prepared = activePreparedHole
        let selectedCandidateId = hole.flatMap { store.selectedTypedHoleCandidateById[$0.id] }

        TypedHolesWorkbenchView(
            hole: hole,
            allHoles: dataset.typedHoles,
            preparedHole: prepared,
            isHolesActive: isHolesActive,
            selectedCandidateId: selectedCandidateId,
            relatedTypeclassNode: hole?.relatedTypeclass.flatMap { repository.typeclassNode(id: $0) },
            isTwoColumnLayout: stageWidth >= 940,
            onSelectCandidate: { candidate, currentHole in
                testCandidate(candidate, for: currentHole)
            },
            onResetHole: { currentHole in
                resetHole(currentHole)
            },
            onAdvanceToNextHole: {
                advanceToNextTypedHole()
            }
        )
        .onAppear {
            if let prepared {
                lastRenderedPreparedHole = prepared
            }
        }
        .onChange(of: hole?.id) { _, _ in
            if let prepared = activePreparedHole {
                lastRenderedPreparedHole = prepared
            }
        }
        .onChange(of: repository.preparedTypedHolesRevision) { _, _ in
            if let prepared = activePreparedHole {
                lastRenderedPreparedHole = prepared
            }
        }
    }

    private func testCandidate(_ candidate: TypedHoleCandidate, for hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            store.recordTypedHoleSelection(
                holeId: hole.id,
                candidateId: candidate.id,
                isSolved: candidate.isValid
            )
        }
        if candidate.isValid {
            StudioHaptics.success()
        } else {
            StudioHaptics.softError()
            studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)", default: 0] &+= 1
        }
    }

    private func resetHole(_ hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            store.resetTypedHole(holeId: hole.id)
        }
    }

    private func advanceToNextTypedHole() {
        let holes = dataset.typedHoles
        guard !holes.isEmpty else { return }
        StudioHaptics.impact()

        let currentIndex = activeHole.flatMap { current in
            holes.firstIndex(where: { $0.id == current.id })
        } ?? 0
        let target = holes[(currentIndex + 1) % holes.count]

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            store.selectedTypedHoleId = target.id
        }
    }
}

// MARK: - Backwards-Compatible Entrypoint Shim

public struct TypeclassGraphView: View {
    public init() {}

    public var body: some View {
        TypeclassDetailView()
    }
}

// MARK: - Zero-Lag Pre-Warmed Typed Holes Workbench (`TypedHolesWorkbenchView`)

/// Isolated keep-alive workbench consuming off-main-thread `PreparedTypedHole` instances.
/// Zero synchronous `HaskellSyntaxHighlighter` or `EditorialInlineMarkdown` calls on tab switch;
/// silky `EditorialFluidDisclosure` GHC diagnostics & full `@Environment(\.studioFontScale)` typography.
private struct TypedHolesWorkbenchView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var studio = TypeclassStudioCoordinator.shared

    let hole: TypedHoleChallenge?
    let allHoles: [TypedHoleChallenge]
    let preparedHole: PreparedTypedHole?
    let isHolesActive: Bool
    let selectedCandidateId: String?
    let relatedTypeclassNode: TypeclassNode?
    let isTwoColumnLayout: Bool
    let onSelectCandidate: (TypedHoleCandidate, TypedHoleChallenge) -> Void
    let onResetHole: (TypedHoleChallenge) -> Void
    let onAdvanceToNextHole: () -> Void

    var body: some View {
        if let hole {
            if let prepared = preparedHole {
                let selectedPreparedCandidate = selectedCandidateId.flatMap { prepared.candidatesById[$0] }

                ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            // Open editorial challenge header directly on canvas
                            typedHoleHeader(prepared: prepared)

                            HairlineDivider()

                            if isTwoColumnLayout {
                                // True iPad Landscape 2-Column Layout (>= 940pt) with crisp architectural center hairline rule:
                                // Left: Expression Plate + GeckoGraph 类型结构图谱 + Candidate Choices (+ Verification Feedback)
                                // Right: GHC 9.10 Diagnostic + Step-by-step Unification Derivation
                                HStack(alignment: .top, spacing: 56) {
                                    VStack(alignment: .leading, spacing: 22) {
                                        typedHoleExpressionPlate(
                                            prepared: prepared,
                                            selectedCandidate: selectedPreparedCandidate
                                        )

                                        GeckoTypeSignatureDiagram(
                                            title: "类型结构图谱",
                                            methodName: nil,
                                            signature: hole.inferredHoleType,
                                            holeState: geckoHoleState(
                                                for: hole,
                                                selectedCandidate: selectedPreparedCandidate
                                            ),
                                            candidateComparison: geckoCandidateComparison(
                                                for: selectedPreparedCandidate
                                            ),
                                            contextBlueprint: geckoContextBlueprint(for: relatedTypeclassNode),
                                            surfaceStyle: .workbench
                                        )

                                        HairlineDivider()
                                            .padding(.top, 2)

                                        candidateListSection(
                                            prepared: prepared,
                                            selectedCandidate: selectedPreparedCandidate
                                        )

                                        EditorialFluidReveal(isExpanded: selectedPreparedCandidate != nil) {
                                            if let candidate = selectedPreparedCandidate {
                                                candidateVerificationPanel(
                                                    preparedCandidate: candidate,
                                                    hole: hole
                                                )
                                            }
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    VStack(alignment: .leading, spacing: 24) {
                                        ghcHintDisclosurePanel(prepared: prepared)

                                        HairlineDivider()

                                        unificationDerivationSection(prepared: prepared)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .background(alignment: .center) {
                                    Rectangle()
                                        .fill(palette.hairline)
                                        .frame(width: palette.isHighContrast ? 1.0 : 0.5)
                                        .accessibilityHidden(true)
                                }
                            } else {
                                // Clean single-column vertical flow (< 940pt) with crisp hairline architectural rhythm
                                VStack(alignment: .leading, spacing: 22) {
                                    typedHoleExpressionPlate(
                                        prepared: prepared,
                                        selectedCandidate: selectedPreparedCandidate
                                    )

                                    GeckoTypeSignatureDiagram(
                                        title: "类型结构图谱",
                                        methodName: nil,
                                        signature: hole.inferredHoleType,
                                        holeState: geckoHoleState(
                                            for: hole,
                                            selectedCandidate: selectedPreparedCandidate
                                        ),
                                        candidateComparison: geckoCandidateComparison(
                                            for: selectedPreparedCandidate
                                        ),
                                        contextBlueprint: geckoContextBlueprint(for: relatedTypeclassNode),
                                        surfaceStyle: .workbench
                                    )

                                    HairlineDivider()
                                        .padding(.top, 2)

                                    candidateListSection(
                                        prepared: prepared,
                                        selectedCandidate: selectedPreparedCandidate
                                    )

                                    EditorialFluidReveal(isExpanded: selectedPreparedCandidate != nil) {
                                        if let candidate = selectedPreparedCandidate {
                                            candidateVerificationPanel(
                                                preparedCandidate: candidate,
                                                hole: hole
                                            )
                                        }
                                    }

                                    HairlineDivider()
                                        .padding(.top, 2)

                                    ghcHintDisclosurePanel(prepared: prepared)

                                    HairlineDivider()

                                    unificationDerivationSection(prepared: prepared)
                                }
                            }
                        }
                        .frame(maxWidth: isTwoColumnLayout ? 1220 : 840, alignment: .leading)
                        .padding(.horizontal, isTwoColumnLayout ? 36 : 22)
                        .padding(.top, 20)
                        .padding(.bottom, 36)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
            } else if isHolesActive {
                // Cold-entry calm Lottie loader while `prewarmTypedHoles` builds off-main-thread (0ms main-thread stall)
                EditorialLottieLoadingView(title: "正在准备类型空洞推导…")
            } else {
                // Never spin an offscreen Lottie animation while pre-mounted behind the graph sub-tab
                Color.clear
            }
        } else {
            ContentUnavailableView(
                "暂无 Typed Holes 挑战",
                systemImage: "questionmark.square.dashed",
                description: Text("请从左侧目录选择一道类型推导题。")
            )
        }
    }

    private func geckoHoleState(
        for hole: TypedHoleChallenge,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> GeckoHoleSocketState {
        guard let candidate = selectedCandidate?.candidate else {
            return .open(placeholder: hole.holeDisplay)
        }
        if candidate.isValid {
            return .unified(code: candidate.code)
        }
        return .mismatch(placeholder: hole.holeDisplay, attemptedCode: candidate.code)
    }

    private func geckoCandidateComparison(
        for selectedCandidate: PreparedTypedHoleCandidate?
    ) -> GeckoCandidateComparison? {
        guard let candidate = selectedCandidate?.candidate else { return nil }
        return GeckoCandidateComparison(
            code: candidate.code,
            typeSignature: candidate.typeSignature,
            isValid: candidate.isValid
        )
    }

    private func geckoContextBlueprint(
        for node: TypeclassNode?
    ) -> GeckoContextBlueprint? {
        guard let node,
              let primary = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) else {
            return nil
        }
        return GeckoContextBlueprint(
            typeclassName: node.id,
            methodName: primary.methodName,
            typeSignature: primary.typeSignature
        )
    }

    private func typedHoleHeader(prepared: PreparedTypedHole) -> some View {
        let hole = prepared.hole
        return VStack(alignment: .leading, spacing: 10) {
            TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                EditorialBadge(hole.conceptTag, tone: .accent, systemImage: "questionmark.square.dashed")
                EditorialBadge("_ :: \(hole.inferredHoleType)", tone: .neutral)
            }

            Text(prepared.renderedTitle)
                .font(EditorialFonts.scaledTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(3 * fontScale.scaleMultiplier)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func typedHoleExpressionPlate(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> some View {
        let hole = prepared.hole
        let candidate = selectedCandidate?.candidate
        let holeText = candidate?.code ?? hole.holeDisplay
        let holeAccent: Color = {
            guard let candidate else { return palette.accent }
            return candidate.isValid ? palette.jade : palette.vermilion
        }()
        let holeFillTint: Color = {
            guard let candidate else { return palette.accentTint }
            return candidate.isValid ? palette.jadeTint : palette.vermilionTint
        }()
        let statusTitle: String = {
            guard let candidate else { return "类型空洞推导式" }
            return candidate.isValid ? "类型统一成功" : "类型不匹配"
        }()
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(holeAccent)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)

                    Text(statusTitle)
                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(holeAccent)
                }

                Spacer(minLength: 8)

                if candidate != nil {
                    Button {
                        onResetHole(hole)
                    } label: {
                        Label("恢复 _ 空洞", systemImage: "arrow.counterclockwise")
                            .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(palette.canvas.opacity(palette.isDark ? 0.50 : 0.85), in: Capsule())
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(ConstellationTactileButtonStyle())
                    .hoverEffect(.highlight)
                    .accessibilityLabel("重置表达式为空洞占位符")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, candidate != nil ? 2 : 10)
            .background(palette.codeHeader)

            HairlineDivider()

            ViewThatFits(in: .horizontal) {
                typedHoleSingleLineExpression(
                    prepared: prepared,
                    holeText: holeText,
                    holeAccent: holeAccent,
                    holeFillTint: holeFillTint,
                    pointSize: 19.5
                )

                typedHoleSingleLineExpression(
                    prepared: prepared,
                    holeText: holeText,
                    holeAccent: holeAccent,
                    holeFillTint: holeFillTint,
                    pointSize: 16.0
                )

                typedHoleWrappingExpression(
                    prepared: prepared,
                    holeText: holeText,
                    holeAccent: holeAccent,
                    holeFillTint: holeFillTint,
                    pointSize: 15.0
                )
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    candidate != nil ? holeAccent.opacity(0.45) : palette.hairline,
                    lineWidth: candidate != nil ? 1.25 : 0.5
                )
        )
        .draggable(filledExpression)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
    }

    private func typedHolePillView(
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        pointSize: CGFloat
    ) -> some View {
        Text(holeText)
            .font(EditorialFonts.scaledCode(pointSize, weight: .bold, scale: fontScale))
            .foregroundStyle(holeAccent)
            .padding(.horizontal, pointSize >= 18 ? 10 : 8)
            .padding(.vertical, pointSize >= 18 ? 4 : 3)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(holeFillTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(holeAccent.opacity(0.75), lineWidth: 1.5)
            )
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 4)
            .contentTransition(.opacity)
            .animation(
                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                value: holeText
            )
    }

    private func typedHoleSingleLineExpression(
        prepared: PreparedTypedHole,
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        pointSize: CGFloat
    ) -> some View {
        let hole = prepared.hole
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return HStack(alignment: .center, spacing: 0) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            typedHolePillView(
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                pointSize: pointSize
            )

            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func typedHoleWrappingExpression(
        prepared: PreparedTypedHole,
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        pointSize: CGFloat
    ) -> some View {
        let hole = prepared.hole
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return GeckoCenteredFlowLayout(horizontalSpacing: 0, verticalSpacing: 8) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            typedHolePillView(
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                pointSize: pointSize
            )

            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func candidateListSection(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> some View {
        let hole = prepared.hole

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                title: "选择候选表达式填入 `_`",
                subtitle: "合法候选项展示求值结果，冲突项展示真实 GHC 类型检查诊断。"
            )

            VStack(alignment: .leading, spacing: 8) {
                ForEach(prepared.candidates) { item in
                    let candidate = item.candidate
                    let isChosen = selectedCandidate?.id == candidate.id
                    let surfaceColor: Color = {
                        guard isChosen else { return palette.folio }
                        return candidate.isValid ? palette.jadeTint : palette.vermilionTint
                    }()
                    let statusColor: Color = candidate.isValid ? palette.jade : palette.vermilion

                    let shakeTrigger = studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)"] ?? 0

                    Button {
                        onSelectCandidate(candidate, hole)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(
                                systemName: isChosen
                                    ? (candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    : "circle"
                            )
                            .font(EditorialFonts.scaled(19, scale: fontScale))
                            .foregroundStyle(isChosen ? statusColor : palette.mutedInk)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce.byLayer, value: isChosen && candidate.isValid)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.highlightedCode)
                                    .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                    .multilineTextAlignment(.leading)

                                Text(":: \(item.highlightedTypeSignature)")
                                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            if isChosen {
                                EditorialBadge(
                                    candidate.isValid ? "✓ 类型匹配" : "✗ 类型冲突",
                                    tone: candidate.isValid ? .verified : .fault
                                )
                                .transition(.scale(scale: 0.88).combined(with: .opacity))
                            } else {
                                Text("验证")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(palette.linen, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                                    )
                                    .transition(.opacity)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(surfaceColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(
                                    isChosen ? statusColor.opacity(0.55) : palette.hairline,
                                    lineWidth: isChosen ? 1.25 : 0.5
                                )
                        )
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: isChosen
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.88))
                    .editorialShake(trigger: shakeTrigger, amplitude: 7)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("候选表达式 \(candidate.code)，类型 \(candidate.typeSignature)")
                    .accessibilityValue(isChosen ? (candidate.isValid ? "类型匹配" : "类型冲突") : "未检验")
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : [.isButton])
                }
            }
        }
    }

    private func candidateVerificationPanel(
        preparedCandidate: PreparedTypedHoleCandidate,
        hole: TypedHoleChallenge
    ) -> some View {
        let candidate = preparedCandidate.candidate
        let accent = candidate.isValid ? palette.jade : palette.vermilion

        return VStack(alignment: .leading, spacing: 14) {
            HairlineDivider()

            // Open architectural left-ruled editorial feedback directly on canvas (zero nested rounded boxes)
            HStack(alignment: .top, spacing: 14) {
                Capsule()
                    .fill(accent)
                    .frame(width: 3)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                            .foregroundStyle(accent)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)

                        Text(candidate.isValid ? "✓ 类型匹配 · Hindley-Milner 类型统一" : "✗ 类型冲突 · 对照线索再试一次")
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(accent)

                        Spacer(minLength: 8)
                    }

                    // Calm Socratic Guiding Cue directly on canvas (zero nested box)
                    if !candidate.isValid {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("苏格拉底引导")
                                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)

                            EditorialInlineText(
                                "先比对空洞所需的目标签名 `_ :: \(hole.inferredHoleType)`，再观察 `\(candidate.code)` 的参数个数与容器构造子是否匹配。",
                                font: EditorialFonts.scaledCaption(fontScale),
                                color: palette.ink,
                                codePointSize: 12.5,
                                lineSpacing: 4 * fontScale.scaleMultiplier,
                                showCodeBackground: false
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if candidate.isValid, let evalResult = candidate.evalResult, !evalResult.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("求值结果")
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.jade)

                            Text(evalResult)
                                .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .top) { HairlineDivider() }
                        .overlay(alignment: .bottom) { HairlineDivider() }
                    }

                    if !candidate.isValid, let ghcError = candidate.ghcError, !ghcError.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Rectangle()
                                .fill(palette.vermilion.opacity(0.55))
                                .frame(width: 2)
                                .accessibilityHidden(true)

                            Text(ghcError)
                                .font(EditorialFonts.scaledCodeCaption(fontScale))
                                .foregroundStyle(palette.vermilion)
                                .multilineTextAlignment(.leading)
                                .lineSpacing(3.5 * fontScale.scaleMultiplier)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 4)
                    }

                    Text(preparedCandidate.renderedExplanation)
                        .font(EditorialFonts.scaledBody(fontScale))
                        .foregroundStyle(palette.ink)
                        .lineSpacing(5 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)

                    if candidate.isValid && allHoles.count > 1 {
                        HStack(spacing: 10) {
                            Button {
                                onAdvanceToNextHole()
                            } label: {
                                HStack(spacing: 6) {
                                    Text("下一道空洞")
                                    Image(systemName: "arrow.right")
                                        .accessibilityHidden(true)
                                }
                            }
                            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

                            Spacer(minLength: 0)
                        }
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        }
    }

    private func ghcHintDisclosurePanel(prepared: PreparedTypedHole) -> some View {
        let holeId = prepared.hole.id
        let isRevealedBinding = Binding<Bool>(
            get: { studio.showGhcHintByHole[holeId] ?? true },
            set: { studio.showGhcHintByHole[holeId] = $0 }
        )

        // Open architectural disclosure directly on canvas (zero outer card chrome)
        return EditorialFluidDisclosure(
            isExpanded: isRevealedBinding,
            showChevron: true,
            chevronTint: palette.mutedInk,
            headerPadding: EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0),
            contentSpacing: 10,
            showDividerWhenExpanded: false,
            accessibilityExpandLabel: "展开 GHC 编译器提示",
            accessibilityCollapseLabel: "收起 GHC 编译器提示"
        ) {
            HStack(spacing: 8) {
                Image(systemName: "terminal")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.codeAccent)
                    .accessibilityHidden(true)

                Text("GHC 9.10 编译器空洞诊断")
                    .font(
                        EditorialFonts.scaledCode(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
            }
        } content: {
            HStack(alignment: .top, spacing: 14) {
                Rectangle()
                    .fill(palette.structuralRule)
                    .frame(width: 2)
                    .accessibilityHidden(true)

                Text(prepared.diagnosticText)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        }
    }

    private func unificationDerivationSection(prepared: PreparedTypedHole) -> some View {
        let hole = prepared.hole
        let total = prepared.unificationSteps.count
        let revealedCount = min(studio.revealedStepsCountByHole[hole.id] ?? total, total)
        let badgeDiameter = max(24, ceil(24 * fontScale.scaleMultiplier))

        return VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(
                title: "类型统一推导（\(revealedCount)/\(total)）",
                subtitle: "观察 Hindley-Milner 如何从外层上下文逐步收窄 `_` 空洞类型。"
            ) {
                HStack(spacing: 6) {
                    if revealedCount < total {
                        Button {
                            withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                                studio.revealedStepsCountByHole[hole.id] = min(revealedCount + 1, total)
                            }
                        } label: {
                            Label("下一步", systemImage: "plus.circle")
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    }

                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                            studio.revealedStepsCountByHole[hole.id] = (revealedCount == total && total > 1) ? 1 : total
                        }
                    } label: {
                        Text(revealedCount == total ? "单步演练" : "显示全部")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }

            // Open architectural derivation timeline directly on canvas (zero per-step card boxes)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(prepared.unificationSteps.prefix(revealedCount).enumerated()), id: \.element.id) { idx, item in
                    let step = item.step
                    let isLatestStep = idx == revealedCount - 1
                    let hasNextStep = idx < revealedCount - 1

                    HStack(alignment: .top, spacing: 14) {
                        Text("\(step.step)")
                            .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(isLatestStep ? palette.accentForeground : palette.secondaryInk)
                            .frame(width: badgeDiameter, height: badgeDiameter)
                            .background(
                                Circle()
                                    .fill(isLatestStep ? palette.accent : palette.linen)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        isLatestStep ? Color.clear : palette.structuralRule,
                                        lineWidth: 0.75
                                    )
                            )
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                value: isLatestStep
                            )

                        VStack(alignment: .leading, spacing: 7) {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .center, spacing: 8) {
                                    EditorialBadge(step.source, tone: isLatestStep ? .accent : .neutral)
                                    Text(item.highlightedConstraint)
                                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                        .fixedSize(horizontal: true, vertical: false)
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    EditorialBadge(step.source, tone: isLatestStep ? .accent : .neutral)
                                    Text(item.highlightedConstraint)
                                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                        .multilineTextAlignment(.leading)
                                        .lineSpacing(3 * fontScale.scaleMultiplier)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text(item.renderedDetail)
                                .font(EditorialFonts.scaledCaption(fontScale))
                                .foregroundStyle(isLatestStep ? palette.ink : palette.secondaryInk)
                                .lineSpacing(4.5 * fontScale.scaleMultiplier)
                                .fixedSize(horizontal: false, vertical: true)

                            if hasNextStep {
                                HairlineDivider()
                                    .padding(.top, 8)
                            }
                        }
                        .padding(.bottom, hasNextStep ? 14 : 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(alignment: .leading) {
                        if hasNextStep {
                            Rectangle()
                                .fill(palette.hairline)
                                .frame(width: 1)
                                .padding(.leading, badgeDiameter * 0.5 - 0.5)
                                .padding(.top, badgeDiameter + 4)
                                .padding(.bottom, 4)
                                .accessibilityHidden(true)
                        }
                    }
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .offset(y: -6))
                    )
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                value: revealedCount
            )
        }
    }
}

// MARK: - Native Spatial Detent Monograph Sheet (`TypeclassSpecimenSheetView`)

private struct TypeclassSpecimenSheetView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dismiss) private var dismiss

    let node: TypeclassNode?
    let dataset: TypeclassGraphDataset
    let repository: CurriculumRepository
    let orderedAncestors: [String]
    let activeDescendantsCount: Int
    let onSelectRelatedNode: (String) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void

    @State private var relatedHoles: [TypedHoleChallenge] = []
    @State private var relatedPatterns: [FPPatternItem] = []

    private func lineageHeaderSummary(for node: TypeclassNode) -> String? {
        let anc = orderedAncestors.count
        let directSub = node.subclasses.count
        if activeDescendantsCount > directSub {
            if anc > 0 {
                return "超类 \(anc) · 直属子类 \(directSub)（全链 \(activeDescendantsCount)）"
            }
            return "直属子类 \(directSub) · 全链派生 \(activeDescendantsCount)"
        }
        if anc > 0 || directSub > 0 {
            return "超类 \(anc) · 子类 \(directSub)"
        }
        if let companions = node.companions, !companions.isEmpty {
            return "关联 \(companions.count)"
        }
        return nil
    }

    var body: some View {
        Group {
            if let node {
                let hasExtendedDescendants = activeDescendantsCount > node.subclasses.count
                let baseLabelWidth: CGFloat = hasExtendedDescendants ? 58 : 36
                let lineageLabelWidth: CGFloat = ceil(baseLabelWidth * fontScale.scaleMultiplier)

                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Color.clear
                                .frame(height: 0)
                                .id("specimen-top")

                            // 1. Magazine-Grade Monograph Header (Monochrome Neutral + Signature Indigo Anchor)
                            VStack(alignment: .leading, spacing: 9) {
                                HStack(alignment: .center, spacing: 10) {
                                    Capsule()
                                        .fill(palette.accent)
                                        .frame(width: 22, height: 3)
                                        .accessibilityHidden(true)

                                    HStack(spacing: 6) {
                                        if let cluster = repository.typeclassCluster(id: node.cluster) {
                                            Text(cluster.labelZh)
                                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                                .foregroundStyle(palette.secondaryInk)
                                        }

                                        Text("·")
                                            .foregroundStyle(palette.mutedInk)
                                            .accessibilityHidden(true)

                                        Text(node.module)
                                            .font(EditorialFonts.scaledCodeCaption(fontScale))
                                            .foregroundStyle(palette.mutedInk)
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 8)

                                    Button {
                                        dismiss()
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(palette.secondaryInk)
                                            .frame(width: 32, height: 32)
                                            .background(palette.linen, in: Circle())
                                            .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                            .contentShape(Circle())
                                    }
                                    .buttonStyle(ConstellationTactileButtonStyle())
                                    .hoverEffect(.highlight)
                                    .accessibilityLabel("关闭类型类详情")
                                }

                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text(node.id)
                                        .font(EditorialFonts.scaledCode(28, weight: .bold, scale: fontScale))
                                        .foregroundStyle(palette.ink)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)

                                    Text(node.kindShort)
                                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                                        .foregroundStyle(palette.secondaryInk)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 3.5)
                                        .background(
                                            Capsule()
                                                .fill(palette.linen)
                                        )
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                                        )

                                    Spacer(minLength: 4)
                                }

                                if node.kind != node.kindShort {
                                    Text(node.kind)
                                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                                        .foregroundStyle(palette.mutedInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                EditorialInlineText(
                                    node.intuition,
                                    font: EditorialFonts.scaledBody(fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 14,
                                    lineSpacing: 5.5 * fontScale.scaleMultiplier
                                )
                                .fixedSize(horizontal: false, vertical: true)
                            }

                            HairlineDivider()

                            // 2. GeckoGraph Visual Polymorphism Blueprint & Core Class Definition (Above the Fold)
                            VStack(alignment: .leading, spacing: 14) {
                                if let primaryMethod = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) {
                                    GeckoTypeSignatureDiagram(
                                        title: "类型结构图谱",
                                        methodName: primaryMethod.methodName,
                                        signature: primaryMethod.typeSignature,
                                        holeState: .none,
                                        candidateComparison: nil,
                                        contextBlueprint: nil,
                                        surfaceStyle: .sheet
                                    )
                                }

                                if !node.coreSignature.isEmpty {
                                    monographCodePlate(
                                        title: "核心类定义",
                                        code: node.coreSignature,
                                        accentColor: palette.structuralRule
                                    )
                                }
                            }

                            // 3. Interactive Wrapping Lineage Matrix & Minimal Complete Definition
                            if !orderedAncestors.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
                                VStack(alignment: .leading, spacing: 11) {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text("关系谱系")
                                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                            .foregroundStyle(palette.ink)

                                        if let summary = lineageHeaderSummary(for: node) {
                                            Text(summary)
                                                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                                                .foregroundStyle(palette.mutedInk)
                                        }

                                        Spacer(minLength: 4)

                                        Text("轻点联动图谱")
                                            .font(EditorialFonts.scaledFootnote(fontScale))
                                            .foregroundStyle(palette.mutedInk)
                                    }

                                    VStack(alignment: .leading, spacing: 8) {
                                        if !orderedAncestors.isEmpty {
                                            lineageChipRow(
                                                title: "超类",
                                                ids: orderedAncestors,
                                                tone: .accent,
                                                labelWidth: lineageLabelWidth
                                            )
                                        }
                                        if !node.subclasses.isEmpty {
                                            lineageChipRow(
                                                title: hasExtendedDescendants ? "直属子类" : "子类",
                                                ids: node.subclasses,
                                                tone: .verified,
                                                labelWidth: lineageLabelWidth
                                            )
                                        }
                                        if let companions = node.companions, !companions.isEmpty {
                                            lineageChipRow(
                                                title: "关联",
                                                ids: companions,
                                                tone: .neutral,
                                                labelWidth: lineageLabelWidth
                                            )
                                        }
                                    }
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.canvas, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                                )
                            }

                            if !node.minimalDefinition.isEmpty {
                                monographCodePlate(
                                    title: "最小完整定义",
                                    code: node.minimalDefinition,
                                    accentColor: palette.accent
                                )
                            }

                            // 4. Algebraic Laws (Clean Hairline-Ruled Editorial Rhythm)
                            if !node.laws.isEmpty {
                                HairlineDivider()

                                VStack(alignment: .leading, spacing: 16) {
                                    sheetSectionHeader("代数定律", count: node.laws.count)

                                    ForEach(Array(node.laws.enumerated()), id: \.element.id) { idx, law in
                                        VStack(alignment: .leading, spacing: 9) {
                                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                                Text(String(format: "%02d", idx + 1))
                                                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                                    .foregroundStyle(palette.mutedInk)

                                                Text(law.name)
                                                    .font(EditorialFonts.scaledCardTitle(fontScale))
                                                    .foregroundStyle(palette.ink)
                                            }

                                            HStack(spacing: 0) {
                                                Rectangle()
                                                    .fill(palette.accent.opacity(palette.isDark ? 0.55 : 0.45))
                                                    .frame(width: 2)
                                                    .accessibilityHidden(true)

                                                Text(HaskellSyntaxHighlighter.highlight(law.equation))
                                                    .font(EditorialFonts.scaledCodeInline(fontScale))
                                                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                                                    .multilineTextAlignment(.leading)
                                                    .textSelection(.enabled)
                                                    .fixedSize(horizontal: false, vertical: true)
                                                    .padding(.horizontal, 13)
                                                    .padding(.vertical, 10)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                            }
                                            .background(palette.codeWell)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .strokeBorder(palette.hairline, lineWidth: 0.5)
                                            )

                                            EditorialInlineText(
                                                law.explanation,
                                                font: EditorialFonts.scaledCaption(fontScale),
                                                color: palette.secondaryInk,
                                                codePointSize: 13,
                                                lineSpacing: 5 * fontScale.scaleMultiplier
                                            )
                                            .fixedSize(horizontal: false, vertical: true)
                                        }

                                        if idx < node.laws.count - 1 {
                                            HairlineDivider()
                                        }
                                    }
                                }
                            }

                            // 5. Canonical Instances (Hairline-Ruled Monograph Entries)
                            if !node.instances.isEmpty {
                                HairlineDivider()

                                VStack(alignment: .leading, spacing: 15) {
                                    sheetSectionHeader("经典实例", count: node.instances.count)

                                    ForEach(Array(node.instances.enumerated()), id: \.element.id) { idx, inst in
                                        VStack(alignment: .leading, spacing: 7) {
                                            Text(inst.typeName)
                                                .font(EditorialFonts.scaledCode(14, weight: .semibold, scale: fontScale))
                                                .foregroundStyle(palette.ink)
                                                .fixedSize(horizontal: false, vertical: true)

                                            EditorialInlineText(
                                                inst.behavior,
                                                font: EditorialFonts.scaledCaption(fontScale),
                                                color: palette.secondaryInk,
                                                codePointSize: 13,
                                                lineSpacing: 5 * fontScale.scaleMultiplier
                                            )
                                            .fixedSize(horizontal: false, vertical: true)

                                            if let example = inst.example, !example.isEmpty {
                                                Text(HaskellSyntaxHighlighter.highlight(example))
                                                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                                                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                                                    .multilineTextAlignment(.leading)
                                                    .textSelection(.enabled)
                                                    .fixedSize(horizontal: false, vertical: true)
                                                    .padding(.horizontal, 13)
                                                    .padding(.vertical, 10)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                    .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                                                    )
                                                    .padding(.top, 2)
                                            }
                                        }

                                        if idx < node.instances.count - 1 {
                                            HairlineDivider()
                                        }
                                    }
                                }
                            }

                            HairlineDivider()

                            // 6. Cross-Module Deep Links (Chapters, Hackage, Typed Holes, FP Patterns)
                            VStack(alignment: .leading, spacing: 12) {
                                sheetSectionHeader("深入探索", count: nil)

                                HStack(spacing: 10) {
                                    Button {
                                        onOpenChapter(node.chapterId)
                                    } label: {
                                        Label("精读章节", systemImage: "book.closed")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(EditorialPrimaryButtonStyle())
                                    .accessibilityLabel("跳转至\(node.chapterLabel)")

                                    Button {
                                        onOpenHackage(node.id)
                                    } label: {
                                        Label("Hackage", systemImage: "books.vertical")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(EditorialOutlineButtonStyle(tint: palette.accent))
                                    .accessibilityLabel("在 Hackage 中检索 \(node.id)")
                                }

                                Text(node.chapterLabel)
                                    .font(EditorialFonts.scaledFootnote(fontScale))
                                    .foregroundStyle(palette.mutedInk)

                                if let firstHole = relatedHoles.first {
                                    Button {
                                        onOpenTypedHole(firstHole.id)
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: "questionmark.square.dashed")
                                                .font(.caption.weight(.semibold))
                                                .accessibilityHidden(true)
                                            Text("演练 Typed Hole：\(firstHole.title)")
                                                .font(EditorialFonts.scaledCaption(fontScale))
                                                .lineLimit(1)
                                            Spacer(minLength: 4)
                                            Image(systemName: "chevron.right")
                                                .font(.caption2.weight(.semibold))
                                                .accessibilityHidden(true)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(EditorialOutlineButtonStyle())
                                }

                                if !relatedPatterns.isEmpty {
                                    TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                                        ForEach(relatedPatterns) { pattern in
                                            Button {
                                                onOpenPattern(pattern.id)
                                            } label: {
                                                EditorialBadge(
                                                    pattern.title,
                                                    tone: .neutral,
                                                    systemImage: "square.stack.3d.up"
                                                )
                                                .padding(.vertical, 3)
                                            }
                                            .buttonStyle(ConstellationTactileButtonStyle())
                                            .hoverEffect(.highlight)
                                        }
                                    }
                                    .padding(.top, 2)
                                }
                            }
                        }
                        .frame(maxWidth: EditorialMetrics.proseFocusedWidth, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.top, 14)
                        .padding(.bottom, 32)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .onChange(of: node.id) { _, _ in
                        withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
                            scrollProxy.scrollTo("specimen-top", anchor: .top)
                        }
                    }
                }
            } else {
                ContentUnavailableView(
                    "轻点任一类型类节点",
                    systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("查看超类约束链、最小完整定义、代数定律与经典实例。")
                )
            }
        }
        .background(palette.folio.ignoresSafeArea())
        .task(id: node?.id) {
            if let node {
                relatedHoles = repository.typedHoles(relatedToTypeclass: node.id)
                relatedPatterns = matchingPatterns(for: node)
            } else {
                relatedHoles = []
                relatedPatterns = []
            }
        }
    }

    private func sheetSectionHeader(_ title: String, count: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
            if let count {
                Text("\(count)")
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
            Spacer(minLength: 4)
        }
    }

    private func monographCodePlate(
        title: String,
        code: String,
        accentColor: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accentColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.codeHeader.opacity(0.68))

                HairlineDivider()

                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .draggable(code)
    }

    private func lineageChipRow(
        title: String,
        ids: [String],
        tone: EditorialBadgeTone,
        labelWidth: CGFloat
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .frame(width: labelWidth, alignment: .leading)
                .padding(.top, 6)

            TypeclassChipFlowLayout(horizontalSpacing: 7, verticalSpacing: 6) {
                ForEach(ids, id: \.self) { targetId in
                    Button {
                        onSelectRelatedNode(targetId)
                    } label: {
                        lineageChipPill(targetId, tone: tone)
                    }
                    .buttonStyle(ConstellationTactileButtonStyle())
                    .hoverEffect(.highlight)
                    .accessibilityLabel("切换焦点至\(title)节点 \(targetId)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func lineageChipPill(_ text: String, tone: EditorialBadgeTone) -> some View {
        let fg: Color = {
            switch tone {
            case .accent: return palette.accent
            case .verified: return palette.verified
            case .warn: return palette.warn
            case .fault: return palette.fault
            case .neutral: return palette.secondaryInk
            }
        }()
        let bg: Color = {
            switch tone {
            case .accent: return palette.accentTint
            case .verified: return palette.verifiedTint
            case .warn: return palette.warnTint
            case .fault: return palette.faultTint
            case .neutral: return palette.linen
            }
        }()

        return Text(text)
            .font(
                EditorialFonts.scaledCode(
                    12.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                )
            )
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minHeight: 32)
            .background(Capsule().fill(bg))
            .overlay(
                Capsule()
                    .strokeBorder(
                        palette.isHighContrast ? fg.opacity(0.6) : fg.opacity(0.22),
                        lineWidth: palette.isHighContrast ? 1.25 : 0.6
                    )
            )
            .contentShape(Capsule())
    }

    private func matchingPatterns(for node: TypeclassNode) -> [FPPatternItem] {
        let key = node.id.lowercased()
        let matches = repository.fpPatterns.filter { pattern in
            pattern.relatedChapterIds.contains(node.chapterId)
                || pattern.title.lowercased().contains(key)
                || pattern.summary.lowercased().contains(key)
                || pattern.enTitle.lowercased().contains(key)
        }
        return Array(matches.prefix(4))
    }
}

// MARK: - Lightweight Wrapping Flow Layout for Sheet Lineage & Pattern Chips

private struct TypeclassChipFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var measuredWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            measuredWidth = max(measuredWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        let totalHeight = rowHeight > 0 ? (currentY + rowHeight) : 0
        let finalWidth = proposal.width ?? measuredWidth
        return CGSize(width: finalWidth, height: totalHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + currentX, y: bounds.minY + currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Camera Command Model

private enum GraphCameraRequest: Equatable {
    case fitToScreen
    case focusNode(String)
    case zoomBy(CGFloat)
}

// MARK: - Single-Canvas 120fps Retina Graph Stage (`TypeclassGraphStageView`)

private enum GraphNodeRole: Int, CaseIterable {
    case neutral = 0
    case companion = 1
    case descendant = 2
    case ancestor = 3
    case selected = 4
}

/// Non-observable mutable scratch state for 120Hz continuous pan/pinch gestures so intermediate
/// gesture tracking never triggers extra SwiftUI body invalidations beyond live `scale`/`offset`.
@MainActor
private final class TypeclassGestureScratchBox {
    var lineageRevealToken: Int = 0
    var lastViewportSize: CGSize = .zero
    var userHasManuallyTransformed: Bool = false

    var isDragging: Bool = false
    var dragStartOffset: CGSize = .zero
    var dragStartTranslation: CGSize = .zero
    var currentDragTranslation: CGSize = .zero

    var isPinching: Bool = false
    var pinchStartScale: CGFloat = 1.0
    var pinchStartOffset: CGSize = .zero
    var pinchStartDragTranslation: CGSize = .zero
    var accumulatedPinchPan: CGSize = .zero
    var currentPinchMagnification: CGFloat = 1.0
    var currentPinchAnchorUnit: UnitPoint = .center

    var lastGestureEndTimestamp: TimeInterval = 0
    var lastEmptyTapTimestamp: TimeInterval = 0
    var lastEmptyTapLocation: CGPoint = .zero
}

/// Full-bleed Apple Freeform / Maps-grade spatial graph stage backed by ONE unified GPU `Animatable` `Canvas`:
/// - Zero per-node SwiftUI child `Button` views (all 24 nodes, edges, cluster frames & drafting dots draw in 1 pass).
/// - Draws directly in live viewport coordinates (`screen = world * cameraScale + cameraOffset`) so text & vectors
///   remain razor-sharp at up to 240% zoom with zero bitmap `scaleEffect` blur.
/// - O(1) `SpatialTapGesture` hit-testing with 6pt ergonomic slack for instant single-tap selection & double-tap sheet/fit.
/// - Preserves 100% of Wave 5 Freeform physics: 1:1 pixel-locked pan, focal-point pinch zoom, damped momentum glide.
private struct TypeclassGraphStageView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: PrecomputedTypeclassLayout
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let isDetailSheetOpen: Bool
    let isGraphActive: Bool
    let cameraHUD: TypeclassCameraHUDState
    @Binding var cameraRequest: GraphCameraRequest?
    let onTapNode: (String) -> Void

    // Single source of truth for world -> viewport `.topLeading` transform:
    //   viewportPoint = worldPoint * scale + offset
    @State private var scale: CGFloat = 0.85
    @State private var offset: CGSize = .zero
    @State private var lineageReveal: CGFloat = 1.0
    @State private var hasFittedInitial: Bool = false

    // Non-observable reference scratch box for 120Hz continuous gesture tracking (zero extra SwiftUI invalidations)
    @State private var gesture = TypeclassGestureScratchBox()

    private let minZoomLimit: CGFloat = 0.35
    private let maxZoomLimit: CGFloat = 2.40

    private func dockMetrics(for viewport: CGSize) -> (topInset: CGFloat, bottomInset: CGFloat, sideInset: CGFloat) {
        if viewport.width >= 660 {
            return (topInset: 18, bottomInset: 122, sideInset: 22)
        } else {
            return (topInset: 18, bottomInset: 184, sideInset: 16)
        }
    }

    private func usableCenter(for viewport: CGSize) -> CGPoint {
        let m = dockMetrics(for: viewport)
        let cy = m.topInset + max(120, viewport.height - m.topInset - m.bottomInset) * 0.5
        return CGPoint(x: viewport.width * 0.5, y: cy)
    }

    private func minZoom(for viewport: CGSize) -> CGFloat {
        let fit = computeFitScale(for: viewport)
        return min(minZoomLimit, max(0.28, fit * 0.78))
    }

    private func fitOffset(for viewport: CGSize, scale targetScale: CGFloat) -> CGSize {
        let center = usableCenter(for: viewport)
        return CGSize(
            width: center.x - layout.canvasSize.width * 0.5 * targetScale,
            height: center.y - layout.canvasSize.height * 0.5 * targetScale
        )
    }

    private func setImmediate(_ updates: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, updates)
    }

    private func ensureInitialized(for viewport: CGSize) {
        guard !hasFittedInitial, viewport.width > 40, viewport.height > 40 else { return }
        let initialScale = computeFitScale(for: viewport)
        let initialOffset = fitOffset(for: viewport, scale: initialScale)
        setImmediate {
            scale = initialScale
            offset = initialOffset
            hasFittedInitial = true
        }
        updateZoomHUD(for: initialScale)
    }

    private func updateZoomHUD(for targetScale: CGFloat) {
        guard targetScale.isFinite else { return }
        let clamped = min(max(targetScale, 0.25), 3.0)
        let pct = Int((clamped * 100).rounded())
        if cameraHUD.zoomPercent != pct {
            cameraHUD.zoomPercent = pct
        }
    }

    private func sanitizedSize(_ raw: CGSize) -> CGSize {
        CGSize(
            width: raw.width.isFinite ? max(raw.width, 0) : 0,
            height: raw.height.isFinite ? max(raw.height, 0) : 0
        )
    }

    private func sanitizedScale(_ raw: CGFloat) -> CGFloat {
        guard raw.isFinite else { return 0.78 }
        return min(max(raw, 0.25), maxZoomLimit)
    }

    private func sanitizedOffset(_ raw: CGSize) -> CGSize {
        CGSize(
            width: raw.width.isFinite ? min(max(raw.width, -20_000), 20_000) : 0,
            height: raw.height.isFinite ? min(max(raw.height, -20_000), 20_000) : 0
        )
    }

    var body: some View {
        GeometryReader { geo in
            let viewport = sanitizedSize(geo.size)
            let minZ = minZoom(for: viewport)
            // Frame 0 uses computed dock-aware fit immediately so there is ZERO initial jump
            let effectiveScale = sanitizedScale(hasFittedInitial ? scale : computeFitScale(for: viewport))
            let effectiveOffset = sanitizedOffset(hasFittedInitial ? offset : fitOffset(for: viewport, scale: effectiveScale))

            let spatialTapGesture = SpatialTapGesture(count: 1, coordinateSpace: .local)
                .onEnded { value in
                    handleSpatialTap(
                        at: value.location,
                        viewport: viewport,
                        currentScale: effectiveScale,
                        currentOffset: effectiveOffset
                    )
                }

            let dragGesture = DragGesture(minimumDistance: 5, coordinateSpace: .local)
                .onChanged { value in
                    ensureInitialized(for: viewport)
                    gesture.userHasManuallyTransformed = true
                    gesture.currentDragTranslation = value.translation

                    if !gesture.isDragging {
                        gesture.isDragging = true
                        gesture.dragStartOffset = offset
                        gesture.dragStartTranslation = .zero
                        if gesture.isPinching {
                            gesture.pinchStartDragTranslation = value.translation
                        }
                    }

                    setImmediate {
                        if gesture.isPinching {
                            applyPinchTransform(
                                magnification: gesture.currentPinchMagnification,
                                startAnchor: gesture.currentPinchAnchorUnit,
                                viewport: viewport,
                                minZ: minZ
                            )
                        } else {
                            let dx = value.translation.width - gesture.dragStartTranslation.width
                            let dy = value.translation.height - gesture.dragStartTranslation.height
                            let candidate = CGSize(
                                width: gesture.dragStartOffset.width + dx,
                                height: gesture.dragStartOffset.height + dy
                            )
                            offset = rubberBandedOffset(candidate, scale: scale, viewport: viewport)
                        }
                    }
                }
                .onEnded { value in
                    gesture.lastGestureEndTimestamp = CACurrentMediaTime()
                    let wasPinching = gesture.isPinching
                    gesture.isDragging = false

                    if wasPinching {
                        let panDx = value.translation.width - gesture.pinchStartDragTranslation.width
                        let panDy = value.translation.height - gesture.pinchStartDragTranslation.height
                        gesture.accumulatedPinchPan = CGSize(
                            width: gesture.accumulatedPinchPan.width + panDx,
                            height: gesture.accumulatedPinchPan.height + panDy
                        )
                        gesture.pinchStartDragTranslation = .zero
                        gesture.currentDragTranslation = .zero
                        gesture.dragStartTranslation = .zero
                        return
                    }

                    let dx = value.translation.width - gesture.dragStartTranslation.width
                    let dy = value.translation.height - gesture.dragStartTranslation.height
                    let releaseRaw = CGSize(
                        width: gesture.dragStartOffset.width + dx,
                        height: gesture.dragStartOffset.height + dy
                    )
                    let releaseOffset = rubberBandedOffset(releaseRaw, scale: scale, viewport: viewport)
                    gesture.currentDragTranslation = .zero
                    gesture.dragStartTranslation = .zero

                    // Natural damped inertial deceleration from predictedEndTranslation - translation
                    let rawMomentumX = value.predictedEndTranslation.width - value.translation.width
                    let rawMomentumY = value.predictedEndTranslation.height - value.translation.height
                    let momentumFactor: CGFloat = 0.42
                    let maxMomentum: CGFloat = 280
                    let momentumX = min(max(rawMomentumX * momentumFactor, -maxMomentum), maxMomentum)
                    let momentumY = min(max(rawMomentumY * momentumFactor, -maxMomentum), maxMomentum)

                    let projected = CGSize(
                        width: releaseOffset.width + momentumX,
                        height: releaseOffset.height + momentumY
                    )
                    let finalOffset = clampedOffset(projected, scale: scale, viewport: viewport)
                    let needsSettle = hypot(finalOffset.width - releaseOffset.width, finalOffset.height - releaseOffset.height) > 0.5

                    if reduceMotion || !needsSettle {
                        setImmediate {
                            offset = finalOffset
                        }
                    } else {
                        let deceleration = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.38)
                        withAnimation(deceleration) {
                            offset = finalOffset
                        }
                    }
                }

            let magnifyGesture = MagnifyGesture()
                .onChanged { value in
                    ensureInitialized(for: viewport)
                    gesture.userHasManuallyTransformed = true
                    gesture.currentPinchMagnification = value.magnification
                    gesture.currentPinchAnchorUnit = value.startAnchor

                    if !gesture.isPinching {
                        gesture.isPinching = true
                        gesture.pinchStartScale = scale
                        gesture.pinchStartOffset = offset
                        gesture.accumulatedPinchPan = .zero
                        gesture.pinchStartDragTranslation = gesture.isDragging ? gesture.currentDragTranslation : .zero
                    }

                    setImmediate {
                        applyPinchTransform(
                            magnification: value.magnification,
                            startAnchor: value.startAnchor,
                            viewport: viewport,
                            minZ: minZ
                        )
                    }
                }
                .onEnded { value in
                    gesture.lastGestureEndTimestamp = CACurrentMediaTime()
                    let baseScale = gesture.pinchStartScale
                    let baseOffset = gesture.pinchStartOffset
                    let finalScale = min(max(baseScale * value.magnification, minZ), maxZoomLimit)
                    let scaleRatio = finalScale / max(baseScale, 0.001)
                    let anchor = CGPoint(
                        x: value.startAnchor.x * viewport.width,
                        y: value.startAnchor.y * viewport.height
                    )
                    let activePanDx = gesture.isDragging ? (gesture.currentDragTranslation.width - gesture.pinchStartDragTranslation.width) : 0
                    let activePanDy = gesture.isDragging ? (gesture.currentDragTranslation.height - gesture.pinchStartDragTranslation.height) : 0
                    let totalPanX = gesture.accumulatedPinchPan.width + activePanDx
                    let totalPanY = gesture.accumulatedPinchPan.height + activePanDy

                    let rawEndOffset = CGSize(
                        width: anchor.x - (anchor.x - baseOffset.width) * scaleRatio + totalPanX,
                        height: anchor.y - (anchor.y - baseOffset.height) * scaleRatio + totalPanY
                    )
                    let settledOffset = clampedOffset(rawEndOffset, scale: finalScale, viewport: viewport)

                    gesture.isPinching = false
                    gesture.currentPinchMagnification = 1.0
                    gesture.accumulatedPinchPan = .zero
                    gesture.pinchStartDragTranslation = .zero

                    if gesture.isDragging {
                        // One finger stayed down after pinch: seamlessly re-anchor drag with ZERO jump
                        gesture.dragStartOffset = rawEndOffset
                        gesture.dragStartTranslation = gesture.currentDragTranslation
                        setImmediate {
                            scale = finalScale
                            offset = rawEndOffset
                        }
                        updateZoomHUD(for: finalScale)
                    } else {
                        let applySettle = {
                            scale = finalScale
                            offset = settledOffset
                        }
                        if reduceMotion || settledOffset == rawEndOffset {
                            setImmediate(applySettle)
                        } else {
                            withAnimation(EditorialMotion.snappy, applySettle)
                        }
                        updateZoomHUD(for: finalScale)
                    }
                }

            ZStack(alignment: .topLeading) {
                if viewport.width > 1 && viewport.height > 1 {
                    // Layer 1–4: ONE unified GPU-backed Animatable Retina Canvas (dots + clusters + curves + all 24 nodes)
                    // Wrapped in an isolated leaf so `TypeclassGraphStageView.body` never re-evaluates on tab switch.
                    TypeclassActiveGraphCanvas(
                        cameraScale: effectiveScale,
                        offsetX: effectiveOffset.width,
                        offsetY: effectiveOffset.height,
                        lineageReveal: lineageReveal,
                        layout: layout,
                        selectedNodeId: selectedNodeId,
                        ancestors: ancestors,
                        descendants: descendants,
                        companions: companions,
                        showConceptualEdges: showConceptualEdges,
                        isGraphActive: isGraphActive,
                        fontScale: fontScale,
                        palette: palette,
                        reduceMotion: reduceMotion
                    )
                    .frame(width: viewport.width, height: viewport.height)
                    .allowsHitTesting(false)
                } else {
                    Color.clear
                }
            }
            .frame(width: max(viewport.width, 1), height: max(viewport.height, 1), alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(spatialTapGesture)
            .simultaneousGesture(dragGesture)
            .simultaneousGesture(magnifyGesture)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Haskell Typeclassopedia 代数图谱，共 \(layout.nodes.count) 个类型类节点")
            .accessibilityValue(selectedNodeId.map { "当前选中 \($0)" } ?? "未选中节点")
            .accessibilityHint("轻点节点查看超类与子类谱系，双击节点打开定律与定义，双指缩放或拖动浏览，双击空白恢复全景")
            .onAppear {
                let floored = CGSize(width: floor(viewport.width), height: floor(viewport.height))
                gesture.lastViewportSize = floored
                if floored.width > 40 && floored.height > 40 {
                    hasFittedInitial = true
                    if let pending = cameraRequest {
                        handleCameraRequest(pending, viewport: floored)
                        cameraRequest = nil
                    } else {
                        fitToViewport(floored, animated: false)
                    }
                }
            }
            .onChange(of: selectedNodeId) { _, _ in
                triggerLineageRevealAnimation()
            }
            .onGeometryChange(for: CGSize.self) { proxy in
                CGSize(
                    width: proxy.size.width.isFinite ? floor(max(proxy.size.width, 0)) : 0,
                    height: proxy.size.height.isFinite ? floor(max(proxy.size.height, 0)) : 0
                )
            } action: { newSize in
                guard newSize.width > 40, newSize.height > 40 else { return }
                let previousSize = gesture.lastViewportSize
                guard previousSize != newSize || !hasFittedInitial else { return }
                let wasEmpty = previousSize.width <= 40 || previousSize.height <= 40
                let sizeDelta = abs(newSize.width - previousSize.width) + abs(newSize.height - previousSize.height)
                gesture.lastViewportSize = newSize

                if wasEmpty || !hasFittedInitial {
                    hasFittedInitial = true
                    if let pending = cameraRequest {
                        handleCameraRequest(pending, viewport: newSize)
                        cameraRequest = nil
                    } else {
                        fitToViewport(newSize, animated: false)
                    }
                } else if !gesture.userHasManuallyTransformed && sizeDelta > 20 {
                    fitToViewport(newSize, animated: isGraphActive && store.activeMode == .typeclass)
                } else if previousSize.width > 40 && previousSize.height > 40 {
                    // Keep the world point at viewport center anchored across sidebar/split resizes
                    let oldCenterWorldX = (previousSize.width * 0.5 - offset.width) / max(scale, 0.001)
                    let oldCenterWorldY = (previousSize.height * 0.5 - offset.height) / max(scale, 0.001)
                    let preserved = CGSize(
                        width: newSize.width * 0.5 - oldCenterWorldX * scale,
                        height: newSize.height * 0.5 - oldCenterWorldY * scale
                    )
                    let nextOffset = clampedOffset(preserved, scale: scale, viewport: newSize)
                    if nextOffset != offset {
                        setImmediate {
                            offset = nextOffset
                        }
                    }
                }
            }
            .onChange(of: cameraRequest) { _, request in
                guard let request else { return }
                handleCameraRequest(request, viewport: viewport)
                cameraRequest = nil
            }
        }
    }

    // MARK: - O(1) Spatial Hit-Testing (24 Cached World Rects -> Viewport Space + 6pt Touch Slack)

    private func hitTestNode(
        at viewportPoint: CGPoint,
        cameraScale: CGFloat,
        cameraOffset: CGSize
    ) -> PrecomputedTypeclassNode? {
        guard viewportPoint.x.isFinite, viewportPoint.y.isFinite,
              cameraScale.isFinite, cameraScale >= 0.1,
              cameraOffset.width.isFinite, cameraOffset.height.isFinite else {
            return nil
        }
        let touchSlack: CGFloat = 6.0

        // Check currently selected node first (rendered on top with subtle scale elevation)
        if let selectedId = selectedNodeId, let selectedItem = layout.nodesById[selectedId] {
            let screenRect = CGRect(
                x: selectedItem.rect.minX * cameraScale + cameraOffset.width,
                y: selectedItem.rect.minY * cameraScale + cameraOffset.height,
                width: selectedItem.rect.width * cameraScale,
                height: selectedItem.rect.height * cameraScale
            ).insetBy(dx: -touchSlack, dy: -touchSlack)
            if screenRect.contains(viewportPoint) {
                return selectedItem
            }
        }

        // Check all cached nodes in reverse draw order
        for item in layout.nodes.reversed() {
            let screenRect = CGRect(
                x: item.rect.minX * cameraScale + cameraOffset.width,
                y: item.rect.minY * cameraScale + cameraOffset.height,
                width: item.rect.width * cameraScale,
                height: item.rect.height * cameraScale
            ).insetBy(dx: -touchSlack, dy: -touchSlack)
            if screenRect.contains(viewportPoint) {
                return item
            }
        }
        return nil
    }

    private func handleSpatialTap(
        at location: CGPoint,
        viewport: CGSize,
        currentScale: CGFloat,
        currentOffset: CGSize
    ) {
        let now = CACurrentMediaTime()
        guard !gesture.isDragging, !gesture.isPinching,
              (now - gesture.lastGestureEndTimestamp) > 0.14 else {
            return
        }

        if let hitNode = hitTestNode(at: location, cameraScale: currentScale, cameraOffset: currentOffset) {
            gesture.lastEmptyTapTimestamp = 0
            ensureInitialized(for: viewport)
            onTapNode(hitNode.node.id)
            nudgeCameraIfNodeClipped(hitNode, viewport: viewport)
        } else {
            let isDoubleTapEmpty = (now - gesture.lastEmptyTapTimestamp) <= 0.40
                && hypot(location.x - gesture.lastEmptyTapLocation.x, location.y - gesture.lastEmptyTapLocation.y) <= 44
            if isDoubleTapEmpty {
                gesture.lastEmptyTapTimestamp = 0
                StudioHaptics.selection()
                gesture.userHasManuallyTransformed = false
                fitToViewport(viewport, animated: true)
            } else {
                gesture.lastEmptyTapTimestamp = now
                gesture.lastEmptyTapLocation = location
            }
        }
    }

    /// Gently glides the camera only when a directly tapped node sits near a viewport edge or behind the floating dock.
    private func nudgeCameraIfNodeClipped(_ item: PrecomputedTypeclassNode, viewport: CGSize) {
        guard viewport.width > 40, viewport.height > 40 else { return }
        let m = dockMetrics(for: viewport)
        let safeRect = CGRect(
            x: m.sideInset + 24,
            y: m.topInset + 20,
            width: max(80, viewport.width - (m.sideInset + 24) * 2),
            height: max(80, viewport.height - m.topInset - m.bottomInset - 28)
        )
        let nodeScreenRect = CGRect(
            x: item.rect.minX * scale + offset.width,
            y: item.rect.minY * scale + offset.height,
            width: item.rect.width * scale,
            height: item.rect.height * scale
        )
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        if nodeScreenRect.minX < safeRect.minX {
            dx = safeRect.minX - nodeScreenRect.minX
        } else if nodeScreenRect.maxX > safeRect.maxX {
            dx = safeRect.maxX - nodeScreenRect.maxX
        }
        if nodeScreenRect.minY < safeRect.minY {
            dy = safeRect.minY - nodeScreenRect.minY
        } else if nodeScreenRect.maxY > safeRect.maxY {
            dy = safeRect.maxY - nodeScreenRect.maxY
        }
        guard abs(dx) > 1.0 || abs(dy) > 1.0 else { return }

        gesture.userHasManuallyTransformed = true
        let candidate = CGSize(width: offset.width + dx, height: offset.height + dy)
        let target = clampedOffset(candidate, scale: scale, viewport: viewport)
        if reduceMotion {
            setImmediate { offset = target }
        } else {
            withAnimation(EditorialMotion.smooth) {
                offset = target
            }
        }
    }

    private func triggerLineageRevealAnimation() {
        guard !reduceMotion else {
            setImmediate { lineageReveal = 1.0 }
            return
        }
        gesture.lineageRevealToken &+= 1
        let token = gesture.lineageRevealToken
        setImmediate {
            lineageReveal = 0.18
        }
        Task { @MainActor in
            guard gesture.lineageRevealToken == token else { return }
            withAnimation(EditorialMotion.heroMorph) {
                lineageReveal = 1.0
            }
        }
    }

    private func applyPinchTransform(
        magnification: CGFloat,
        startAnchor: UnitPoint,
        viewport: CGSize,
        minZ: CGFloat
    ) {
        guard magnification.isFinite, magnification > 0.01,
              viewport.width > 1, viewport.height > 1 else { return }
        let baseScale = sanitizedScale(gesture.pinchStartScale)
        let baseOffset = sanitizedOffset(gesture.pinchStartOffset)
        let clampedScale = min(max(baseScale * magnification, max(minZ, 0.25)), maxZoomLimit)
        let scaleRatio = clampedScale / max(baseScale, 0.001)
        let anchorX = startAnchor.x.isFinite ? startAnchor.x * viewport.width : viewport.width * 0.5
        let anchorY = startAnchor.y.isFinite ? startAnchor.y * viewport.height : viewport.height * 0.5
        let anchor = CGPoint(x: anchorX, y: anchorY)
        let activePanDx = gesture.isDragging ? (gesture.currentDragTranslation.width - gesture.pinchStartDragTranslation.width) : 0
        let activePanDy = gesture.isDragging ? (gesture.currentDragTranslation.height - gesture.pinchStartDragTranslation.height) : 0
        let adjustedOffset = sanitizedOffset(CGSize(
            width: anchor.x - (anchor.x - baseOffset.width) * scaleRatio + gesture.accumulatedPinchPan.width + activePanDx,
            height: anchor.y - (anchor.y - baseOffset.height) * scaleRatio + gesture.accumulatedPinchPan.height + activePanDy
        ))
        scale = clampedScale
        offset = adjustedOffset
        updateZoomHUD(for: clampedScale)
    }

    private func computeFitScale(for viewport: CGSize) -> CGFloat {
        guard viewport.width.isFinite, viewport.height.isFinite,
              viewport.width > 40, viewport.height > 40,
              layout.canvasSize.width.isFinite, layout.canvasSize.height.isFinite,
              layout.canvasSize.width > 10, layout.canvasSize.height > 10 else {
            return 0.78
        }
        let metrics = dockMetrics(for: viewport)
        let usableW = max(200, viewport.width - metrics.sideInset * 2)
        let usableH = max(200, viewport.height - metrics.topInset - metrics.bottomInset)
        let sx = usableW / layout.canvasSize.width
        let sy = usableH / layout.canvasSize.height
        let candidate = min(sx, sy)
        guard candidate.isFinite else { return 0.78 }
        return min(max(candidate, 0.40), 1.24)
    }

    private func fitToViewport(_ viewport: CGSize, animated: Bool) {
        let targetScale = computeFitScale(for: viewport)
        let targetOffset = fitOffset(for: viewport, scale: targetScale)
        let apply = {
            scale = targetScale
            offset = targetOffset
        }
        if animated && !reduceMotion {
            withAnimation(EditorialMotion.smooth, apply)
        } else {
            setImmediate(apply)
        }
        updateZoomHUD(for: targetScale)
    }

    private func handleCameraRequest(_ request: GraphCameraRequest, viewport: CGSize) {
        ensureInitialized(for: viewport)
        let minZ = minZoom(for: viewport)

        switch request {
        case .fitToScreen:
            gesture.userHasManuallyTransformed = false
            fitToViewport(viewport, animated: true)

        case .zoomBy(let delta):
            gesture.userHasManuallyTransformed = true
            let nextScale = min(max(scale + delta, minZ), maxZoomLimit)
            let scaleRatio = nextScale / max(scale, 0.001)
            let anchor = usableCenter(for: viewport)
            let anchoredOffset = CGSize(
                width: anchor.x - (anchor.x - offset.width) * scaleRatio,
                height: anchor.y - (anchor.y - offset.height) * scaleRatio
            )
            let clamped = clampedOffset(anchoredOffset, scale: nextScale, viewport: viewport)
            let apply = {
                scale = nextScale
                offset = clamped
            }
            if reduceMotion {
                setImmediate(apply)
            } else {
                withAnimation(EditorialMotion.snappy, apply)
            }
            updateZoomHUD(for: nextScale)

        case .focusNode(let nodeId):
            guard let target = layout.nodesById[nodeId] else { return }
            gesture.userHasManuallyTransformed = true
            let fitScale = computeFitScale(for: viewport)
            let focusScale = min(max(max(scale, fitScale * 1.22), 0.94), 1.32)
            let destX = viewport.width * 0.5
            // When the 0.64 spatial sheet is open, frame the focused node in the open upper 36% sky
            let destY: CGFloat = isDetailSheetOpen
                ? viewport.height * 0.22
                : usableCenter(for: viewport).y
            let rawTarget = CGSize(
                width: destX - target.center.x * focusScale,
                height: destY - target.center.y * focusScale
            )
            let targetOffset = clampedOffset(rawTarget, scale: focusScale, viewport: viewport)
            let apply = {
                scale = focusScale
                offset = targetOffset
            }
            if reduceMotion {
                setImmediate(apply)
            } else {
                withAnimation(EditorialMotion.smooth, apply)
            }
            updateZoomHUD(for: focusScale)
        }
    }

    private func offsetBounds(scale targetScale: CGFloat, viewport: CGSize) -> (minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat) {
        let scaledW = layout.canvasSize.width * targetScale
        let scaledH = layout.canvasSize.height * targetScale
        let m = dockMetrics(for: viewport)

        // Keep at least a generous portion of the graph reachable while allowing any edge node to center cleanly
        let minVisibleX = min(max(140, viewport.width * 0.28), 240)
        let minVisibleTop = max(110, m.topInset + 84)
        let minVisibleBottom = max(140, m.bottomInset + 64)

        var minTx = minVisibleX - scaledW
        var maxTx = viewport.width - minVisibleX
        if minTx > maxTx {
            let centerTx = (viewport.width - scaledW) * 0.5
            minTx = centerTx
            maxTx = centerTx
        }

        var minTy = minVisibleTop - scaledH
        var maxTy = viewport.height - minVisibleBottom
        if minTy > maxTy {
            let centerTy = usableCenter(for: viewport).y - scaledH * 0.5
            minTy = centerTy
            maxTy = centerTy
        }

        return (minTx, maxTx, minTy, maxTy)
    }

    private func clampedOffset(_ proposed: CGSize, scale targetScale: CGFloat, viewport: CGSize) -> CGSize {
        guard viewport.width > 40, viewport.height > 40 else { return proposed }
        let b = offsetBounds(scale: targetScale, viewport: viewport)
        return CGSize(
            width: min(max(proposed.width, b.minX), b.maxX),
            height: min(max(proposed.height, b.minY), b.maxY)
        )
    }

    /// Strict 1:1 tracking inside bounds; gentle Apple-native 0.30× rubber-band resistance only past world bounds.
    private func rubberBandedOffset(_ proposed: CGSize, scale targetScale: CGFloat, viewport: CGSize) -> CGSize {
        guard viewport.width > 40, viewport.height > 40 else { return proposed }
        let b = offsetBounds(scale: targetScale, viewport: viewport)
        return CGSize(
            width: rubberBand(proposed.width, min: b.minX, max: b.maxX),
            height: rubberBand(proposed.height, min: b.minY, max: b.maxY)
        )
    }

    private func rubberBand(_ value: CGFloat, min minVal: CGFloat, max maxVal: CGFloat) -> CGFloat {
        if value < minVal {
            return minVal - (minVal - value) * 0.30
        }
        if value > maxVal {
            return maxVal + (value - maxVal) * 0.30
        }
        return value
    }
}

// MARK: - Thread-Safe 120Hz Canvas Geometry & Typography Metrics Cache

/// Caches batched world-space dependency edge `Path`s (rebuilt only on layout/selection change, never on pan/zoom)
/// and per-string monospaced unit glyph metrics (measured once at 20pt so every 120Hz frame resolves text ONCE
/// with zero `measure()` calls and zero double-resolve overflow retries).
private final class TypeclassCanvasRenderCache: @unchecked Sendable {
    static let shared = TypeclassCanvasRenderCache()

    struct UnitTextMetrics {
        let widthPerPt: CGFloat
        let heightPerPt: CGFloat
    }

    struct EdgeLabelSpec {
        let text: String
        let worldPoint: CGPoint
    }

    struct BatchedWorldEdgeGeometry {
        let dimmedSuperCurves: Path
        let dimmedSuperArrows: Path
        let dimmedConceptCurves: Path
        let dimmedConceptArrows: Path
        let dimmedLabels: [EdgeLabelSpec]

        let ancestorCurves: Path
        let ancestorArrows: Path
        let ancestorLabels: [EdgeLabelSpec]

        let descendantCurves: Path
        let descendantArrows: Path
        let descendantLabels: [EdgeLabelSpec]

        let conceptualActiveCurves: Path
        let conceptualActiveArrows: Path
        let conceptualActiveLabels: [EdgeLabelSpec]
    }

    private let lock = NSLock()
    private var edgeBatchCache: [String: BatchedWorldEdgeGeometry] = [:]
    private var monospacedMetricsCache: [String: UnitTextMetrics] = [:]

    private init() {}

    func batchedEdges(
        key: String,
        builder: () -> BatchedWorldEdgeGeometry
    ) -> BatchedWorldEdgeGeometry {
        lock.lock()
        if let cached = edgeBatchCache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let built = builder()

        lock.lock()
        if edgeBatchCache.count >= 40 {
            edgeBatchCache.removeAll(keepingCapacity: true)
        }
        edgeBatchCache[key] = built
        lock.unlock()
        return built
    }

    func monospacedUnitMetrics(
        text: String,
        weight: Font.Weight,
        in context: inout GraphicsContext
    ) -> UnitTextMetrics {
        let weightTag: String
        switch weight {
        case .bold: weightTag = "b"
        case .semibold: weightTag = "sb"
        case .medium: weightTag = "m"
        default: weightTag = "r"
        }
        let cacheKey = "\(weightTag)|\(text)"

        lock.lock()
        if let hit = monospacedMetricsCache[cacheKey] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let referenceSize: CGFloat = 20.0
        let resolved = context.resolve(
            Text(text).font(.system(size: referenceSize, weight: weight, design: .monospaced))
        )
        let measured = resolved.measure(in: CGSize(width: 1200, height: 120))
        let metrics = UnitTextMetrics(
            widthPerPt: max(measured.width / referenceSize, 0.2),
            heightPerPt: max(measured.height / referenceSize, 0.5)
        )

        lock.lock()
        if monospacedMetricsCache.count >= 256 {
            monospacedMetricsCache.removeAll(keepingCapacity: true)
        }
        monospacedMetricsCache[cacheKey] = metrics
        lock.unlock()
        return metrics
    }
}

// MARK: - Unified 120Hz Animatable Retina Vector Graph Canvas (`TypeclassUnifiedGraphCanvas`)

/// Single GPU-backed `Animatable` SwiftUI `Canvas` rendering the entire Typeclassopedia diagram directly
/// in viewport coordinates (`screen = world * cameraScale + offset`):
///   - Layer 1: Infinite world-space architectural drafting dot grid (32pt minor / 128pt major).
///   - Layer 2: Calm monochrome translucent architectural cluster frames + top-left titles.
///   - Layer 3: Cubic Bézier dependency curves, crisp arrowheads & glyph-measured pill labels.
///   - Layer 4: All 24 sculpted monochrome/lineage node cards with crisp vector-resolved typography (sharp at 240% zoom).
private struct TypeclassUnifiedGraphCanvas: View, Animatable {
    var cameraScale: CGFloat
    var offsetX: CGFloat
    var offsetY: CGFloat
    var lineageReveal: CGFloat

    let layout: PrecomputedTypeclassLayout
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let isActive: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let reduceMotion: Bool

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(
                AnimatablePair(cameraScale, lineageReveal),
                AnimatablePair(offsetX, offsetY)
            )
        }
        set {
            cameraScale = newValue.first.first
            lineageReveal = newValue.first.second
            offsetX = newValue.second.first
            offsetY = newValue.second.second
        }
    }

    private static let minorWorldStep: CGFloat = 32.0
    private static let majorMultiplier: Int = 4
    private static let maxGridAxisLines: Int = 160

    private var safeScale: CGFloat {
        guard cameraScale.isFinite else { return 0.78 }
        return min(max(cameraScale, 0.25), 3.0)
    }

    private var safeOffsetX: CGFloat {
        offsetX.isFinite ? min(max(offsetX, -20_000), 20_000) : 0
    }

    private var safeOffsetY: CGFloat {
        offsetY.isFinite ? min(max(offsetY, -20_000), 20_000) : 0
    }

    private var safeLineageReveal: CGFloat {
        guard lineageReveal.isFinite else { return 1.0 }
        return min(max(lineageReveal, 0.0), 1.0)
    }

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            guard isActive,
                  size.width.isFinite, size.height.isFinite,
                  size.width > 1, size.height > 1,
                  cameraScale.isFinite, cameraScale > 0.05,
                  offsetX.isFinite, offsetY.isFinite else { return }
            let viewportBounds = CGRect(origin: .zero, size: size)
            let cullBounds = viewportBounds.insetBy(dx: -64, dy: -64)

            drawDraftingGrid(in: &context, size: size)
            drawClusterFrames(in: &context, cullBounds: cullBounds)
            drawDependencyEdges(in: &context, cullBounds: cullBounds)
            drawNodeCards(in: &context, cullBounds: cullBounds)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Viewport Coordinate Mapping

    @inline(__always)
    private func toScreen(_ pt: CGPoint) -> CGPoint {
        let s = safeScale
        return CGPoint(x: pt.x * s + safeOffsetX, y: pt.y * s + safeOffsetY)
    }

    @inline(__always)
    private func toScreen(_ rect: CGRect) -> CGRect {
        let s = safeScale
        return CGRect(
            x: rect.minX * s + safeOffsetX,
            y: rect.minY * s + safeOffsetY,
            width: rect.width * s,
            height: rect.height * s
        )
    }

    @inline(__always)
    private func isDrawableRect(_ rect: CGRect) -> Bool {
        rect.origin.x.isFinite && rect.origin.y.isFinite &&
            rect.size.width.isFinite && rect.size.height.isFinite &&
            rect.size.width > 0.5 && rect.size.height > 0.5
    }

    // MARK: - Layer 1: World-Space Infinite Architectural Drafting Dot Grid

    private func drawDraftingGrid(in context: inout GraphicsContext, size: CGSize) {
        let scale = safeScale
        let ox = safeOffsetX
        let oy = safeOffsetY
        let screenMinor = Self.minorWorldStep * scale
        let majorWorldStep = Self.minorWorldStep * CGFloat(Self.majorMultiplier)

        // Smoothly fade minor dots when zoomed far out so the grid never aliases or pops
        let minorFade = Double(min(max((screenMinor - 11.0) / 9.0, 0.0), 1.0))

        let baseMinorAlpha: Double = palette.isHighContrast
            ? (palette.isDark ? 0.20 : 0.16)
            : (palette.isDark ? 0.115 : 0.095)
        let baseMajorAlpha: Double = palette.isHighContrast
            ? (palette.isDark ? 0.32 : 0.26)
            : (palette.isDark ? 0.20 : 0.165)

        let minorRadius: CGFloat = 0.85
        let majorRadius: CGFloat = 1.30
        let minorDiameter = minorRadius * 2
        let majorDiameter = majorRadius * 2

        if minorFade > 0.01 {
            let rawStartCol = floor((-ox / scale) / Self.minorWorldStep) - 1
            let rawEndCol = ceil(((size.width - ox) / scale) / Self.minorWorldStep) + 1
            let rawStartRow = floor((-oy / scale) / Self.minorWorldStep) - 1
            let rawEndRow = ceil(((size.height - oy) / scale) / Self.minorWorldStep) + 1

            guard rawStartCol.isFinite, rawEndCol.isFinite,
                  rawStartRow.isFinite, rawEndRow.isFinite,
                  abs(rawStartCol) < 50_000, abs(rawEndCol) < 50_000,
                  abs(rawStartRow) < 50_000, abs(rawEndRow) < 50_000 else { return }

            let startCol = Int(rawStartCol)
            let endCol = min(Int(rawEndCol), startCol + Self.maxGridAxisLines)
            let startRow = Int(rawStartRow)
            let endRow = min(Int(rawEndRow), startRow + Self.maxGridAxisLines)
            guard startCol <= endCol, startRow <= endRow else { return }

            var minorPath = Path()
            var majorPath = Path()

            for col in startCol...endCol {
                let sx = CGFloat(col) * screenMinor + ox
                guard sx >= -4 && sx <= size.width + 4 else { continue }
                let isMajorCol = col.isMultiple(of: Self.majorMultiplier)

                for row in startRow...endRow {
                    let sy = CGFloat(row) * screenMinor + oy
                    guard sy >= -4 && sy <= size.height + 4 else { continue }

                    if isMajorCol && row.isMultiple(of: Self.majorMultiplier) {
                        majorPath.addEllipse(in: CGRect(
                            x: sx - majorRadius,
                            y: sy - majorRadius,
                            width: majorDiameter,
                            height: majorDiameter
                        ))
                    } else {
                        // 1.7pt minor drafting dots use 4-vertex rects (4x faster CGPath tessellation at 120Hz,
                        // visually indistinguishable from 3px Retina ellipses).
                        minorPath.addRect(CGRect(
                            x: sx - minorRadius,
                            y: sy - minorRadius,
                            width: minorDiameter,
                            height: minorDiameter
                        ))
                    }
                }
            }

            context.fill(minorPath, with: .color(palette.ink.opacity(baseMinorAlpha * minorFade)))
            context.fill(majorPath, with: .color(palette.ink.opacity(baseMajorAlpha)))
        } else {
            let screenMajor = majorWorldStep * scale
            let rawStartCol = floor((-ox / scale) / majorWorldStep) - 1
            let rawEndCol = ceil(((size.width - ox) / scale) / majorWorldStep) + 1
            let rawStartRow = floor((-oy / scale) / majorWorldStep) - 1
            let rawEndRow = ceil(((size.height - oy) / scale) / majorWorldStep) + 1

            guard rawStartCol.isFinite, rawEndCol.isFinite,
                  rawStartRow.isFinite, rawEndRow.isFinite,
                  abs(rawStartCol) < 50_000, abs(rawEndCol) < 50_000,
                  abs(rawStartRow) < 50_000, abs(rawEndRow) < 50_000 else { return }

            let startCol = Int(rawStartCol)
            let endCol = min(Int(rawEndCol), startCol + Self.maxGridAxisLines)
            let startRow = Int(rawStartRow)
            let endRow = min(Int(rawEndRow), startRow + Self.maxGridAxisLines)
            guard startCol <= endCol, startRow <= endRow else { return }

            var majorPath = Path()

            for col in startCol...endCol {
                let sx = CGFloat(col) * screenMajor + ox
                guard sx >= -4 && sx <= size.width + 4 else { continue }
                for row in startRow...endRow {
                    let sy = CGFloat(row) * screenMajor + oy
                    guard sy >= -4 && sy <= size.height + 4 else { continue }
                    majorPath.addEllipse(in: CGRect(
                        x: sx - majorRadius,
                        y: sy - majorRadius,
                        width: majorDiameter,
                        height: majorDiameter
                    ))
                }
            }

            context.fill(majorPath, with: .color(palette.ink.opacity(baseMajorAlpha)))
        }
    }

    // MARK: - Layer 2: Calm Monochrome Translucent Architectural Cluster Frames

    private func drawClusterFrames(in context: inout GraphicsContext, cullBounds: CGRect) {
        let scale = safeScale
        let activeClusterId = selectedNodeId.flatMap { layout.nodesById[$0]?.node.cluster }
        let cornerRadius = max(8.0, 18.0 * scale)
        let titleFontSize = min(max(12.5 * scale, 9.5), 22.0)

        for clusterItem in layout.clusters {
            let screenRect = toScreen(clusterItem.rect)
            guard isDrawableRect(screenRect), screenRect.intersects(cullBounds) else { continue }

            let isActiveCluster = activeClusterId == clusterItem.cluster.id
            let framePath = Path(roundedRect: screenRect, cornerRadius: min(cornerRadius, min(screenRect.width, screenRect.height) * 0.5), style: .continuous)

            // Calm monochrome architectural veil letting the drafting dot grid breathe underneath
            let fillOpacity: Double = palette.isDark
                ? (isActiveCluster ? 0.56 : 0.34)
                : (isActiveCluster ? 0.78 : 0.54)

            let borderColor: Color = isActiveCluster
                ? palette.structuralRule.opacity(palette.isDark ? 0.78 : 0.90)
                : palette.hairline.opacity(palette.isHighContrast ? 0.95 : (palette.isDark ? 0.75 : 0.88))

            context.fill(framePath, with: .color(palette.folio.opacity(fillOpacity)))
            context.stroke(
                framePath,
                with: .color(borderColor),
                style: StrokeStyle(lineWidth: isActiveCluster ? max(0.85, 1.0 * scale) : 0.65)
            )

            // Subtle architectural top-left rule tick (Signature Indigo ONLY on active cluster; monochrome neutral elsewhere)
            let tickW = max(2.0, 2.5 * scale)
            let tickH = max(8.5, 12.0 * scale)
            let tickRect = CGRect(
                x: screenRect.minX + 16.0 * scale,
                y: screenRect.minY + 15.5 * scale,
                width: tickW,
                height: tickH
            )
            let tickColor: Color = isActiveCluster
                ? palette.accent.opacity(0.85)
                : palette.mutedInk.opacity(0.42)
            context.fill(Path(roundedRect: tickRect, cornerRadius: tickW * 0.5), with: .color(tickColor))

            // Crisp vector top-left cluster title
            let titleColor: Color = isActiveCluster
                ? palette.ink
                : palette.secondaryInk.opacity(palette.isDark ? 0.72 : 0.78)
            let titleText = Text(clusterItem.cluster.labelZh)
                .font(.system(size: titleFontSize, weight: .semibold, design: .default))
                .foregroundStyle(titleColor)
            context.draw(
                titleText,
                at: CGPoint(
                    x: screenRect.minX + 25.0 * scale,
                    y: screenRect.minY + 21.5 * scale
                ),
                anchor: .leading
            )
        }
    }

    // MARK: - Layer 3: Cubic Bézier Dependency Curves & Crisp Arrowheads

    private enum HighlightEdgeKind {
        case dimmed
        case ancestorChain
        case descendantChain
        case conceptualActive
    }

    private func highlightKind(for item: PrecomputedTypeclassEdge) -> HighlightEdgeKind {
        guard let selectedId = selectedNodeId else { return .dimmed }
        let from = item.edge.from
        let to = item.edge.to

        if item.isSuperclass {
            if (from == selectedId || ancestors.contains(from)) && (to == selectedId || ancestors.contains(to)) {
                return .ancestorChain
            }
            if (from == selectedId || descendants.contains(from)) && (to == selectedId || descendants.contains(to)) {
                return .descendantChain
            }
            return .dimmed
        } else {
            if from == selectedId || to == selectedId {
                return .conceptualActive
            }
            return .dimmed
        }
    }

    private static func appendWorldCurve(of item: PrecomputedTypeclassEdge, to path: inout Path) {
        path.move(to: item.start)
        path.addCurve(to: item.end, control1: item.control1, control2: item.control2)
    }

    private static func appendWorldArrow(of item: PrecomputedTypeclassEdge, to path: inout Path) {
        path.move(to: item.arrowTip)
        path.addLine(to: item.arrowLeft)
        path.addLine(to: item.arrowRight)
        path.closeSubpath()
    }

    private func buildBatchedWorldEdges() -> TypeclassCanvasRenderCache.BatchedWorldEdgeGeometry {
        var dimmedSuperCurves = Path()
        var dimmedSuperArrows = Path()
        var dimmedConceptCurves = Path()
        var dimmedConceptArrows = Path()
        var dimmedLabels: [TypeclassCanvasRenderCache.EdgeLabelSpec] = []

        var ancestorCurves = Path()
        var ancestorArrows = Path()
        var ancestorLabels: [TypeclassCanvasRenderCache.EdgeLabelSpec] = []

        var descendantCurves = Path()
        var descendantArrows = Path()
        var descendantLabels: [TypeclassCanvasRenderCache.EdgeLabelSpec] = []

        var conceptualActiveCurves = Path()
        var conceptualActiveArrows = Path()
        var conceptualActiveLabels: [TypeclassCanvasRenderCache.EdgeLabelSpec] = []

        for item in layout.edges {
            if !item.isSuperclass && !showConceptualEdges { continue }

            switch highlightKind(for: item) {
            case .dimmed:
                if item.isSuperclass {
                    Self.appendWorldCurve(of: item, to: &dimmedSuperCurves)
                    Self.appendWorldArrow(of: item, to: &dimmedSuperArrows)
                } else {
                    Self.appendWorldCurve(of: item, to: &dimmedConceptCurves)
                    Self.appendWorldArrow(of: item, to: &dimmedConceptArrows)
                }
                if let label = item.labelText, let pt = item.labelCenter {
                    dimmedLabels.append(.init(text: label, worldPoint: pt))
                }

            case .ancestorChain:
                Self.appendWorldCurve(of: item, to: &ancestorCurves)
                Self.appendWorldArrow(of: item, to: &ancestorArrows)
                if let label = item.labelText, let pt = item.labelCenter {
                    ancestorLabels.append(.init(text: label, worldPoint: pt))
                }

            case .descendantChain:
                Self.appendWorldCurve(of: item, to: &descendantCurves)
                Self.appendWorldArrow(of: item, to: &descendantArrows)
                if let label = item.labelText, let pt = item.labelCenter {
                    descendantLabels.append(.init(text: label, worldPoint: pt))
                }

            case .conceptualActive:
                Self.appendWorldCurve(of: item, to: &conceptualActiveCurves)
                Self.appendWorldArrow(of: item, to: &conceptualActiveArrows)
                if let label = item.labelText, let pt = item.labelCenter {
                    conceptualActiveLabels.append(.init(text: label, worldPoint: pt))
                }
            }
        }

        return TypeclassCanvasRenderCache.BatchedWorldEdgeGeometry(
            dimmedSuperCurves: dimmedSuperCurves,
            dimmedSuperArrows: dimmedSuperArrows,
            dimmedConceptCurves: dimmedConceptCurves,
            dimmedConceptArrows: dimmedConceptArrows,
            dimmedLabels: dimmedLabels,
            ancestorCurves: ancestorCurves,
            ancestorArrows: ancestorArrows,
            ancestorLabels: ancestorLabels,
            descendantCurves: descendantCurves,
            descendantArrows: descendantArrows,
            descendantLabels: descendantLabels,
            conceptualActiveCurves: conceptualActiveCurves,
            conceptualActiveArrows: conceptualActiveArrows,
            conceptualActiveLabels: conceptualActiveLabels
        )
    }

    private func drawDependencyEdges(in context: inout GraphicsContext, cullBounds: CGRect) {
        let scale = safeScale
        let invScale = 1.0 / scale
        let hasFocus = selectedNodeId != nil
        let showMutedLabels = !hasFocus && scale >= 0.90
        let reveal = Double(reduceMotion ? 1.0 : safeLineageReveal)
        let beamAlpha = 0.25 + 0.75 * reveal
        let strokeAlpha = 0.58 + 0.42 * reveal

        let batchKey = "\(layout.layoutKey)|\(selectedNodeId ?? "none")|\(showConceptualEdges ? 1 : 0)"
        let batch = TypeclassCanvasRenderCache.shared.batchedEdges(key: batchKey) {
            buildBatchedWorldEdges()
        }

        // Transform a copy of `GraphicsContext` once into world space so cached combined `Path`s
        // draw in a handful of GPU submissions with ZERO per-edge Path allocations on 120Hz pan/zoom.
        var worldCtx = context
        worldCtx.translateBy(x: safeOffsetX, y: safeOffsetY)
        worldCtx.scaleBy(x: scale, y: scale)

        // Pass 1: Batched calm monochrome peripheral dependency edges & arrowheads
        let dimmedSuperWidth = max(0.85, min(1.6, 1.15 * scale)) * invScale
        let dimmedConceptWidth = max(0.75, min(1.3, 0.95 * scale)) * invScale
        let dimmedDash: [CGFloat] = [max(3.0, 4.5 * scale) * invScale, max(2.5, 3.8 * scale) * invScale]

        if !batch.dimmedSuperCurves.isEmpty {
            let superColor = palette.structuralRule.opacity(
                hasFocus ? (palette.isDark ? 0.24 : 0.36) : (palette.isDark ? 0.48 : 0.54)
            )
            worldCtx.stroke(
                batch.dimmedSuperCurves,
                with: .color(superColor),
                style: StrokeStyle(lineWidth: dimmedSuperWidth, lineCap: .round, lineJoin: .round)
            )
            worldCtx.fill(batch.dimmedSuperArrows, with: .color(superColor))
        }

        if !batch.dimmedConceptCurves.isEmpty {
            let conceptColor = palette.mutedInk.opacity(hasFocus ? 0.14 : 0.30)
            worldCtx.stroke(
                batch.dimmedConceptCurves,
                with: .color(conceptColor),
                style: StrokeStyle(lineWidth: dimmedConceptWidth, lineCap: .round, lineJoin: .round, dash: dimmedDash)
            )
            worldCtx.fill(batch.dimmedConceptArrows, with: .color(conceptColor))
        }

        if showMutedLabels {
            for spec in batch.dimmedLabels {
                let pt = toScreen(spec.worldPoint)
                guard cullBounds.contains(pt) else { continue }
                drawEdgeLabel(
                    spec.text,
                    at: pt,
                    textColor: palette.secondaryInk,
                    borderColor: palette.hairline,
                    isHighlighted: false,
                    in: &context
                )
            }
        }

        // Pass 2: Batched luminous active lineage spine on top (at most 2 disciplined hues: Indigo superclasses, Muted Sage subclasses; quiet monochrome conceptual curves)
        let activeSuperWidth = max(1.8, min(2.35, 2.0 * scale)) * invScale
        let activeConceptWidth = max(1.3, min(1.9, 1.55 * scale)) * invScale
        let activeBeamWidth = max(4.5, min(8.8, 6.2 * scale)) * invScale
        let activeConceptBeamWidth = max(3.5, 4.4 * scale) * invScale
        let activeDash: [CGFloat] = [max(4.0, 5.5 * scale) * invScale, max(3.0, 4.0 * scale) * invScale]

        if !batch.ancestorCurves.isEmpty {
            let color = palette.accent
            worldCtx.stroke(
                batch.ancestorCurves,
                with: .color(color.opacity((palette.isDark ? 0.22 : 0.13) * beamAlpha)),
                style: StrokeStyle(lineWidth: activeBeamWidth, lineCap: .round, lineJoin: .round)
            )
            worldCtx.stroke(
                batch.ancestorCurves,
                with: .color(color.opacity(strokeAlpha)),
                style: StrokeStyle(lineWidth: activeSuperWidth, lineCap: .round, lineJoin: .round)
            )
            worldCtx.fill(batch.ancestorArrows, with: .color(color.opacity(strokeAlpha)))

            for spec in batch.ancestorLabels {
                let pt = toScreen(spec.worldPoint)
                guard cullBounds.contains(pt) else { continue }
                drawEdgeLabel(
                    spec.text,
                    at: pt,
                    textColor: color,
                    borderColor: color.opacity(0.45),
                    isHighlighted: true,
                    in: &context
                )
            }
        }

        if !batch.descendantCurves.isEmpty {
            let color = palette.jade
            worldCtx.stroke(
                batch.descendantCurves,
                with: .color(color.opacity((palette.isDark ? 0.20 : 0.12) * beamAlpha)),
                style: StrokeStyle(lineWidth: activeBeamWidth, lineCap: .round, lineJoin: .round)
            )
            worldCtx.stroke(
                batch.descendantCurves,
                with: .color(color.opacity(strokeAlpha)),
                style: StrokeStyle(lineWidth: activeSuperWidth, lineCap: .round, lineJoin: .round)
            )
            worldCtx.fill(batch.descendantArrows, with: .color(color.opacity(strokeAlpha)))

            for spec in batch.descendantLabels {
                let pt = toScreen(spec.worldPoint)
                guard cullBounds.contains(pt) else { continue }
                drawEdgeLabel(
                    spec.text,
                    at: pt,
                    textColor: color,
                    borderColor: color.opacity(0.45),
                    isHighlighted: true,
                    in: &context
                )
            }
        }

        if !batch.conceptualActiveCurves.isEmpty {
            let mono = palette.secondaryInk
            worldCtx.stroke(
                batch.conceptualActiveCurves,
                with: .color(mono.opacity((palette.isDark ? 0.14 : 0.09) * beamAlpha)),
                style: StrokeStyle(lineWidth: activeConceptBeamWidth, lineCap: .round, lineJoin: .round)
            )
            worldCtx.stroke(
                batch.conceptualActiveCurves,
                with: .color(mono.opacity(0.84 * strokeAlpha)),
                style: StrokeStyle(lineWidth: activeConceptWidth, lineCap: .round, lineJoin: .round, dash: activeDash)
            )
            worldCtx.fill(batch.conceptualActiveArrows, with: .color(mono.opacity(0.84 * strokeAlpha)))

            for spec in batch.conceptualActiveLabels {
                let pt = toScreen(spec.worldPoint)
                guard cullBounds.contains(pt) else { continue }
                drawEdgeLabel(
                    spec.text,
                    at: pt,
                    textColor: palette.secondaryInk,
                    borderColor: palette.structuralRule,
                    isHighlighted: true,
                    in: &context
                )
            }
        }
    }

    private func drawEdgeLabel(
        _ label: String,
        at point: CGPoint,
        textColor: Color,
        borderColor: Color,
        isHighlighted: Bool,
        in context: inout GraphicsContext
    ) {
        guard point.x.isFinite, point.y.isFinite else { return }
        let scale = safeScale
        let labelFontSize = min(max(9.8 * scale, 8.0), 16.0)
        let weight: Font.Weight = isHighlighted ? .semibold : .medium
        let unit = TypeclassCanvasRenderCache.shared.monospacedUnitMetrics(
            text: label,
            weight: weight,
            in: &context
        )
        let measuredW = unit.widthPerPt * labelFontSize * 1.02
        let measuredH = unit.heightPerPt * labelFontSize

        let padH = max(6.0, 7.5 * scale)
        let padV = max(2.5, 3.2 * scale)
        let pillW = measuredW + padH * 2
        let pillH = measuredH + padV * 2
        let pillRect = CGRect(
            x: point.x - pillW * 0.5,
            y: point.y - pillH * 0.5,
            width: pillW,
            height: pillH
        )
        guard isDrawableRect(pillRect) else { return }
        let pillPath = Path(roundedRect: pillRect, cornerRadius: pillH * 0.5)
        context.fill(pillPath, with: .color(palette.elevatedSurface.opacity(isHighlighted ? 0.96 : 0.88)))
        context.stroke(
            pillPath,
            with: .color(borderColor),
            style: StrokeStyle(lineWidth: isHighlighted ? 0.85 : 0.5)
        )
        let text = Text(label)
            .font(.system(size: labelFontSize, weight: weight, design: .monospaced))
            .foregroundStyle(textColor)
        context.draw(text, at: point, anchor: .center)
    }

    // MARK: - Layer 4: All 24 Sculpted Monochrome & Lineage Node Cards (Vector-Resolved Text)

    private func nodeRole(for nodeId: String) -> GraphNodeRole {
        if nodeId == selectedNodeId { return .selected }
        if ancestors.contains(nodeId) { return .ancestor }
        if descendants.contains(nodeId) { return .descendant }
        if companions.contains(nodeId) { return .companion }
        return .neutral
    }

    private var baseTitleFontSize: CGFloat {
        switch fontScale {
        case .compact: return 13.0
        case .standard: return 13.8
        case .large: return 14.6
        }
    }

    private var baseKindFontSize: CGFloat {
        switch fontScale {
        case .compact: return 9.5
        case .standard: return 10.0
        case .large: return 10.8
        }
    }

    private func drawNodeCards(in context: inout GraphicsContext, cullBounds: CGRect) {
        let scale = safeScale
        let hasSelection = selectedNodeId != nil
        let reveal = reduceMotion ? 1.0 : safeLineageReveal

        // Draw peripheral nodes first, active lineage next, and selected node last on top (zero-allocation role buckets)
        for passRole in GraphNodeRole.allCases {
            for item in layout.nodes {
                let role = nodeRole(for: item.node.id)
                guard role == passRole else { continue }

                let baseScreenRect = toScreen(item.rect)
                guard isDrawableRect(baseScreenRect), baseScreenRect.intersects(cullBounds) else { continue }
            let cardScale: CGFloat = (role == .selected && !reduceMotion) ? (1.0 + 0.036 * reveal) : 1.0
            let cardRect: CGRect = {
                guard cardScale != 1.0 else { return baseScreenRect }
                let newW = baseScreenRect.width * cardScale
                let newH = baseScreenRect.height * cardScale
                return CGRect(
                    x: baseScreenRect.midX - newW * 0.5,
                    y: baseScreenRect.midY - newH * 0.5,
                    width: newW,
                    height: newH
                )
            }()
            guard isDrawableRect(cardRect) else { continue }

            let effectiveScale = scale * cardScale
            let cornerRadius = min(max(6.5, 11.5 * effectiveScale), min(cardRect.width, cardRect.height) * 0.5)
            let cardPath = Path(roundedRect: cardRect, cornerRadius: cornerRadius, style: .continuous)

            switch role {
            case .selected:
                // Refined Signature Indigo outer focus halo ring
                let haloInset = -3.6 * effectiveScale
                let haloRect = cardRect.insetBy(dx: haloInset, dy: haloInset)
                let haloPath = Path(roundedRect: haloRect, cornerRadius: cornerRadius + 3.2 * effectiveScale, style: .continuous)
                context.stroke(
                    haloPath,
                    with: .color(palette.accent.opacity((palette.isDark ? 0.42 : 0.28) * Double(reveal))),
                    style: StrokeStyle(lineWidth: max(1.4, min(2.6, 2.0 * effectiveScale)))
                )

                // Bold Signature Studio Indigo fill
                context.fill(cardPath, with: .color(palette.accent))
                context.stroke(
                    cardPath,
                    with: .color(palette.isDark ? Color.white.opacity(0.24) : palette.accentDeep.opacity(0.35)),
                    style: StrokeStyle(lineWidth: max(0.95, 1.2 * effectiveScale))
                )

            case .ancestor:
                context.fill(cardPath, with: .color(palette.elevatedSurface))
                context.fill(cardPath, with: .color(palette.accentTint.opacity(palette.isDark ? 0.55 : 0.48)))
                context.stroke(
                    cardPath,
                    with: .color(palette.accent.opacity(palette.isDark ? 0.80 : 0.74)),
                    style: StrokeStyle(lineWidth: max(1.25, min(1.85, 1.45 * effectiveScale)))
                )

            case .descendant:
                context.fill(cardPath, with: .color(palette.elevatedSurface))
                context.fill(cardPath, with: .color(palette.jadeTint.opacity(palette.isDark ? 0.52 : 0.45)))
                context.stroke(
                    cardPath,
                    with: .color(palette.jade.opacity(palette.isDark ? 0.76 : 0.70)),
                    style: StrokeStyle(lineWidth: max(1.2, min(1.8, 1.35 * effectiveScale)))
                )

            case .companion:
                context.fill(cardPath, with: .color(palette.elevatedSurface))
                context.stroke(
                    cardPath,
                    with: .color(palette.secondaryInk.opacity(palette.isDark ? 0.62 : 0.54)),
                    style: StrokeStyle(lineWidth: max(1.05, min(1.6, 1.2 * effectiveScale)))
                )

            case .neutral:
                // Calm opaque architectural neutral surface with disciplined recessed opacity hierarchy
                let fillColor: Color = hasSelection
                    ? (palette.isDark ? palette.folio.opacity(0.94) : palette.elevatedSurface.opacity(0.94))
                    : palette.elevatedSurface
                let strokeColor: Color = palette.structuralRule.opacity(
                    hasSelection
                        ? (palette.isHighContrast ? 0.62 : (palette.isDark ? 0.44 : 0.54))
                        : (palette.isHighContrast ? 0.88 : 0.72)
                )
                context.fill(cardPath, with: .color(fillColor))
                context.stroke(
                    cardPath,
                    with: .color(strokeColor),
                    style: StrokeStyle(lineWidth: max(0.65, 0.75 * effectiveScale))
                )
            }

            // Crisp left accent notch ONLY on active & lineage nodes (zero decorative color bars on peripheral nodes)
            let hasNotch = role != .neutral
            let notchW = max(2.2, 3.0 * effectiveScale)
            let notchH = min(cardRect.height * 0.52, 28.0 * effectiveScale)
            let padLeft = (hasNotch ? 9.5 : 11.5) * effectiveScale
            let padRight = 9.5 * effectiveScale
            let notchGap = 7.0 * effectiveScale

            if hasNotch {
                let notchColor: Color = {
                    switch role {
                    case .selected: return palette.accentForeground.opacity(0.88)
                    case .ancestor: return palette.accent
                    case .descendant: return palette.jade
                    case .companion: return palette.secondaryInk.opacity(0.75)
                    case .neutral: return .clear
                    }
                }()
                let notchRect = CGRect(
                    x: cardRect.minX + padLeft,
                    y: cardRect.midY - notchH * 0.5,
                    width: notchW,
                    height: notchH
                )
                context.fill(
                    Path(roundedRect: notchRect, cornerRadius: notchW * 0.5),
                    with: .color(notchColor)
                )
            }

            let textLeft = cardRect.minX + padLeft + (hasNotch ? (notchW + notchGap) : 0)
            let textRight = cardRect.maxX - padRight
            let availableWidth = max(24.0, textRight - textLeft)

            // Optional minimal relation micro-tag on top-right of lineage nodes when zoom >= 0.62
            let roleTagSpec: (label: String, fg: Color, bg: Color)? = {
                guard effectiveScale >= 0.62 else { return nil }
                switch role {
                case .ancestor: return ("超类", palette.accent, palette.accentTint)
                case .descendant: return ("子类", palette.jade, palette.jadeTint)
                case .companion: return ("关联", palette.secondaryInk, palette.linen)
                case .selected, .neutral: return nil
                }
            }()

            var reservedTagWidth: CGFloat = 0
            var tagFontSize: CGFloat = 0
            var tagPillSize: CGSize = .zero

            if let spec = roleTagSpec {
                tagFontSize = max(7.2, 8.4 * effectiveScale)
                let tagUnit = TypeclassCanvasRenderCache.shared.monospacedUnitMetrics(
                    text: spec.label,
                    weight: .semibold,
                    in: &context
                )
                let pillW = tagUnit.widthPerPt * tagFontSize * 1.02 + 8.5 * effectiveScale
                let pillH = tagUnit.heightPerPt * tagFontSize + 3.2 * effectiveScale
                tagPillSize = CGSize(width: pillW, height: pillH)
                reservedTagWidth = pillW + 4.0 * effectiveScale
            }

            // Cached unit-metric width fitting: resolves each node title ONCE per 120Hz frame with ZERO measure() calls
            let titleColor: Color = {
                switch role {
                case .selected: return palette.accentForeground
                case .ancestor, .descendant, .companion: return palette.ink
                case .neutral:
                    return hasSelection
                        ? palette.ink.opacity(palette.isHighContrast ? 0.74 : (palette.isDark ? 0.56 : 0.58))
                        : palette.ink
                }
            }()
            let titleMaxWidth = max(20.0, availableWidth - reservedTagWidth)
            let desiredTitleSize = min(max(baseTitleFontSize * effectiveScale, 6.0), 48.0)
            let titleWeight: Font.Weight = role == .selected ? .bold : .semibold

            let titleUnit = TypeclassCanvasRenderCache.shared.monospacedUnitMetrics(
                text: item.node.id,
                weight: titleWeight,
                in: &context
            )
            let measuredTitleWidth = titleUnit.widthPerPt * desiredTitleSize
            let fittedTitleSize: CGFloat = measuredTitleWidth > titleMaxWidth
                ? max(6.0, desiredTitleSize * max(0.68, (titleMaxWidth / max(measuredTitleWidth, 1)) * 0.975))
                : desiredTitleSize
            let titleHeight = titleUnit.heightPerPt * fittedTitleSize

            // Cached unit-metric kind fitting: resolves ONCE per 120Hz frame with ZERO measure() calls
            let kindColor: Color = {
                switch role {
                case .selected: return palette.accentForeground.opacity(0.86)
                case .ancestor, .descendant: return palette.secondaryInk
                case .companion: return palette.mutedInk
                case .neutral:
                    return hasSelection
                        ? palette.mutedInk.opacity(palette.isHighContrast ? 0.68 : (palette.isDark ? 0.50 : 0.54))
                        : palette.mutedInk
                }
            }()
            let desiredKindSize = min(max(baseKindFontSize * effectiveScale, 6.0), 36.0)
            let kindUnit = TypeclassCanvasRenderCache.shared.monospacedUnitMetrics(
                text: item.node.kindShort,
                weight: .regular,
                in: &context
            )
            let measuredKindWidth = kindUnit.widthPerPt * desiredKindSize
            let fittedKindSize: CGFloat = measuredKindWidth > availableWidth
                ? max(6.0, desiredKindSize * max(0.66, (availableWidth / max(measuredKindWidth, 1)) * 0.975))
                : desiredKindSize
            let kindHeight = kindUnit.heightPerPt * fittedKindSize

            // Vertically center the 2-line typographic block inside the card
            let rowSpacing = 2.4 * effectiveScale
            let totalTextH = titleHeight + rowSpacing + kindHeight
            let textTop = cardRect.midY - totalTextH * 0.5
            let titleCenterY = textTop + titleHeight * 0.5
            let kindCenterY = textTop + titleHeight + rowSpacing + kindHeight * 0.5

            context.draw(
                Text(item.node.id)
                    .font(.system(size: fittedTitleSize, weight: titleWeight, design: .monospaced))
                    .foregroundStyle(titleColor),
                at: CGPoint(x: textLeft, y: titleCenterY),
                anchor: .leading
            )

            if let spec = roleTagSpec {
                let tagRect = CGRect(
                    x: textRight - tagPillSize.width,
                    y: titleCenterY - tagPillSize.height * 0.5,
                    width: tagPillSize.width,
                    height: tagPillSize.height
                )
                let tagPath = Path(roundedRect: tagRect, cornerRadius: tagPillSize.height * 0.5)
                context.fill(tagPath, with: .color(spec.bg))
                context.draw(
                    Text(spec.label)
                        .font(.system(size: tagFontSize, weight: .semibold, design: .monospaced))
                        .foregroundStyle(spec.fg),
                    at: CGPoint(x: tagRect.midX, y: tagRect.midY),
                    anchor: .center
                )
            }

                context.draw(
                    Text(item.node.kindShort)
                        .font(.system(size: fittedKindSize, weight: .regular, design: .monospaced))
                        .foregroundStyle(kindColor),
                    at: CGPoint(x: textLeft, y: kindCenterY),
                    anchor: .leading
                )
            }
        }
    }
}

// MARK: - GeckoGraph (2024) Visual Type-Language AST & O(n) Parser

/// Structural AST for Haskell type signatures powering `GeckoTypeSignatureDiagram`.
/// Expresses polymorphic type variables, functorial/monadic containers, right-associative
/// curried function arrows, higher-order function slots, tuples, lists, and typed holes.
private indirect enum GeckoTypeNode: Equatable, Hashable, Sendable {
    case typeVar(String)
    case concrete(String)
    case container(wrapper: String, args: [GeckoTypeNode])
    case function(from: GeckoTypeNode, to: GeckoTypeNode)
    case hole
    case tuple([GeckoTypeNode])
    case list(GeckoTypeNode)

    /// Exact lambda-calculus / Haskell function order:
    /// - `0`: value (`a`, `[a]`, `m a`, `Int`)
    /// - `1`: first-order function (`a -> b`, `Int -> Int -> Int`, `m a -> t m a`)
    /// - `2`: higher-order function (`(a -> b) -> f a -> f b`, `f (a -> b) -> f a -> f b`, `m a -> (a -> m b) -> m b`)
    /// - `3+`: higher-order combinator (`((a -> b) -> c) -> d`)
    var functionOrder: Int {
        switch self {
        case .typeVar, .concrete, .hole:
            return 0
        case .list(let element):
            return element.functionOrder
        case .tuple(let elements):
            return elements.map(\.functionOrder).max() ?? 0
        case .container(_, let args):
            return args.map(\.functionOrder).max() ?? 0
        case .function(let from, let to):
            return max(from.functionOrder + 1, to.functionOrder)
        }
    }

    var functionOrderLabel: String {
        switch functionOrder {
        case 0: return "0阶 值"
        case 1: return "1阶 函数"
        case 2: return "2阶 高阶函数"
        case 3: return "3阶 组合子"
        default: return "\(functionOrder)阶 组合子"
        }
    }

    /// Flattens a right-associative arrow chain (`A -> B -> C`) into curried parameter sockets and return node.
    var curriedChain: (arguments: [GeckoTypeNode], result: GeckoTypeNode) {
        var args: [GeckoTypeNode] = []
        var cursor = self
        while case .function(let from, let to) = cursor {
            args.append(from)
            cursor = to
        }
        return (args, cursor)
    }

    /// True if this node is itself a function or wraps a function (e.g., `f (a -> b)` or `m (a, w -> w)`).
    var containsFunction: Bool {
        switch self {
        case .typeVar, .concrete, .hole:
            return false
        case .function:
            return true
        case .list(let element):
            return element.containsFunction
        case .tuple(let elements):
            return elements.contains(where: \.containsFunction)
        case .container(_, let args):
            return args.contains(where: \.containsFunction)
        }
    }

    /// Collects distinct value-level polymorphic type variables in left-to-right appearance order.
    func collectTypeVariables(into result: inout [String], seen: inout Set<String>) {
        switch self {
        case .typeVar(let name):
            if seen.insert(name).inserted {
                result.append(name)
            }
        case .concrete, .hole:
            break
        case .list(let element):
            element.collectTypeVariables(into: &result, seen: &seen)
        case .tuple(let elements):
            for elem in elements {
                elem.collectTypeVariables(into: &result, seen: &seen)
            }
        case .container(_, let args):
            for arg in args {
                arg.collectTypeVariables(into: &result, seen: &seen)
            }
        case .function(let from, let to):
            from.collectTypeVariables(into: &result, seen: &seen)
            to.collectTypeVariables(into: &result, seen: &seen)
        }
    }

    var distinctTypeVariables: [String] {
        var result: [String] = []
        var seen: Set<String> = []
        collectTypeVariables(into: &result, seen: &seen)
        return result
    }

    var compactSummary: String {
        switch self {
        case .typeVar(let name), .concrete(let name):
            return name
        case .hole:
            return "_"
        case .list(let element):
            return "[\(element.compactSummary)]"
        case .tuple(let elements):
            return "(\(elements.map(\.compactSummary).joined(separator: ", ")))"
        case .container(let wrapper, let args):
            let renderedArgs = args.map { arg -> String in
                switch arg {
                case .function, .container:
                    return "(\(arg.compactSummary))"
                default:
                    return arg.compactSummary
                }
            }.joined(separator: " ")
            return "\(wrapper) \(renderedArgs)"
        case .function(let from, let to):
            let lhs: String = {
                if case .function = from { return "(\(from.compactSummary))" }
                return from.compactSummary
            }()
            return "\(lhs) -> \(to.compactSummary)"
        }
    }
}

private struct ParsedGeckoSignature: Equatable, Sendable {
    let methodName: String?
    let constraint: String?
    let root: GeckoTypeNode
}

private struct TypeclassPrimaryMethod: Equatable, Sendable {
    let methodName: String
    let typeSignature: String
}

/// Deterministic, linear-time O(n) lexer and recursive-descent parser for Haskell type signatures.
/// Thread-safe memoization guarantees O(1) lookups across theme toggles, font-scale changes, and candidate taps.
private enum GeckoTypeSignatureParser {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var parsedSignatures: [String: ParsedGeckoSignature] = [:]
        var primaryMethods: [String: TypeclassPrimaryMethod?] = [:]
        var didPrewarm: Bool = false
    }

    private static let cache = CacheBox()

    /// Pre-parses all 24 typeclass primary signatures and all 20 Typed Hole + candidate signatures
    /// once off-main-thread so switching holes or opening the specimen sheet hits 100% O(1) cache.
    static func prewarm(dataset: TypeclassGraphDataset) {
        cache.lock.lock()
        let alreadyDone = cache.didPrewarm
        if !alreadyDone {
            cache.didPrewarm = true
        }
        cache.lock.unlock()
        guard !alreadyDone else { return }

        for node in dataset.nodes {
            if let primary = extractPrimaryMethod(for: node) {
                _ = parse(primary.typeSignature)
            }
        }
        for hole in dataset.typedHoles {
            _ = parse(hole.inferredHoleType)
            for candidate in hole.candidates {
                _ = parse(candidate.typeSignature)
            }
        }
    }

    private enum Token: Equatable {
        case arrow
        case lParen
        case rParen
        case lBracket
        case rBracket
        case comma
        case underscore
        case ident(String)
    }

    /// Preferred canonical defining combinator for each Typeclassopedia node so the visual diagram
    /// immediately contrasts `Functor`, `Applicative`, `Monad`, `Contravariant`, `Bifunctor`, `Traversable`, etc.
    private static let preferredPrimaryMethodByTypeclass: [String: String] = [
        "Eq": "(==)",
        "Ord": "compare",
        "Show": "show",
        "Semigroup": "(<>)",
        "Monoid": "mempty",
        "Functor": "fmap",
        "Applicative": "(<*>)",
        "Alternative": "(<|>)",
        "Monad": "(>>=)",
        "MonadFail": "fail",
        "MonadPlus": "mplus",
        "MonadTrans": "lift",
        "MonadIO": "liftIO",
        "MonadReader": "local",
        "MonadState": "state",
        "MonadWriter": "listen",
        "MonadError": "catchError",
        "Contravariant": "contramap",
        "Bifunctor": "bimap",
        "Foldable": "foldMap",
        "Traversable": "traverse",
        "Category": "(.)",
        "Arrow": "arr",
        "Profunctor": "dimap"
    ]

    /// Extracts the primary defining method signature from a `TypeclassNode`'s `coreSignature`.
    static func extractPrimaryMethod(for node: TypeclassNode) -> TypeclassPrimaryMethod? {
        cache.lock.lock()
        if let hit = cache.primaryMethods[node.id] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let computed = computePrimaryMethod(for: node)

        cache.lock.lock()
        cache.primaryMethods[node.id] = computed
        cache.lock.unlock()
        return computed
    }

    private static func computePrimaryMethod(for node: TypeclassNode) -> TypeclassPrimaryMethod? {
        let lines = node.coreSignature.split(separator: "\n", omittingEmptySubsequences: true)
        var candidates: [TypeclassPrimaryMethod] = []

        for rawLine in lines {
            let trimmed = stripLineComment(String(rawLine)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !trimmed.hasPrefix("class "),
                  !trimmed.hasPrefix("instance "),
                  !trimmed.hasPrefix("type "),
                  !trimmed.hasPrefix("data "),
                  let split = splitTopLevel(trimmed, delimiter: "::") else {
                continue
            }

            let rawNames = split.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let sig = split.right.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawNames.isEmpty, !sig.isEmpty else { continue }

            // Handle grouped method declarations like `(<), (<=), (>), (>=) :: a -> a -> Bool`
            let firstMethodName = rawNames
                .split(separator: ",", maxSplits: 1)
                .first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? rawNames

            candidates.append(TypeclassPrimaryMethod(methodName: firstMethodName, typeSignature: sig))
        }

        guard !candidates.isEmpty else { return nil }

        if let preferred = preferredPrimaryMethodByTypeclass[node.id],
           let matched = candidates.first(where: { $0.methodName == preferred }) {
            return matched
        }

        // Deterministic fallback: pick the structurally richest (highest function order) method, preserving order on ties.
        return candidates.max { lhs, rhs in
            parse(lhs.typeSignature).root.functionOrder < parse(rhs.typeSignature).root.functionOrder
        } ?? candidates.first
    }

    static func parse(_ rawInput: String) -> ParsedGeckoSignature {
        cache.lock.lock()
        if let hit = cache.parsedSignatures[rawInput] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = computeParsedSignature(rawInput)

        cache.lock.lock()
        if cache.parsedSignatures.count >= 512 {
            cache.parsedSignatures.removeAll(keepingCapacity: true)
        }
        cache.parsedSignatures[rawInput] = parsed
        cache.lock.unlock()
        return parsed
    }

    private static func computeParsedSignature(_ rawInput: String) -> ParsedGeckoSignature {
        let cleaned = stripTrailingProseAnnotation(stripLineComment(rawInput))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var methodName: String? = nil
        var remainder = cleaned

        if let colonSplit = splitTopLevel(remainder, delimiter: "::") {
            let lhs = colonSplit.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = colonSplit.right.trimmingCharacters(in: .whitespacesAndNewlines)
            if !lhs.isEmpty, !rhs.isEmpty {
                methodName = lhs
                remainder = rhs
            }
        }

        var constraints: [String] = []
        while let arrowSplit = splitTopLevel(remainder, delimiter: "=>") {
            let lhs = arrowSplit.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = arrowSplit.right.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lhs.isEmpty, !rhs.isEmpty else { break }
            constraints.append(lhs)
            remainder = rhs
        }
        let constraint = constraints.isEmpty ? nil : constraints.joined(separator: " => ")

        let tokens = tokenize(remainder)
        guard !tokens.isEmpty else {
            let fallback: GeckoTypeNode = remainder == "_" ? .hole : .concrete(remainder.isEmpty ? "()" : remainder)
            return ParsedGeckoSignature(methodName: methodName, constraint: constraint, root: fallback)
        }

        var cursor = 0
        let root = parseType(tokens: tokens, cursor: &cursor)
        return ParsedGeckoSignature(methodName: methodName, constraint: constraint, root: root)
    }

    // MARK: - Preprocessing (Strictly O(n))

    private static func stripLineComment(_ text: String) -> String {
        let chars = Array(text)
        var i = 0
        while i + 1 < chars.count {
            if chars[i] == "-" && chars[i + 1] == "-" {
                return String(chars[0..<i])
            }
            i += 1
        }
        return text
    }

    /// Removes trailing Chinese prose annotations such as `a -> a  (统一为 e ~ String)` while
    /// preserving real Haskell tuple or parenthesized type expressions.
    private static func stripTrailingProseAnnotation(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.last == ")" else { return trimmed }
        let chars = Array(trimmed)
        var depth = 0
        var openIndex: Int? = nil
        for i in stride(from: chars.count - 1, through: 0, by: -1) {
            if chars[i] == ")" {
                depth += 1
            } else if chars[i] == "(" {
                depth -= 1
                if depth == 0 {
                    openIndex = i
                    break
                }
            }
        }
        guard let start = openIndex, start > 0 else { return trimmed }
        let inner = chars[(start + 1)..<(chars.count - 1)]
        let containsNonASCII = inner.contains { scalarChar in
            scalarChar.unicodeScalars.contains { $0.value > 0x7F }
        }
        if containsNonASCII {
            return String(chars[0..<start]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private static func splitTopLevel(_ text: String, delimiter: String) -> (left: String, right: String)? {
        let chars = Array(text)
        let delim = Array(delimiter)
        guard delim.count == 2, chars.count >= 2 else { return nil }
        var parenDepth = 0
        var bracketDepth = 0
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "(" {
                parenDepth += 1
            } else if ch == ")" {
                parenDepth = max(0, parenDepth - 1)
            } else if ch == "[" {
                bracketDepth += 1
            } else if ch == "]" {
                bracketDepth = max(0, bracketDepth - 1)
            } else if parenDepth == 0 && bracketDepth == 0 && i + 1 < chars.count &&
                        ch == delim[0] && chars[i + 1] == delim[1] {
                return (
                    left: String(chars[0..<i]),
                    right: String(chars[(i + 2)..<chars.count])
                )
            }
            i += 1
        }
        return nil
    }

    // MARK: - Single-Pass O(n) Tokenizer

    private static func tokenize(_ source: String) -> [Token] {
        let chars = Array(source)
        var tokens: [Token] = []
        tokens.reserveCapacity(max(8, chars.count / 2))

        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch.isWhitespace {
                i += 1
                continue
            }
            if ch == "-" && i + 1 < chars.count && chars[i + 1] == ">" {
                tokens.append(.arrow)
                i += 2
                continue
            }
            if ch == "→" {
                tokens.append(.arrow)
                i += 1
                continue
            }
            switch ch {
            case "(":
                tokens.append(.lParen)
                i += 1
            case ")":
                tokens.append(.rParen)
                i += 1
            case "[":
                tokens.append(.lBracket)
                i += 1
            case "]":
                tokens.append(.rBracket)
                i += 1
            case ",":
                tokens.append(.comma)
                i += 1
            case "_":
                // Standalone `_` is a typed hole; `_foo` is a named hole/ident
                let start = i
                i += 1
                while i < chars.count && isIdentContinuation(chars[i]) {
                    i += 1
                }
                if i == start + 1 {
                    tokens.append(.underscore)
                } else {
                    tokens.append(.ident(String(chars[start..<i])))
                }
            default:
                if isIdentStart(ch) {
                    let start = i
                    i += 1
                    while i < chars.count && isIdentContinuation(chars[i]) {
                        i += 1
                    }
                    tokens.append(.ident(String(chars[start..<i])))
                } else {
                    // Gracefully skip unrecognized punctuation so we always terminate in O(n)
                    i += 1
                }
            }
        }
        return tokens
    }

    private static func isIdentStart(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
    }

    private static func isIdentContinuation(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || (v >= 48 && v <= 57) || v == 39 || v == 95
    }

    // MARK: - O(n) Recursive-Descent Parser

    private static func parseType(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode {
        guard depth < 16 else {
            if cursor < tokens.count { cursor += 1 }
            return .concrete("…")
        }
        let lhs = parseApp(tokens: tokens, cursor: &cursor, depth: depth + 1)
        if cursor < tokens.count && tokens[cursor] == .arrow {
            cursor += 1
            let rhs = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            return .function(from: lhs, to: rhs)
        }
        return lhs
    }

    private static func parseApp(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode {
        guard depth < 16 else {
            if cursor < tokens.count { cursor += 1 }
            return .concrete("…")
        }
        var atoms: [GeckoTypeNode] = []
        while cursor < tokens.count {
            switch tokens[cursor] {
            case .arrow, .rParen, .rBracket, .comma:
                break
            default:
                if let atom = parseAtom(tokens: tokens, cursor: &cursor, depth: depth + 1) {
                    atoms.append(atom)
                    continue
                }
            }
            break
        }

        guard let first = atoms.first else {
            return .concrete("()")
        }
        if atoms.count == 1 {
            return first
        }
        let args = Array(atoms.dropFirst())
        switch first {
        case .typeVar(let wrapper), .concrete(let wrapper):
            return .container(wrapper: wrapper, args: args)
        default:
            return .container(wrapper: first.compactSummary, args: args)
        }
    }

    private static func parseAtom(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode? {
        guard cursor < tokens.count, depth < 16 else { return nil }
        switch tokens[cursor] {
        case .underscore:
            cursor += 1
            return .hole

        case .ident(let name):
            cursor += 1
            if let first = name.first, first.isLowercase {
                return .typeVar(name)
            }
            if name.hasPrefix("_") {
                return .hole
            }
            return .concrete(name)

        case .lParen:
            cursor += 1
            if cursor < tokens.count && tokens[cursor] == .rParen {
                cursor += 1
                return .concrete("()")
            }
            // Handle `(->)` operator type if encountered
            if cursor < tokens.count && tokens[cursor] == .arrow {
                cursor += 1
                if cursor < tokens.count && tokens[cursor] == .rParen {
                    cursor += 1
                }
                return .concrete("(->)")
            }
            let first = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            if cursor < tokens.count && tokens[cursor] == .comma {
                var elements: [GeckoTypeNode] = [first]
                while cursor < tokens.count && tokens[cursor] == .comma {
                    cursor += 1
                    elements.append(parseType(tokens: tokens, cursor: &cursor, depth: depth + 1))
                }
                if cursor < tokens.count && tokens[cursor] == .rParen {
                    cursor += 1
                }
                return .tuple(elements)
            }
            if cursor < tokens.count && tokens[cursor] == .rParen {
                cursor += 1
            }
            return first

        case .lBracket:
            cursor += 1
            if cursor < tokens.count && tokens[cursor] == .rBracket {
                cursor += 1
                return .concrete("[]")
            }
            let element = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            if cursor < tokens.count && tokens[cursor] == .rBracket {
                cursor += 1
            }
            return .list(element)

        case .arrow, .rParen, .rBracket, .comma:
            return nil
        }
    }
}

// MARK: - GeckoGraph Geometric Variable Identity System (Strictly Monochrome Shapes)

private enum GeckoVarGlyphKind: Int, CaseIterable, Sendable {
    case circle         // ● (a)
    case diamond        // ◆ (b)
    case triangle       // ▲ (c)
    case square         // ■ (r / e / d / s / w)
    case ring           // ○ (5th distinct var fallback)
    case hollowDiamond  // ◇ (6th distinct var fallback)
}

/// Deterministic geometric identity assignment so every distinct polymorphic variable (`a`, `b`, `c`, `r`/`e`, ...)
/// carries a unique, consistent vector shape across the entire signature without rainbow colors.
private struct GeckoTypeVarRegistry: Sendable {
    private let mapping: [String: GeckoVarGlyphKind]
    let orderedVars: [String]

    init(variables: [String]) {
        self.orderedVars = variables
        var assigned: [String: GeckoVarGlyphKind] = [:]
        var used: Set<GeckoVarGlyphKind> = []

        // Pin canonical GeckoGraph anchors first (`a -> ●`, `b -> ◆`, `c -> ▲`, `r/e -> ■`)
        let pinned: [(String, GeckoVarGlyphKind)] = [
            ("a", .circle),
            ("b", .diamond),
            ("c", .triangle),
            ("r", .square),
            ("e", .square)
        ]
        for (name, glyph) in pinned where variables.contains(name) {
            if !used.contains(glyph) {
                assigned[name] = glyph
                used.insert(glyph)
            }
        }

        // Assign remaining distinct variables deterministically in appearance order without shape collision
        let fallbackOrder: [GeckoVarGlyphKind] = [.square, .circle, .diamond, .triangle, .ring, .hollowDiamond]
        for name in variables where assigned[name] == nil {
            if let next = fallbackOrder.first(where: { !used.contains($0) }) {
                assigned[name] = next
                used.insert(next)
            } else {
                let idx = abs(name.hashValue) % GeckoVarGlyphKind.allCases.count
                assigned[name] = GeckoVarGlyphKind(rawValue: idx) ?? .square
            }
        }

        self.mapping = assigned
    }

    func glyph(for name: String) -> GeckoVarGlyphKind {
        if let mapped = mapping[name] { return mapped }
        switch name {
        case "a": return .circle
        case "b": return .diamond
        case "c": return .triangle
        case "r", "e", "s", "w", "d": return .square
        default: return .ring
        }
    }
}

private struct GeckoDiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

private struct GeckoTriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct GeckoVarGlyphView: View {
    let kind: GeckoVarGlyphKind
    let size: CGFloat
    let color: Color

    var body: some View {
        Group {
            switch kind {
            case .circle:
                Circle()
                    .fill(color)
            case .diamond:
                GeckoDiamondShape()
                    .fill(color)
            case .triangle:
                GeckoTriangleShape()
                    .fill(color)
            case .square:
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(color)
            case .ring:
                Circle()
                    .strokeBorder(color, lineWidth: 1.45)
            case .hollowDiamond:
                GeckoDiamondShape()
                    .stroke(color, lineWidth: 1.35)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Vertically-Centered Wrapping Blueprint Flow Layout

/// Precision wrapping flow layout that vertically centers every stage in each row along one optical
/// baseline, preventing any horizontal clipping across `.compact / .standard / .large` font scales.
private struct GeckoCenteredFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 7
    var verticalSpacing: CGFloat = 9

    private struct Row {
        var items: [(subview: LayoutSubview, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil))
            let proposedWidth = current.items.isEmpty ? size.width : (current.width + horizontalSpacing + size.width)
            if !current.items.isEmpty && proposedWidth > maxWidth {
                rows.append(current)
                current = Row(items: [(subview, size)], width: size.width, height: size.height)
            } else {
                current.items.append((subview, size))
                current.width = proposedWidth
                current.height = max(current.height, size.height)
            }
        }
        if !current.items.isEmpty {
            rows.append(current)
        }
        return rows
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        let widestRow = rows.map(\.width).max() ?? 0
        let totalHeight = rows.enumerated().reduce(CGFloat(0)) { acc, entry in
            acc + entry.element.height + (entry.offset > 0 ? verticalSpacing : 0)
        }
        return CGSize(
            width: proposal.width ?? widestRow,
            height: totalHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        var y = bounds.minY

        for row in rows {
            var x = bounds.minX
            let rowMidY = y + row.height * 0.5
            for item in row.items {
                let itemY = rowMidY - item.size.height * 0.5
                item.subview.place(
                    at: CGPoint(x: x, y: itemY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }
}

// MARK: - GeckoGraph Visual Signature Blueprint (`GeckoTypeSignatureDiagram`)

private enum GeckoHoleSocketState: Equatable {
    case none
    case open(placeholder: String)
    case unified(code: String)
    case mismatch(placeholder: String, attemptedCode: String)

    var isUnified: Bool {
        if case .unified = self { return true }
        return false
    }

    var isOpenOrMismatch: Bool {
        switch self {
        case .open, .mismatch: return true
        case .none, .unified: return false
        }
    }
}

private struct GeckoCandidateComparison: Equatable {
    let code: String
    let typeSignature: String
    let isValid: Bool
}

private struct GeckoContextBlueprint: Equatable {
    let typeclassName: String
    let methodName: String
    let typeSignature: String
}

private enum GeckoPlateSurface {
    case workbench
    case sheet
}

/// Pure Visual Polymorphism & Currying Blueprint inspired by GeckoGraph (2024):
/// - Geometric identity markers (`● a`, `◆ b`, `▲ c`, `■ r/e`) track polymorphic flow in 2+1 monochrome style.
/// - Architectural capsule frames (`f [ ● a ]`, `m [ ◆ b ]`) visualize functorial / monadic contexts.
/// - Recessed nested socket plates (`[ λ ● a → ◆ b ]`) expose higher-order function slots & exact function order.
/// - Open dashed Signature Indigo hole sockets (`_`) animate shut into solid Muted Sage upon valid unification.
private struct GeckoTypeSignatureDiagram: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let title: String
    let methodName: String?
    let signature: String
    let holeState: GeckoHoleSocketState
    let candidateComparison: GeckoCandidateComparison?
    let contextBlueprint: GeckoContextBlueprint?
    let surfaceStyle: GeckoPlateSurface

    private var parsed: ParsedGeckoSignature {
        GeckoTypeSignatureParser.parse(signature)
    }

    private var leftRailColor: Color {
        switch holeState {
        case .unified:
            return palette.jade
        case .mismatch:
            return palette.vermilion
        case .open:
            return palette.accent
        case .none:
            return parsed.root.functionOrder >= 2 ? palette.accent : palette.structuralRule
        }
    }

    private var plateBackground: Color {
        switch surfaceStyle {
        case .workbench: return palette.folio
        case .sheet: return palette.canvas
        }
    }

    private var stageBackground: Color {
        switch surfaceStyle {
        case .workbench:
            return palette.codeWell.opacity(palette.isDark ? 0.72 : 0.62)
        case .sheet:
            return palette.codeWell.opacity(palette.isDark ? 0.85 : 0.72)
        }
    }

    private func arityReadout(argCount: Int) -> String {
        switch argCount {
        case 0: return "零参常值"
        case 1: return "1 参映射"
        default: return "\(argCount) 参柯里化"
        }
    }

    var body: some View {
        let parsedSig = parsed
        let root = parsedSig.root
        let chain = root.curriedChain
        let registry = GeckoTypeVarRegistry(variables: root.distinctTypeVariables)
        let order = root.functionOrder
        let orderTone: EditorialBadgeTone = {
            if holeState.isUnified { return .verified }
            return order >= 2 ? .accent : .neutral
        }()
        let resolvedMethodName = methodName ?? parsedSig.methodName
        let candidateParsed: ParsedGeckoSignature? = candidateComparison.map {
            GeckoTypeSignatureParser.parse($0.typeSignature)
        }

        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(leftRailColor)
                .frame(width: 2.5)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: holeState
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                // Header strip (wrapping cleanly across all 3 font scales with zero clipping)
                headerBar(
                    constraint: parsedSig.constraint,
                    orderLabel: root.functionOrderLabel,
                    orderTone: orderTone,
                    arityText: arityReadout(argCount: chain.arguments.count)
                )

                HairlineDivider()

                // Blueprint stage: method/hole anchor + right-associative curried chain
                VStack(alignment: .leading, spacing: 10) {
                    GeckoCenteredFlowLayout(horizontalSpacing: 7, verticalSpacing: 9) {
                        switch holeState {
                        case .none:
                            if let name = resolvedMethodName, !name.isEmpty {
                                stageWrapper(roleLabel: "主签名") {
                                    methodAnchorChip(name)
                                }
                                doubleColonSeparator
                            }
                        case .open(let placeholder):
                            stageWrapper(roleLabel: "空洞槽") {
                                typedHoleSocketChip(
                                    isUnified: false,
                                    isMismatch: false,
                                    label: placeholder
                                )
                            }
                            doubleColonSeparator
                        case .unified(let code):
                            stageWrapper(roleLabel: "已统一", isResult: true) {
                                typedHoleSocketChip(
                                    isUnified: true,
                                    isMismatch: false,
                                    label: code
                                )
                            }
                            doubleColonSeparator
                        case .mismatch(let placeholder, _):
                            stageWrapper(roleLabel: "未统一") {
                                typedHoleSocketChip(
                                    isUnified: false,
                                    isMismatch: true,
                                    label: placeholder
                                )
                            }
                            doubleColonSeparator
                        }

                        if chain.arguments.isEmpty {
                            stageWrapper(roleLabel: "值") {
                                GeckoTypeNodeView(
                                    node: chain.result,
                                    registry: registry,
                                    depth: 0,
                                    isInsideHigherOrderSlot: false
                                )
                            }
                        } else {
                            ForEach(Array(chain.arguments.enumerated()), id: \.offset) { idx, arg in
                                stageWrapper(
                                    roleLabel: arg.containsFunction
                                        ? "高阶槽 \(idx + 1)"
                                        : (chain.arguments.count == 1 ? "输入" : "参数 \(idx + 1)")
                                ) {
                                    GeckoTypeNodeView(
                                        node: arg,
                                        registry: registry,
                                        depth: 0,
                                        isInsideHigherOrderSlot: false
                                    )
                                }

                                curriedArrowSeparator
                            }

                            stageWrapper(roleLabel: "产出", isResult: true) {
                                GeckoTypeNodeView(
                                    node: chain.result,
                                    registry: registry,
                                    depth: 0,
                                    isInsideHigherOrderSlot: false
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(stageBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                holeState.isUnified
                                    ? palette.jade.opacity(0.40)
                                    : palette.hairline,
                                lineWidth: holeState.isUnified ? 1.0 : 0.5
                            )
                    )
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: holeState
                    )

                    // Optional compact polymorphic context blueprint (links concrete hole to enclosing typeclass)
                    if let contextBlueprint {
                        enclosingContextStrip(contextBlueprint)
                    }

                    // Optional compact variable-tracking & higher-order legend (avoid duplication when context blueprint already displays legend)
                    if contextBlueprint == nil, (!registry.orderedVars.isEmpty || order >= 2) {
                        legendStrip(registry: registry, hasHigherOrderSlot: order >= 2)
                    } else if contextBlueprint != nil, !registry.orderedVars.isEmpty {
                        legendStrip(registry: registry, hasHigherOrderSlot: false)
                    }

                    // Smoothly revealed candidate unification strip inside Typed Holes Workbench
                    if let comparison = candidateComparison, let candParsed = candidateParsed {
                        candidateUnificationStrip(
                            comparison: comparison,
                            candidateParsed: candParsed,
                            targetOrder: order
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(plateBackground)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    holeState.isUnified
                        ? palette.jade.opacity(0.45)
                        : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : (holeState.isUnified ? 1.0 : 0.5)
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary(parsed: parsedSig))
    }

    // MARK: - Subcomponents

    private func headerBar(
        constraint: String?,
        orderLabel: String,
        orderTone: EditorialBadgeTone,
        arityText: String
    ) -> some View {
        let titleContent = HStack(spacing: 6) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: max(11, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(holeState.isUnified ? palette.jade : palette.secondaryInk)
                .accessibilityHidden(true)

            Text(title)
                .font(
                    EditorialFonts.scaled(
                        13,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            if let constraint, !constraint.isEmpty {
                Text("\(constraint) ⇒")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(palette.linen, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
            }
        }

        let badgeGroup = HStack(spacing: 6) {
            Text(arityText)
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            EditorialBadge(orderLabel, tone: orderTone)
        }

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                titleContent
                Spacer(minLength: 8)
                badgeGroup
            }

            VStack(alignment: .leading, spacing: 6) {
                titleContent
                TypeclassChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                    Text(arityText)
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                    EditorialBadge(orderLabel, tone: orderTone)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(palette.codeHeader.opacity(0.68))
    }

    private func methodAnchorChip(_ name: String) -> some View {
        Text(name)
            .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
            .foregroundStyle(palette.ink)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(palette.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(palette.structuralRule, lineWidth: 0.75)
            )
    }

    private func typedHoleSocketChip(
        isUnified: Bool,
        isMismatch: Bool,
        label: String
    ) -> some View {
        let fg: Color = isUnified ? palette.jade : (isMismatch ? palette.vermilion : palette.accent)
        let bg: Color = isUnified ? palette.jadeTint : (isMismatch ? palette.vermilionTint : palette.accentTint)
        let iconName: String = isUnified
            ? "checkmark.circle.fill"
            : (isMismatch ? "exclamationmark.circle" : "square.dashed")
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)

        return HStack(spacing: 5) {
            Image(systemName: iconName)
                .font(.system(size: max(12, round(12.5 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(fg)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isUnified)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)

            Text(label)
                .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                .foregroundStyle(fg)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(shape.fill(bg))
        .overlay(
            ZStack {
                // Open dashed Signature Indigo / Rose socket while awaiting valid unification
                shape
                    .strokeBorder(
                        fg,
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4.5, 3.5])
                    )
                    .opacity(isUnified ? 0 : 1)

                // Solid closed Muted Sage socket once unified
                shape
                    .strokeBorder(palette.jade, lineWidth: 1.5)
                    .opacity(isUnified ? 1 : 0)
            }
        )
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: isUnified
        )
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: isMismatch
        )
    }

    private var doubleColonSeparator: some View {
        Text("::")
            .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
            .foregroundStyle(palette.mutedInk)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.top, max(12, round(13 * fontScale.scaleMultiplier)))
            .accessibilityHidden(true)
    }

    private var curriedArrowSeparator: some View {
        Image(systemName: "arrow.right")
            .font(.system(size: max(10.5, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
            .foregroundStyle(palette.mutedInk)
            .padding(.top, max(12, round(13 * fontScale.scaleMultiplier)))
            .accessibilityHidden(true)
    }

    private func stageWrapper<Content: View>(
        roleLabel: String,
        isResult: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(roleLabel)
                .font(EditorialFonts.scaledCode(9.5, weight: isResult ? .semibold : .medium, scale: fontScale))
                .foregroundStyle(isResult ? palette.secondaryInk : palette.mutedInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 2)

            content()
        }
    }

    private func enclosingContextStrip(_ context: GeckoContextBlueprint) -> some View {
        let ctxParsed = GeckoTypeSignatureParser.parse(context.typeSignature)
        let ctxChain = ctxParsed.root.curriedChain
        let ctxRegistry = GeckoTypeVarRegistry(variables: ctxParsed.root.distinctTypeVariables)

        return VStack(alignment: .leading, spacing: 7) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 7) {
                    Text("关联多态母板 · \(context.typeclassName)")
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    EditorialBadge(
                        ctxParsed.root.functionOrderLabel,
                        tone: ctxParsed.root.functionOrder >= 2 ? .accent : .neutral
                    )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("关联多态母板 · \(context.typeclassName)")
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                    EditorialBadge(
                        ctxParsed.root.functionOrderLabel,
                        tone: ctxParsed.root.functionOrder >= 2 ? .accent : .neutral
                    )
                }
            }

            GeckoCenteredFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                Text(context.methodName)
                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Text("::")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                if let constraint = ctxParsed.constraint {
                    Text("\(constraint) ⇒")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                if ctxChain.arguments.isEmpty {
                    GeckoTypeNodeView(
                        node: ctxChain.result,
                        registry: ctxRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                } else {
                    ForEach(Array(ctxChain.arguments.enumerated()), id: \.offset) { _, arg in
                        GeckoTypeNodeView(
                            node: arg,
                            registry: ctxRegistry,
                            depth: 1,
                            isInsideHigherOrderSlot: false
                        )
                        Image(systemName: "arrow.right")
                            .font(.system(size: max(9.5, round(10 * fontScale.scaleMultiplier)), weight: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                    GeckoTypeNodeView(
                        node: ctxChain.result,
                        registry: ctxRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !ctxRegistry.orderedVars.isEmpty {
                legendStrip(
                    registry: ctxRegistry,
                    hasHigherOrderSlot: ctxParsed.root.functionOrder >= 2
                )
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.canvas.opacity(palette.isDark ? 0.55 : 0.72), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    private func legendStrip(
        registry: GeckoTypeVarRegistry,
        hasHigherOrderSlot: Bool
    ) -> some View {
        TypeclassChipFlowLayout(horizontalSpacing: 10, verticalSpacing: 5) {
            if !registry.orderedVars.isEmpty {
                HStack(spacing: 6) {
                    Text("多态变量")
                        .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .fixedSize(horizontal: true, vertical: false)

                    ForEach(registry.orderedVars, id: \.self) { varName in
                        HStack(spacing: 4) {
                            GeckoVarGlyphView(
                                kind: registry.glyph(for: varName),
                                size: max(6.5, round(7 * fontScale.scaleMultiplier)),
                                color: palette.ink
                            )
                            Text(varName)
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }

            if hasHigherOrderSlot {
                HStack(spacing: 4) {
                    Text("λ")
                        .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Text("嵌套高阶函数槽")
                        .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func candidateUnificationStrip(
        comparison: GeckoCandidateComparison,
        candidateParsed: ParsedGeckoSignature,
        targetOrder: Int
    ) -> some View {
        let statusColor = comparison.isValid ? palette.jade : palette.vermilion
        let statusBg = comparison.isValid ? palette.jadeTint : palette.vermilionTint
        let candOrder = candidateParsed.root.functionOrder
        let candChain = candidateParsed.root.curriedChain
        let candRegistry = GeckoTypeVarRegistry(variables: candidateParsed.root.distinctTypeVariables)

        return VStack(alignment: .leading, spacing: 7) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: comparison.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.system(size: max(11.5, round(12 * fontScale.scaleMultiplier)), weight: .semibold))
                            .foregroundStyle(statusColor)
                            .symbolEffect(.bounce, value: comparison.isValid)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)

                        Text(comparison.isValid ? "候选项已完成类型统一" : "候选签名与空洞结构冲突")
                            .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                            .foregroundStyle(statusColor)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    Text("\(candidateParsed.root.functionOrderLabel)\(candOrder != targetOrder ? " ≠ 目标 \(targetOrder)阶" : "")")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: comparison.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.system(size: max(11.5, round(12 * fontScale.scaleMultiplier)), weight: .semibold))
                            .foregroundStyle(statusColor)
                            .symbolEffect(.bounce, value: comparison.isValid)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)

                        Text(comparison.isValid ? "候选项已完成类型统一" : "候选签名与空洞结构冲突")
                            .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                            .foregroundStyle(statusColor)
                    }

                    Text("\(candidateParsed.root.functionOrderLabel)\(candOrder != targetOrder ? " ≠ 目标 \(targetOrder)阶" : "")")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
            }

            GeckoCenteredFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                Text(comparison.code)
                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Text("::")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)

                if let constraint = candidateParsed.constraint {
                    Text("\(constraint) ⇒")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                if candChain.arguments.isEmpty {
                    GeckoTypeNodeView(
                        node: candChain.result,
                        registry: candRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                } else {
                    ForEach(Array(candChain.arguments.enumerated()), id: \.offset) { _, arg in
                        GeckoTypeNodeView(
                            node: arg,
                            registry: candRegistry,
                            depth: 1,
                            isInsideHigherOrderSlot: false
                        )
                        Image(systemName: "arrow.right")
                            .font(.system(size: max(9.5, round(10 * fontScale.scaleMultiplier)), weight: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                    GeckoTypeNodeView(
                        node: candChain.result,
                        registry: candRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(statusBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(statusColor.opacity(0.32), lineWidth: 0.75)
        )
        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
    }

    private func accessibilitySummary(parsed: ParsedGeckoSignature) -> String {
        let prefix = methodName ?? parsed.methodName ?? "类型空洞"
        let status: String = {
            switch holeState {
            case .none: return ""
            case .open: return "，待统一"
            case .unified(let code): return "，已由 \(code) 统一闭合"
            case .mismatch(_, let code): return "，候选 \(code) 未匹配"
            }
        }()
        return "\(title)，\(prefix) 的签名为 \(signature)，\(parsed.root.functionOrderLabel)\(status)"
    }
}

// MARK: - Recursive Visual Node Renderer (`GeckoTypeNodeView`)

private struct GeckoTypeNodeView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let node: GeckoTypeNode
    let registry: GeckoTypeVarRegistry
    let depth: Int
    let isInsideHigherOrderSlot: Bool

    private var glyphSize: CGFloat {
        max(6.5, round((depth > 0 ? 6.8 : 7.6) * fontScale.scaleMultiplier))
    }

    private var tokenFontSize: CGFloat {
        depth > 0 ? 12.0 : 13.0
    }

    var body: some View {
        if depth >= 10 {
            Text(node.compactSummary)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
        } else {
            nodeContent
        }
    }

    @ViewBuilder
    private var nodeContent: some View {
        switch node {
        case .typeVar(let name):
            HStack(spacing: 4.5) {
                GeckoVarGlyphView(
                    kind: registry.glyph(for: name),
                    size: glyphSize,
                    color: palette.ink
                )
                Text(name)
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, depth > 0 ? 7 : 8.5)
            .padding(.vertical, depth > 0 ? 3.5 : 4.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(palette.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        palette.structuralRule.opacity(palette.isHighContrast ? 0.95 : 0.78),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.65
                    )
            )

        case .concrete(let name):
            Text(name)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.isHighContrast ? palette.ink : palette.secondaryInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, depth > 0 ? 7 : 8.5)
                .padding(.vertical, depth > 0 ? 3.5 : 4.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(palette.linen)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )

        case .hole:
            HStack(spacing: 4) {
                Image(systemName: "square.dashed")
                    .font(.system(size: max(10.5, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text("_")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(palette.accentTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        palette.accent,
                        style: StrokeStyle(lineWidth: 1.35, lineCap: .round, dash: [4, 3])
                    )
            )

        case .list(let element):
            architecturalCapsuleFrame(wrapperLabel: "[]", args: [element])

        case .container(let wrapper, let args):
            architecturalCapsuleFrame(wrapperLabel: wrapper, args: args)

        case .tuple(let elements):
            HStack(spacing: 4) {
                Text("(")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                ForEach(Array(elements.enumerated()), id: \.offset) { idx, elem in
                    if idx > 0 {
                        Text(",")
                            .font(EditorialFonts.scaledCode(tokenFontSize - 1, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                    }
                    GeckoTypeNodeView(
                        node: elem,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: isInsideHigherOrderSlot
                    )
                }
                Text(")")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(depth.isMultiple(of: 2) ? palette.folio : palette.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.structuralRule.opacity(0.70), lineWidth: 0.65)
            )

        case .function:
            // Recessed nested socket plate clearly denoting a higher-order function parameter `(a -> b)`
            let chain = node.curriedChain
            HStack(spacing: 5) {
                Text("λ")
                    .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(palette.accentTint)
                    )
                    .accessibilityHidden(true)

                ForEach(Array(chain.arguments.enumerated()), id: \.offset) { _, arg in
                    GeckoTypeNodeView(
                        node: arg,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: true
                    )
                    Image(systemName: "arrow.right")
                        .font(.system(size: max(9, round(9.5 * fontScale.scaleMultiplier)), weight: .semibold))
                        .foregroundStyle(palette.accent.opacity(0.85))
                        .accessibilityHidden(true)
                }

                GeckoTypeNodeView(
                    node: chain.result,
                    registry: registry,
                    depth: depth + 1,
                    isInsideHigherOrderSlot: true
                )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(palette.codeWell)
            )
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(palette.accentTint.opacity(palette.isDark ? 0.36 : 0.42))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        palette.accent.opacity(palette.isHighContrast ? 0.85 : (palette.isDark ? 0.55 : 0.44)),
                        lineWidth: palette.isHighContrast ? 1.25 : 0.9
                    )
            )
        }
    }

    /// Crisp architectural capsule frame (`f [ ● a ]`, `m [ ◆ b ]`, `Maybe [ Int ]`, `[] [ ● a ]`)
    /// showing values and nested functions living inside a functorial/monadic context.
    private func architecturalCapsuleFrame(wrapperLabel: String, args: [GeckoTypeNode]) -> some View {
        let outerFill: Color = depth.isMultiple(of: 2) ? palette.folio : palette.canvas
        let chamberFill: Color = depth.isMultiple(of: 2) ? palette.canvas : palette.folio

        return HStack(spacing: 5.5) {
            Text(wrapperLabel)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 2)

            HStack(spacing: 4.5) {
                ForEach(Array(args.enumerated()), id: \.offset) { idx, arg in
                    if idx > 0 {
                        Text("·")
                            .font(EditorialFonts.scaledCode(11, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                    GeckoTypeNodeView(
                        node: arg,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: isInsideHigherOrderSlot
                    )
                }
            }
            .padding(.horizontal, 5.5)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(chamberFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(outerFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    palette.structuralRule.opacity(palette.isHighContrast ? 0.95 : 0.80),
                    lineWidth: palette.isHighContrast ? 1.1 : 0.75
                )
        )
    }
}


// MARK: - Isolated Active-Mode Leaves (Zero Typeclass Body Re-Evaluation on Tab Switch)

private struct TypeclassSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "typeclass_sidebar_search_field",
            isActiveWorkspace: store.activeMode == .typeclass
        )
    }
}

/// Gates `TypeclassUnifiedGraphCanvas` mounting strictly on `store.activeMode == .typeclass`
/// without causing `TypeclassDetailView`, `TypeclassGraphStageHost`, or `TypeclassGraphStageView`
/// to observe `store.activeMode`. Keeping the Canvas alive across `代数图谱 ↔ Typed Holes` sub-tab
/// switches enables silky 120fps GPU cross-fade with zero texture teardown/rebuild stutter, while
/// releasing 100% of backing texture memory immediately upon leaving the Typeclass top tab.
private struct TypeclassActiveGraphCanvas: View {
    @Environment(AppStateStore.self) private var store

    let cameraScale: CGFloat
    let offsetX: CGFloat
    let offsetY: CGFloat
    let lineageReveal: CGFloat
    let layout: PrecomputedTypeclassLayout
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let isGraphActive: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let reduceMotion: Bool

    var body: some View {
        let isCanvasActive = store.activeMode == .typeclass
        if isCanvasActive {
            TypeclassUnifiedGraphCanvas(
                cameraScale: cameraScale,
                offsetX: offsetX,
                offsetY: offsetY,
                lineageReveal: lineageReveal,
                layout: layout,
                selectedNodeId: selectedNodeId,
                ancestors: ancestors,
                descendants: descendants,
                companions: companions,
                showConceptualEdges: showConceptualEdges,
                isActive: true,
                fontScale: fontScale,
                palette: palette,
                reduceMotion: reduceMotion
            )
        } else {
            // Strictly 0 Canvas draw passes and 0 backing texture allocations while off-tab!
            Color.clear
                .accessibilityHidden(true)
        }
    }
}

/// Isolated zero-layout pre-warm observer gating off-main-thread `prewarmTypedHoles` and quiet
/// keep-alive mounting of `TypeclassHolesWorkspaceHost` strictly on `store.activeMode == .typeclass`
/// without causing `TypeclassDetailView.body` to observe `store.activeMode` or `store.selectedTypedHoleId`.
private struct TypeclassDetailPrewarmObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let isHolesActive: Bool
    let hasMountedGraph: Bool
    let hasMountedHoles: Bool
    let onMountGraph: () -> Void
    let onMountHoles: () -> Void

    var body: some View {
        let isTypeclassActive = store.activeMode == .typeclass
        let cacheKey = CurriculumRepository.typedHoleCacheKey(
            isHighContrast: palette.isHighContrast,
            fontScale: fontScale
        )
        let needsMountWarmup = !hasMountedHoles || !hasMountedGraph

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: "\(isTypeclassActive)::\(isHolesActive)::\(cacheKey)::\(needsMountWarmup)") {
                guard isTypeclassActive else { return }

                let priorityHoleId = store.selectedTypedHoleId ?? repository.typeclassGraph.typedHoles.first?.id

                if isHolesActive {
                    await repository.prewarmTypedHoles(
                        isHighContrast: palette.isHighContrast,
                        fontScale: fontScale,
                        priorityHoleId: priorityHoleId
                    )
                    guard !Task.isCancelled else { return }
                    if !hasMountedGraph {
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        guard !Task.isCancelled else { return }
                        onMountGraph()
                    }
                } else {
                    if !hasMountedHoles {
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        guard !Task.isCancelled else { return }
                    }
                    await repository.prewarmTypedHoles(
                        isHighContrast: palette.isHighContrast,
                        fontScale: fontScale,
                        priorityHoleId: priorityHoleId
                    )
                    guard !Task.isCancelled else { return }
                    if !hasMountedHoles {
                        onMountHoles()
                    }
                }
            }
    }
}
