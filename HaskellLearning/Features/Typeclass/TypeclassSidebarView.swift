import SwiftUI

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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var switchController = TypeclassSwitchController()
    @State private var selectionStore = TypeclassSidebarSelectionStore()
    @State private var localClusterFilter: String = TypeclassStudioCoordinator.shared.selectedClusterFilter
    @State private var graphSearchQuery: String = ""
    @State private var holeSearchQuery: String = ""
    @State private var graphFilterSettleToken: Int = 0

    // Pre-indexed sidebar caches updated strictly once on mount & on debounced search changes
    // (NEVER filtered inside `var body`; cluster chip switching is O(1) dictionary lookup < 0.05ms)
    @State private var indexedNodes: [IndexedTypeclassSidebarNode] = []
    @State private var unfilteredNodeGroups: [TypeclassSidebarGroup] = []
    @State private var unfilteredGroupsByClusterId: [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)] = [:]
    @State private var indexedHoles: [IndexedTypedHoleSidebarItem] = []
    @State private var filteredNodeGroups: [TypeclassSidebarGroup] = []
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
        selectionStore.prepareAdjacencyIfNeeded(dataset: dataset, repository: repository)
        selectionStore.syncGraphSelection(to: store.selectedTypeclassId ?? defaultNodeId)
        selectionStore.syncHoleSelection(
            to: store.selectedTypedHoleId ?? defaultHoleId,
            solvedIds: store.solvedTypedHoleIds
        )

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
            lastAppliedGraphQuery = graphSearchQuery
            lastAppliedGraphTaskKey = nextTaskKey
        }
        graphFilterSettleToken &+= 1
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
            // mounted permanently and glide purely on GPU (opacity + 4pt vertical settle, zero List teardown!).
            ZStack {
                TypeclassCrossfadeLayer(
                    isActive: isGraphSubmode,
                    duration: 0.20,
                    inactiveScale: 1.0,
                    inactiveOffsetY: 4.0,
                    useSpringSettle: true,
                    disableWhenInactive: true
                ) {
                    VStack(spacing: 0) {
                        graphSubheaderStrip
                        HairlineDivider()
                        List {
                            graphDirectorySections(groups: filteredNodeGroups)
                        }
                        .studioSidebarFilterSettle(trigger: graphFilterSettleToken, reduceMotion: reduceMotion)
                    }
                }

                TypeclassCrossfadeLayer(
                    isActive: !isGraphSubmode,
                    duration: 0.20,
                    inactiveScale: 1.0,
                    inactiveOffsetY: 4.0,
                    useSpringSettle: true,
                    disableWhenInactive: true
                ) {
                    VStack(spacing: 0) {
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
        .background {
            TypeclassSidebarSelectionBridge(
                selectionStore: selectionStore,
                defaultNodeId: defaultNodeId,
                defaultHoleId: defaultHoleId
            )
        }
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
                lastAppliedGraphQuery = graphSearchQuery
                lastAppliedGraphTaskKey = nextTaskKey
            }
            graphFilterSettleToken &+= 1
        }
    }

    @ViewBuilder
    private var graphSubheaderStrip: some View {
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
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
            .background(palette.sidebarBackground)
        }
    }

    @ViewBuilder
    private func graphDirectorySections(groups: [TypeclassSidebarGroup]) -> some View {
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
                        lastAppliedGraphQuery = ""
                        lastAppliedGraphTaskKey = "|ALL|\(dataset.nodes.count)"
                    }
                    graphFilterSettleToken &+= 1
                }
            }
        } else {
            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { entry in
                        TypeclassGraphSidebarRow(
                            node: entry.node,
                            rowState: selectionStore.graphRowState(for: entry.node.id),
                            selectionStore: selectionStore,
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
                        rowState: selectionStore.holeRowState(for: entry.holeId),
                        selectionStore: selectionStore
                    )
                }
            } header: {
                StudioSidebarSectionHeader("Hindley-Milner 推导题", countText: "\(items.count)")
            }
        }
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

/// Isolated zero-layout bridge observing `store.selectedTypeclassId`, `store.selectedTypedHoleId`,
/// and `store.solvedTypedHoleIds` so `TypeclassSidebarView.body` NEVER invalidates on row tap,
/// while pushing O(degree)/O(1) delta updates strictly to affected per-row observable boxes.
private struct TypeclassSidebarSelectionBridge: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let selectionStore: TypeclassSidebarSelectionStore
    let defaultNodeId: String?
    let defaultHoleId: String?

    var body: some View {
        let resolvedNodeId = store.selectedTypeclassId ?? defaultNodeId
        let resolvedHoleId = store.selectedTypedHoleId ?? defaultHoleId
        let solvedIds = store.solvedTypedHoleIds
        let datasetNodeCount = repository.typeclassGraph.nodes.count

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.prepareAdjacencyIfNeeded(dataset: repository.typeclassGraph, repository: repository)
                selectionStore.syncGraphSelection(to: resolvedNodeId, animated: false)
                selectionStore.syncHoleSelection(to: resolvedHoleId, solvedIds: solvedIds, animated: false)
            }
            .onChange(of: datasetNodeCount) { _, _ in
                selectionStore.prepareAdjacencyIfNeeded(dataset: repository.typeclassGraph, repository: repository)
                selectionStore.syncGraphSelection(to: resolvedNodeId, animated: false)
                selectionStore.syncHoleSelection(to: resolvedHoleId, solvedIds: solvedIds, animated: false)
            }
            .onChange(of: resolvedNodeId) { _, nextNodeId in
                selectionStore.syncGraphSelection(to: nextNodeId, animated: !reduceMotion)
            }
            .onChange(of: resolvedHoleId) { _, nextHoleId in
                selectionStore.syncHoleSelection(
                    to: nextHoleId,
                    solvedIds: store.solvedTypedHoleIds,
                    animated: !reduceMotion
                )
            }
            .onChange(of: solvedIds) { _, nextSolved in
                selectionStore.syncHoleSelection(
                    to: store.selectedTypedHoleId ?? defaultHoleId,
                    solvedIds: nextSolved,
                    animated: !reduceMotion
                )
            }
    }
}

private struct TypeclassGraphSidebarRowContent: View, Equatable {
    let nodeId: String
    let kindShort: String
    let isSelected: Bool
    let relation: TypeclassRowRelation
    let lastRelationLabel: String
    let selectionPulseToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let relationLabel = relation.label
        let hasRelation = relationLabel != nil
        let selectionAnimation: Animation? = reduceMotion ? nil : TypeclassSidebarMotion.selectionSpring

        HStack(alignment: .center, spacing: 9) {
            // Fixed-frame architectural node dot + unified pure-GPU dual-ring pulse (0% idle CPU)
            ZStack {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent,
                    baseSize: 11
                )

                Circle()
                    .fill(
                        isSelected
                            ? palette.accent
                            : (hasRelation ? palette.secondaryInk.opacity(0.76) : palette.structuralRule.opacity(0.72))
                    )
                    .frame(width: 6.5, height: 6.5)
                    .scaleEffect(isSelected ? 1.0 : (hasRelation ? 0.84 : 0.68))
                    .animation(selectionAnimation, value: isSelected)
                    .animation(selectionAnimation, value: hasRelation)
            }
            .frame(width: 12, height: max(14, round(14 * fontScale.scaleMultiplier)))
            .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(nodeId)
                    .font(EditorialFonts.scaledCode(
                        13.5,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ),
                        scale: fontScale
                    ))
                    .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
                    .allowsTightening(true)
                    .layoutPriority(2)
                    .animation(selectionAnimation, value: isSelected)

                Spacer(minLength: 4)

                // Constant-structure trailing ZStack: zero UICollectionView subview swap or width jitter
                ZStack(alignment: .trailing) {
                    Text(kindShort)
                        .font(EditorialFonts.scaledCode(10.5, weight: .regular, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .allowsTightening(true)
                        .scaleEffect(reduceMotion ? 1.0 : (hasRelation ? 0.92 : 1.0), anchor: .trailing)
                        .opacity(hasRelation ? 0 : 1)
                        .animation(selectionAnimation, value: hasRelation)
                        .animation(selectionAnimation, value: isSelected)
                        .accessibilityHidden(hasRelation)

                    Text(relationLabel ?? lastRelationLabel)
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.linen))
                        .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                        .scaleEffect(reduceMotion ? 1.0 : (hasRelation ? 1.0 : 0.84), anchor: .trailing)
                        .offset(x: reduceMotion ? 0 : (hasRelation ? 0 : 3))
                        .opacity(hasRelation ? 1 : 0)
                        .animation(selectionAnimation, value: hasRelation)
                        .accessibilityHidden(!hasRelation)
                }
                .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isSelected ? palette.tintedSelectionBorder : Color.clear,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.75
                )
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(alignment: .leading) {
            StudioSidebarSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                accentColor: palette.accent
            )
            .padding(.leading, 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

private struct TypeclassGraphSidebarRow: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let node: TypeclassNode
    let rowState: TypeclassSidebarRowState
    let selectionStore: TypeclassSidebarSelectionStore
    let studio: TypeclassStudioCoordinator

    var body: some View {
        let isSelected = rowState.isSelected
        let relation = rowState.relation
        let lastRelationLabel = rowState.lastRelationLabel
        let selectionPulseToken = rowState.selectionPulseToken
        let relationLabel = relation.label

        Button {
            StudioHaptics.selection()
            selectionStore.syncGraphSelection(
                to: node.id,
                animated: !reduceMotion,
                pulseIfAlreadySelected: true
            )
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if store.selectedTypeclassId != node.id {
                    store.selectedTypeclassId = node.id
                }
            }
            studio.requestFocus(on: node.id, in: repository, forceCenter: false)
        } label: {
            TypeclassGraphSidebarRowContent(
                nodeId: node.id,
                kindShort: node.kindShort,
                isSelected: isSelected,
                relation: relation,
                lastRelationLabel: lastRelationLabel,
                selectionPulseToken: selectionPulseToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("\(node.id)，模块 \(node.module)，种类 \(node.kindShort)\(relationLabel.map { "，\($0)" } ?? "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct TypedHoleSidebarRowContent: View, Equatable {
    let indexText: String
    let displayTitle: String
    let isSelected: Bool
    let isSolved: Bool
    let selectionPulseToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let selectionAnimation: Animation? = reduceMotion ? nil : TypeclassSidebarMotion.selectionSpring

        HStack(alignment: .center, spacing: 8) {
            StudioSidebarIndexBadge(
                indexText,
                isSelected: isSelected,
                isCompleted: isSolved
            )
            .animation(selectionAnimation, value: isSelected)
            .animation(selectionAnimation, value: isSolved)
            .background {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent,
                    baseSize: 16
                )
            }

            Text(displayTitle)
                .font(EditorialFonts.scaled(
                    13.5,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ),
                    scale: fontScale
                ))
                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(selectionAnimation, value: isSelected)

            // Always mounted constant-slot completion checkmark for smooth pure-GPU pop without row reflow
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.verified)
                .frame(width: 14, alignment: .trailing)
                .scaleEffect(reduceMotion ? 1.0 : (isSolved ? 1.0 : 0.45))
                .opacity(isSolved ? 1.0 : 0.0)
                .animation(selectionAnimation, value: isSolved)
                .animation(selectionAnimation, value: isSelected)
                .accessibilityHidden(true)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isSelected ? palette.tintedSelectionBorder : Color.clear,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.75
                )
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(alignment: .leading) {
            StudioSidebarSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                accentColor: palette.accent
            )
            .padding(.leading, 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

private struct TypedHoleSidebarRow: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let item: IndexedTypedHoleSidebarItem
    let rowState: TypedHoleSidebarRowState
    let selectionStore: TypeclassSidebarSelectionStore

    var body: some View {
        let isSelected = rowState.isSelected
        let isSolved = rowState.isSolved
        let selectionPulseToken = rowState.selectionPulseToken

        Button {
            guard !isSelected else { return }
            StudioHaptics.selection()
            selectionStore.syncHoleSelection(
                to: item.holeId,
                solvedIds: store.solvedTypedHoleIds,
                animated: !reduceMotion
            )
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.selectedTypedHoleId = item.holeId
            }
        } label: {
            TypedHoleSidebarRowContent(
                indexText: item.indexText,
                displayTitle: item.displayTitle,
                isSelected: isSelected,
                isSolved: isSolved,
                selectionPulseToken: selectionPulseToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("第 \(item.indexText) 题，\(item.fullTitle)\(isSolved ? "，已完成推导" : "")，推断类型 \(item.compactSignature)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Isolated 120fps Zoom Readout Leaf

struct TypeclassZoomPercentReadout: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let hud: TypeclassCameraHUDState

    var body: some View {
        Text("\(hud.zoomPercent)%")
            .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
            .foregroundStyle(palette.secondaryInk)
            .lineLimit(1)
            .frame(width: 44, alignment: .center)
            .accessibilityLabel("当前缩放比例 \(hud.zoomPercent)%")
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
