import SwiftUI
import UIKit

// MARK: - Typeclass Graph & Typed Holes View

/// Reconstructed iPadOS Typeclassopedia & Hindley-Milner workspace.
///
/// Architecture highlights:
/// - Adopts the unified `EditorialCatalogLayout` + `EditorialCatalogRow` directory system.
/// - Dynamically computes a zero-overlap, cluster-aware layered DAG layout (`TypeclassDAGLayoutEngine`)
///   for any valid Typeclassopedia DAG (cached per dataset/filter, never recomputed on pan/zoom frames).
/// - Renders cluster regions, obstacle-aware cubic Bézier edges, arrowheads, and active-lineage highlights
///   in a single high-performance SwiftUI `Canvas` with pure GPU transform pan/zoom (zero idle timers or background loops).
/// - Pairs with a collapsible editorial side Inspector (laws, minimal complete definition, syntax-highlighted
///   signatures, canonical instances, and cross-links to Chapters, Hackage, FP Patterns, and Typed Holes).
public struct TypeclassGraphView: View {
    private enum WorkspaceTab: String, CaseIterable, Identifiable {
        case lattice
        case typedHoles

        var id: String { rawValue }

        var title: String {
            switch self {
            case .lattice: return "类型类图谱"
            case .typedHoles: return "Typed Holes 推导台"
            }
        }

        var systemImage: String {
            switch self {
            case .lattice: return "point.3.connected.trianglepath.dotted"
            case .typedHoles: return "questionmark.square.dashed"
            }
        }
    }

    private enum HoleFilter: String, CaseIterable, Identifiable {
        case all
        case unsolved
        case solved

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "全部"
            case .unsolved: return "待推导"
            case .solved: return "已通过"
            }
        }
    }

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    // Workspace mode
    @State private var activeTab: WorkspaceTab = .lattice

    // Lattice catalog & filter state
    @State private var selectedClusterFilter: String = "ALL"
    @State private var latticeSearchQuery: String = ""
    @State private var showConceptualEdges: Bool = true
    @State private var isInspectorVisible: Bool = true
    @State private var isCompactCatalogPresented: Bool = false
    @State private var isCompactInspectorExpanded: Bool = true

    // Precomputed DAG layout cache (rebuilt ONLY when dataset or cluster filter changes)
    @State private var cachedLayout: TypeclassGraphLayout = .empty
    @State private var cachedLayoutKey: String = ""

    // Camera control triggers passed down cleanly to the isolated GPU canvas stage
    @State private var cameraRequest: GraphCameraRequest? = nil
    @State private var currentZoomPercent: Int = 100
    @State private var pendingFocusNodeId: String? = nil
    @State private var suppressAutoFocusForNodeId: String? = nil

    // Typed Holes workbench state
    @State private var selectedHoleId: String? = nil
    @State private var holeSearchQuery: String = ""
    @State private var holeFilter: String = HoleFilter.all.rawValue
    @State private var isCompactHoleCatalogPresented: Bool = false
    @State private var selectedCandidateByHole: [String: String] = [:]
    @State private var solvedHoleIds: Set<String> = []
    @State private var revealedStepsCountByHole: [String: Int] = [:]
    @State private var copiedFeedbackKey: String? = nil

    public init() {}

    // MARK: - Derived Data (O(1) Repository Lookups)

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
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
        guard let node = selectedNode else { return [] }
        return Set(node.companions ?? [])
    }

    private var layoutInvalidationKey: String {
        "\(dataset.nodes.count)-\(dataset.edges.count)-\(dataset.clusters.count)-\(selectedClusterFilter)"
    }

    private var clusterFilterOptions: [EditorialCatalogFilterOption] {
        var counts: [String: Int] = [:]
        for node in dataset.nodes {
            counts[node.cluster, default: 0] += 1
        }
        var options: [EditorialCatalogFilterOption] = [
            EditorialCatalogFilterOption(
                id: "ALL",
                title: "全部",
                count: dataset.nodes.count,
                systemImage: "square.grid.2x2"
            )
        ]
        for cluster in dataset.clusters {
            let c = counts[cluster.id] ?? 0
            guard c > 0 else { continue }
            options.append(
                EditorialCatalogFilterOption(
                    id: cluster.id,
                    title: shortClusterTitle(for: cluster),
                    count: c
                )
            )
        }
        return options
    }

    private var filteredCatalogGroups: [(cluster: TypeclassCluster, nodes: [TypeclassNode])] {
        let trimmed = latticeSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var byCluster: [String: [TypeclassNode]] = [:]

        for node in dataset.nodes {
            if selectedClusterFilter != "ALL" && node.cluster != selectedClusterFilter {
                continue
            }
            if !trimmed.isEmpty {
                let haystack = "\(node.id) \(node.module) \(node.kind) \(node.intuition) \(node.minimalDefinition)".lowercased()
                if !haystack.contains(trimmed) {
                    continue
                }
            }
            byCluster[node.cluster, default: []].append(node)
        }

        var groups: [(cluster: TypeclassCluster, nodes: [TypeclassNode])] = []
        for cluster in dataset.clusters {
            if let list = byCluster[cluster.id], !list.isEmpty {
                groups.append((cluster: cluster, nodes: list))
            }
        }
        return groups
    }

    private var activeHole: TypedHoleChallenge? {
        if let id = selectedHoleId,
           let matched = dataset.typedHoles.first(where: { $0.id == id }) {
            return matched
        }
        return dataset.typedHoles.first
    }

    private var filteredHoles: [(index: Int, hole: TypedHoleChallenge)] {
        let trimmed = holeSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filterMode = HoleFilter(rawValue: holeFilter) ?? .all

        return dataset.typedHoles.enumerated().compactMap { idx, hole in
            let isSolved = solvedHoleIds.contains(hole.id)
            switch filterMode {
            case .all: break
            case .unsolved: if isSolved { return nil }
            case .solved: if !isSolved { return nil }
            }

            if !trimmed.isEmpty {
                let haystack = "\(hole.title) \(hole.conceptTag) \(hole.inferredHoleType) \(hole.relatedTypeclass ?? "") \(hole.fullTemplate)".lowercased()
                if !haystack.contains(trimmed) { return nil }
            }
            return (idx, hole)
        }
    }

    // MARK: - Body

    public var body: some View {
        VStack(spacing: 0) {
            workspaceHeaderBar
            HairlineDivider()

            Group {
                switch activeTab {
                case .lattice:
                    latticeWorkspace
                case .typedHoles:
                    typedHolesWorkspace
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.canvas.ignoresSafeArea())
        .onAppear {
            syncInitialSelections()
            rebuildLayoutIfNeeded()
        }
        .onChange(of: layoutInvalidationKey) { _, _ in
            rebuildLayoutIfNeeded()
        }
        .onChange(of: store.selectedTypeclassId) { _, newId in
            guard let newId else { return }
            if suppressAutoFocusForNodeId == newId {
                suppressAutoFocusForNodeId = nil
                return
            }
            if activeTab != .lattice {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    activeTab = .lattice
                }
            }
            if selectedClusterFilter != "ALL",
               let node = repository.typeclassNode(id: newId),
               node.cluster != selectedClusterFilter {
                pendingFocusNodeId = newId
                selectedClusterFilter = "ALL"
            } else {
                cameraRequest = .focusNode(newId)
            }
        }
    }

    // MARK: - Top Header Bar (Zero Looping Animations)

    private var workspaceHeaderBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                headerIdentityBlock
                Spacer(minLength: 12)
                workspaceTabSwitcher
            }

            VStack(alignment: .leading, spacing: 10) {
                headerIdentityBlock
                workspaceTabSwitcher
            }
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 22 : 14)
        .padding(.vertical, 12)
        .background(palette.folio)
    }

    private var headerIdentityBlock: some View {
        HStack(spacing: 11) {
            EditorialStaticBrandMark(size: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text("TYPECLASSOPEDIA & HINDLEY-MILNER LAB")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)

                Text(activeTab == .lattice ? "Haskell 核心类型类代数图谱" : "Typed Holes (`_`) 类型推导实验台")
                    .font(EditorialFonts.subheading)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
            }
        }
    }

    private var workspaceTabSwitcher: some View {
        HStack(spacing: 6) {
            ForEach(WorkspaceTab.allCases) { tab in
                let isSelected = activeTab == tab
                let badgeCount = tab == .lattice ? dataset.nodes.count : dataset.typedHoles.count

                Button {
                    withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                        activeTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage)
                            .font(.caption.weight(.semibold))
                        Text(tab.title)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                        Text("\(badgeCount)")
                            .font(EditorialFonts.monoBadge)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color.white.opacity(0.22) : palette.linen)
                            )
                    }
                    .foregroundStyle(
                        isSelected
                            ? (palette.isDark ? Color(hex: 0x0F1115) : Color(hex: 0xFCFBF8))
                            : palette.ink
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                            .fill(isSelected ? palette.accent : palette.canvas)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                            .strokeBorder(isSelected ? palette.accent : palette.hairline, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .frame(minHeight: 36)
                .hoverEffect(.highlight)
                .accessibilityLabel("\(tab.title)，共 \(badgeCount) 项")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
            }
        }
    }

    // MARK: - Tab 1: Typeclassopedia Lattice (Unified EditorialCatalogLayout)

    @ViewBuilder
    private var latticeWorkspace: some View {
        if dataset.nodes.isEmpty {
            EditorialEmptyCatalogState(
                systemImage: "point.3.connected.trianglepath.dotted",
                title: "正在载入 Typeclassopedia 代数图谱",
                message: "核心类型类节点与超类关系即将就绪。",
                resetLabel: nil,
                onReset: nil
            )
        } else {
            EditorialCatalogLayout(
                sidebarWidth: EditorialMetrics.catalogWidth,
                compactTitle: "类型类目录",
                compactSelectionTitle: selectedNode?.id,
                isCompactCatalogPresented: $isCompactCatalogPresented
            ) {
                latticeCatalogSidebar
            } detail: {
                latticeDetailStage
            }
        }
    }

    private var latticeCatalogSidebar: some View {
        VStack(spacing: 0) {
            EditorialCatalogHeader(
                eyebrow: "TYPECLASSOPEDIA",
                title: "类型类目录",
                subtitle: "\(dataset.nodes.count) 个类型类 · \(dataset.edges.count) 条关系"
            ) {
                EditorialBadge("\(cachedLayout.nodes.count) 可见", tone: .accent)
            } controls: {
                VStack(spacing: 8) {
                    EditorialCatalogSearchBar(
                        text: $latticeSearchQuery,
                        placeholder: "搜索 Functor、Monad、模块…"
                    )
                    EditorialCatalogFilterStrip(
                        options: clusterFilterOptions,
                        selection: $selectedClusterFilter
                    )
                }
            }

            HairlineDivider()

            let groups = filteredCatalogGroups
            if groups.isEmpty {
                EditorialEmptyCatalogState(
                    systemImage: "magnifyingglass",
                    title: "未找到匹配的类型类",
                    message: "请尝试清空关键词或切换回“全部”分类。"
                ) {
                    latticeSearchQuery = ""
                    selectedClusterFilter = "ALL"
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(groups, id: \.cluster.id) { group in
                            EditorialCatalogSectionHeader(
                                group.cluster.labelZh,
                                countText: "\(group.nodes.count)"
                            )

                            ForEach(group.nodes) { node in
                                let isSelected = selectedNode?.id == node.id
                                let relationBadge = catalogRelationBadge(for: node.id)

                                EditorialCatalogRow(
                                    title: node.id,
                                    subtitle: node.module,
                                    tags: [node.kindShort],
                                    isSelected: isSelected,
                                    isMonospacedTitle: true,
                                    action: {
                                        selectNode(node.id, focusOnCanvas: true)
                                        isCompactCatalogPresented = false
                                    },
                                    leading: {
                                        Circle()
                                            .fill(clusterColor(for: node.cluster))
                                            .frame(width: 8, height: 8)
                                            .accessibilityHidden(true)
                                    },
                                    trailing: {
                                        if let badge = relationBadge {
                                            EditorialBadge(badge.text, tone: badge.tone)
                                        }
                                    }
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    @ViewBuilder
    private var latticeDetailStage: some View {
        if horizontalSizeClass == .regular {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    graphToolbarBar
                    HairlineDivider()
                    graphCanvasContainer
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if isInspectorVisible {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 1)
                        .accessibilityHidden(true)

                    ScrollView {
                        inspectorContent
                            .padding(18)
                    }
                    .frame(width: 356)
                    .background(palette.folio)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                }
            }
        } else {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 0) {
                        graphToolbarBar
                        HairlineDivider()
                        graphCanvasContainer
                            .frame(height: 400)
                    }
                    .background(palette.folio, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )

                    compactInspectorCard
                }
                .padding(14)
            }
        }
    }

    private var graphToolbarBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                graphLegendCluster
                Spacer(minLength: 8)
                graphCameraControls
            }

            VStack(alignment: .leading, spacing: 8) {
                graphCameraControls
                graphLegendCluster
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(palette.folio)
    }

    private var graphLegendCluster: some View {
        HStack(spacing: 10) {
            legendItem(color: palette.accent, dashed: false, label: "超类继承")

            Button {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    showConceptualEdges.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    HStack(spacing: 2) {
                        Capsule().fill(showConceptualEdges ? palette.warn : palette.mutedInk).frame(width: 4, height: 2)
                        Capsule().fill(showConceptualEdges ? palette.warn : palette.mutedInk).frame(width: 4, height: 2)
                        Capsule().fill(showConceptualEdges ? palette.warn : palette.mutedInk).frame(width: 4, height: 2)
                    }
                    Text("概念关联")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(showConceptualEdges ? palette.warn : palette.mutedInk)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                        .fill(showConceptualEdges ? palette.warnTint : palette.linen)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                        .strokeBorder(showConceptualEdges ? palette.warn.opacity(0.35) : palette.hairline, lineWidth: 0.75)
                )
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(showConceptualEdges ? "隐藏概念关联连线" : "显示概念关联连线")

            if let node = selectedNode {
                EditorialBadge("焦点 \(node.id)", tone: .accent)
            }
        }
    }

    private func legendItem(color: Color, dashed: Bool, label: String) -> some View {
        HStack(spacing: 5) {
            if dashed {
                HStack(spacing: 2) {
                    Capsule().fill(color).frame(width: 4, height: 2)
                    Capsule().fill(color).frame(width: 4, height: 2)
                    Capsule().fill(color).frame(width: 4, height: 2)
                }
                .accessibilityHidden(true)
            } else {
                Capsule()
                    .fill(color)
                    .frame(width: 16, height: 2.5)
                    .accessibilityHidden(true)
            }
            Text(label)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.secondaryInk)
        }
    }

    private var graphCameraControls: some View {
        HStack(spacing: 6) {
            Button {
                cameraRequest = .zoomBy(-0.2)
            } label: {
                Image(systemName: "minus.magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("缩小类型类图谱")

            Text("\(currentZoomPercent)%")
                .font(EditorialFonts.monoNumeral)
                .foregroundStyle(palette.secondaryInk)
                .frame(minWidth: 40)
                .accessibilityLabel("当前缩放比例 \(currentZoomPercent)%")

            Button {
                cameraRequest = .zoomBy(0.2)
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("放大类型类图谱")

            if let node = selectedNode, cachedLayout.nodesById[node.id] != nil {
                Button {
                    cameraRequest = .focusNode(node.id)
                } label: {
                    Label("聚焦", systemImage: "scope")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                .accessibilityLabel("将视图居中聚焦于 \(node.id)")
            }

            Button {
                cameraRequest = .fitToScreen
            } label: {
                Label("全景", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("缩放图谱以完整适配当前视口")

            if horizontalSizeClass == .regular {
                Button {
                    withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
                        isInspectorVisible.toggle()
                    }
                } label: {
                    Image(systemName: isInspectorVisible ? "sidebar.right" : "info.circle")
                        .font(.caption.weight(.semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: isInspectorVisible ? palette.accent : nil))
                .accessibilityLabel(isInspectorVisible ? "收起右侧详情检查器" : "展开右侧详情检查器")
            }
        }
    }

    private var graphCanvasContainer: some View {
        ZStack(alignment: .bottomLeading) {
            TypeclassGraphStageView(
                layout: cachedLayout,
                selectedNodeId: selectedNode?.id,
                ancestors: activeAncestors,
                descendants: activeDescendants,
                companions: activeCompanions,
                showConceptualEdges: showConceptualEdges,
                cameraRequest: $cameraRequest,
                reportedZoomPercent: $currentZoomPercent,
                onSelectNode: { nodeId in
                    selectNode(nodeId, focusOnCanvas: false)
                }
            )

            // Subtle floating lineage HUD pill (no blur/material overhead)
            if let node = selectedNode {
                lineageStatusPill(for: node)
                    .padding(12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func lineageStatusPill(for node: TypeclassNode) -> some View {
        HStack(spacing: 10) {
            Text(node.id)
                .font(EditorialFonts.codeCaption)
                .fontWeight(.bold)
                .foregroundStyle(palette.ink)

            Rectangle()
                .fill(palette.hairline)
                .frame(width: 1, height: 12)

            HStack(spacing: 4) {
                Circle().fill(palette.accent).frame(width: 6, height: 6)
                Text("超类 \(activeAncestors.count)")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.secondaryInk)
            }

            HStack(spacing: 4) {
                Circle().fill(palette.verified).frame(width: 6, height: 6)
                Text("子类 \(activeDescendants.count)")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.secondaryInk)
            }

            if !activeCompanions.isEmpty {
                HStack(spacing: 4) {
                    Circle().fill(palette.warn).frame(width: 6, height: 6)
                    Text("关联 \(activeCompanions.count)")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule()
                .fill(palette.folio.opacity(0.95))
        )
        .overlay(
            Capsule()
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(node.id)：超类 \(activeAncestors.count) 个，子类 \(activeDescendants.count) 个")
    }

    // MARK: - Side / Compact Inspector Panel

    private var compactInspectorCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    isCompactInspectorExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isCompactInspectorExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)

                    Text(selectedNode.map { "\($0.id) 详情检查器" } ?? "类型类检查器")
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(palette.ink)

                    Spacer()

                    if let node = selectedNode {
                        EditorialBadge(node.kindShort, tone: .accent)
                    }
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(isCompactInspectorExpanded ? "收起类型类详情面板" : "展开类型类详情面板")

            if isCompactInspectorExpanded {
                HairlineDivider()
                inspectorContent
                    .padding(16)
            }
        }
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var inspectorContent: some View {
        if let node = selectedNode {
            let relatedHoles = dataset.typedHoles.filter { $0.relatedTypeclass == node.id }
            let relatedPatterns = matchingPatterns(for: node)

            VStack(alignment: .leading, spacing: 16) {
                // Header: Name + Kind + Cluster + Module
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(node.id)
                            .font(EditorialFonts.chapterTitle)
                            .foregroundStyle(palette.ink)

                        Spacer(minLength: 4)

                        EditorialBadge(node.kind, tone: .accent)
                    }

                    HStack(spacing: 8) {
                        if let cluster = repository.typeclassCluster(id: node.cluster) {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(clusterColor(for: cluster.id))
                                    .frame(width: 6, height: 6)
                                Text(cluster.labelZh)
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(palette.secondaryInk)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(palette.linen, in: Capsule())
                        }

                        HStack(spacing: 4) {
                            Image(systemName: "shippingbox")
                                .font(.caption2)
                                .foregroundStyle(palette.mutedInk)
                            Text(node.module)
                                .font(EditorialFonts.codeCaption)
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(1)
                        }
                    }

                    Text(node.intuition)
                        .font(EditorialFonts.bodyProse)
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Superclasses / Subclasses / Companions quick jump chips
                if !node.superclasses.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
                    VStack(alignment: .leading, spacing: 8) {
                        if !node.superclasses.isEmpty {
                            relationChipRow(title: "超类", ids: node.superclasses, tone: .accent)
                        }
                        if !node.subclasses.isEmpty {
                            relationChipRow(title: "子类", ids: node.subclasses, tone: .verified)
                        }
                        if let companions = node.companions, !companions.isEmpty {
                            relationChipRow(title: "关联", ids: companions, tone: .warn)
                        }
                    }
                    .padding(12)
                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 1)
                    )
                }

                // Minimal Complete Definition
                if !node.minimalDefinition.isEmpty {
                    CodePlateView(
                        title: "最小完整定义 (MINIMAL)",
                        code: node.minimalDefinition,
                        languageLabel: "Pragma"
                    )
                }

                // Core Class Signature
                if !node.coreSignature.isEmpty {
                    CodePlateView(
                        title: "核心类定义",
                        code: node.coreSignature,
                        languageLabel: "Haskell"
                    )
                }

                // Cross-module actions (Chapters, Hackage, Typed Holes, FP Patterns)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            store.jumpToChapter(node.chapterId)
                        } label: {
                            Label("相关章节", systemImage: "book.closed")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                        .accessibilityLabel("跳转至\(node.chapterLabel)")

                        Button {
                            store.jumpToHackage(query: node.id)
                        } label: {
                            Label("Hackage 速查", systemImage: "books.vertical")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                        .accessibilityLabel("在 Hackage 中检索 \(node.id)")
                    }

                    Text(node.chapterLabel)
                        .font(EditorialFonts.footnote)
                        .foregroundStyle(palette.mutedInk)

                    if let firstHole = relatedHoles.first {
                        Button {
                            selectedHoleId = firstHole.id
                            withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                                activeTab = .typedHoles
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "questionmark.square.dashed")
                                    .font(.caption.weight(.semibold))
                                Text("演练相关 Typed Hole：\(firstHole.title)")
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Image(systemName: "arrow.right")
                                    .font(.caption2.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    }

                    if !relatedPatterns.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("相关实战模式")
                                .font(EditorialFonts.monoBadge)
                                .foregroundStyle(palette.mutedInk)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(relatedPatterns) { pattern in
                                        Button {
                                            store.jumpToPattern(pattern.id)
                                        } label: {
                                            EditorialBadge(pattern.title, tone: .neutral, systemImage: "square.stack.3d.up")
                                        }
                                        .buttonStyle(.plain)
                                        .hoverEffect(.highlight)
                                    }
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }

                HairlineDivider()

                // Algebraic Laws
                if !node.laws.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("代数定律（Laws）")
                            .font(EditorialFonts.cardTitle)
                            .foregroundStyle(palette.ink)

                        ForEach(node.laws) { law in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(law.name)
                                    .font(EditorialFonts.captionProse)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.accent)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(HaskellSyntaxHighlighter.highlight(law.equation, onDarkWell: true))
                                        .font(EditorialFonts.codeCaption)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                                Text(law.explanation)
                                    .font(EditorialFonts.footnote)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                        }
                    }
                }

                // Canonical Instances
                if !node.instances.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("经典实例（Instances）")
                            .font(EditorialFonts.cardTitle)
                            .foregroundStyle(palette.ink)

                        ForEach(node.instances) { inst in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(inst.typeName)
                                    .font(EditorialFonts.codeCaption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.ink)

                                Text(inst.behavior)
                                    .font(EditorialFonts.footnote)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)

                                if let example = inst.example, !example.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        Text(HaskellSyntaxHighlighter.highlight(example, onDarkWell: palette.isDark))
                                            .font(EditorialFonts.codeCaption)
                                            .textSelection(.enabled)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    .padding(.top, 2)
                                }
                            }
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.linen.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                        }
                    }
                }
            }
        } else {
            EditorialEmptyCatalogState(
                systemImage: "point.3.connected.trianglepath.dotted",
                title: "轻点任一类型类节点",
                message: "查看超类约束链、最小完整定义、代数定律与经典实例。",
                resetLabel: nil,
                onReset: nil
            )
        }
    }

    private func relationChipRow(title: String, ids: [String], tone: EditorialBadgeTone) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(title)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)
                .frame(width: 34, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ids, id: \.self) { targetId in
                        Button {
                            selectNode(targetId, focusOnCanvas: true)
                        } label: {
                            EditorialBadge(targetId, tone: tone)
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("切换焦点至\(title)节点 \(targetId)")
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: Typed Holes (`_`) Inference Workbench (Unified Catalog)

    @ViewBuilder
    private var typedHolesWorkspace: some View {
        if dataset.typedHoles.isEmpty {
            EditorialEmptyCatalogState(
                systemImage: "questionmark.square.dashed",
                title: "暂无 Typed Holes 挑战",
                message: "类型推导数据集尚未加载。",
                resetLabel: nil,
                onReset: nil
            )
        } else {
            EditorialCatalogLayout(
                sidebarWidth: EditorialMetrics.catalogWidth,
                compactTitle: "推导挑战目录",
                compactSelectionTitle: activeHole?.title,
                isCompactCatalogPresented: $isCompactHoleCatalogPresented
            ) {
                typedHolesCatalogSidebar
            } detail: {
                ScrollView {
                    if let hole = activeHole {
                        typedHoleDetailView(hole: hole)
                            .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                            .padding(.horizontal, horizontalSizeClass == .regular ? 28 : 16)
                            .padding(.vertical, 22)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
        }
    }

    private var typedHolesCatalogSidebar: some View {
        let totalCount = dataset.typedHoles.count
        let solvedCount = solvedHoleIds.count
        let progress = totalCount > 0 ? Double(solvedCount) / Double(totalCount) : 0
        let filterOptions: [EditorialCatalogFilterOption] = [
            EditorialCatalogFilterOption(id: HoleFilter.all.rawValue, title: "全部", count: totalCount),
            EditorialCatalogFilterOption(id: HoleFilter.unsolved.rawValue, title: "待推导", count: max(0, totalCount - solvedCount)),
            EditorialCatalogFilterOption(id: HoleFilter.solved.rawValue, title: "已通过", count: solvedCount)
        ]

        return VStack(spacing: 0) {
            EditorialCatalogHeader(
                eyebrow: "HINDLEY-MILNER LAB",
                title: "Typed Holes 挑战",
                subtitle: "已验证 \(solvedCount) / \(totalCount) 题",
                progress: progress
            ) {
                EditorialBadge("\(solvedCount)/\(totalCount)", tone: solvedCount == totalCount && totalCount > 0 ? .verified : .accent)
            } controls: {
                VStack(spacing: 8) {
                    EditorialCatalogSearchBar(
                        text: $holeSearchQuery,
                        placeholder: "搜索空洞类型、概念标签…"
                    )
                    EditorialCatalogFilterStrip(
                        options: filterOptions,
                        selection: $holeFilter
                    )
                }
            }

            HairlineDivider()

            let items = filteredHoles
            if items.isEmpty {
                EditorialEmptyCatalogState(
                    systemImage: "questionmark.square.dashed",
                    title: "没有匹配的推导题",
                    message: "尝试清空搜索词或切换到“全部”列表。"
                ) {
                    holeSearchQuery = ""
                    holeFilter = HoleFilter.all.rawValue
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(items, id: \.hole.id) { entry in
                            let isSelected = activeHole?.id == entry.hole.id
                            let isSolved = solvedHoleIds.contains(entry.hole.id)

                            EditorialCatalogRow(
                                title: entry.hole.title,
                                subtitle: "_ :: \(entry.hole.inferredHoleType)",
                                tags: [entry.hole.conceptTag],
                                isSelected: isSelected,
                                action: {
                                    selectHole(entry.hole.id)
                                    isCompactHoleCatalogPresented = false
                                },
                                leading: {
                                    EditorialCatalogIndexBadge(
                                        String(format: "%02d", entry.index + 1),
                                        isSelected: isSelected,
                                        isCompleted: isSolved
                                    )
                                },
                                trailing: {
                                    if isSolved {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(palette.verified)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    private func typedHoleDetailView(hole: TypedHoleChallenge) -> some View {
        let selectedCandidateId = selectedCandidateByHole[hole.id]
        let selectedCandidate = hole.candidates.first(where: { $0.id == selectedCandidateId })

        return VStack(alignment: .leading, spacing: 20) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    holeHeaderTitle(hole: hole)
                    Spacer(minLength: 8)
                    holeQuickButtons(hole: hole, selectedCandidate: selectedCandidate)
                }

                VStack(alignment: .leading, spacing: 10) {
                    holeHeaderTitle(hole: hole)
                    holeQuickButtons(hole: hole, selectedCandidate: selectedCandidate)
                }
            }

            holeExpressionPlate(hole: hole, selectedCandidate: selectedCandidate)

            if horizontalSizeClass == .regular {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 16) {
                        candidateSelectorSection(hole: hole, selectedCandidate: selectedCandidate)
                        if let candidate = selectedCandidate {
                            candidateEvaluationCard(hole: hole, candidate: candidate)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 16) {
                        ghcDiagnosticBox(hole: hole)
                        unificationTimelineSection(hole: hole)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                candidateSelectorSection(hole: hole, selectedCandidate: selectedCandidate)
                if let candidate = selectedCandidate {
                    candidateEvaluationCard(hole: hole, candidate: candidate)
                }
                ghcDiagnosticBox(hole: hole)
                unificationTimelineSection(hole: hole)
            }
        }
    }

    private func holeHeaderTitle(hole: TypedHoleChallenge) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                EditorialBadge(hole.conceptTag, tone: .accent, systemImage: "questionmark.square.dashed")
                EditorialBadge("_ :: \(hole.inferredHoleType)", tone: .neutral)
            }

            Text(hole.title)
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)
        }
    }

    private func holeQuickButtons(hole: TypedHoleChallenge, selectedCandidate: TypedHoleCandidate?) -> some View {
        let currentExpr = "\(hole.exprBefore)\(selectedCandidate?.code ?? hole.holeDisplay)\(hole.exprAfter)"
        let copyKey = "hole-expr-\(hole.id)"

        return HStack(spacing: 8) {
            if let relatedTC = hole.relatedTypeclass, repository.typeclassNode(id: relatedTC) != nil {
                Button {
                    selectNode(relatedTC, focusOnCanvas: true)
                    withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                        activeTab = .lattice
                    }
                } label: {
                    Label("查看 \(relatedTC) 图谱", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
            }

            Button {
                copyText(currentExpr, feedbackKey: copyKey)
            } label: {
                Label(copiedFeedbackKey == copyKey ? "已复制表达式" : "复制表达式", systemImage: copiedFeedbackKey == copyKey ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
        }
    }

    private func holeExpressionPlate(hole: TypedHoleChallenge, selectedCandidate: TypedHoleCandidate?) -> some View {
        let holeText = selectedCandidate?.code ?? hole.holeDisplay
        let holeAccent: Color = {
            guard let candidate = selectedCandidate else { return Color(hex: 0xDF8A5D) }
            return candidate.isValid ? palette.verified : palette.fault
        }()
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(holeAccent)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)

                    Text(selectedCandidate == nil ? "TYPED HOLE EXPRESSION" : (selectedCandidate?.isValid == true ? "UNIFIED EXPRESSION" : "TYPE MISMATCH"))
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(holeAccent)
                }

                Spacer()

                if selectedCandidate != nil {
                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                            _ = selectedCandidateByHole.removeValue(forKey: hole.id)
                        }
                    } label: {
                        Label("恢复 _ 空洞", systemImage: "arrow.counterclockwise")
                            .font(EditorialFonts.codeCaption)
                            .foregroundStyle(palette.codeMuted)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("重置表达式为空洞占位符")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.035))

            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 1)

            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .center, spacing: 0) {
                    if !hole.exprBefore.isEmpty {
                        Text(hole.exprBefore)
                            .font(.system(.title3, design: .monospaced))
                            .foregroundStyle(palette.codeInk)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Text(holeText)
                        .font(.system(.title3, design: .monospaced).weight(.bold))
                        .foregroundStyle(Color(hex: 0xFCFBF8))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(holeAccent.opacity(0.28))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(holeAccent, lineWidth: 1.75)
                        )
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 3)

                    if !hole.exprAfter.isEmpty {
                        Text(hole.exprAfter)
                            .font(.system(.title3, design: .monospaced))
                            .foregroundStyle(palette.codeInk)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(holeAccent.opacity(0.55), lineWidth: 1.25)
        )
        .draggable(filledExpression)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
    }

    private func candidateSelectorSection(hole: TypedHoleChallenge, selectedCandidate: TypedHoleCandidate?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "TEST CANDIDATE TERMS",
                title: "点击候选表达式填入 `_` 检验类型统一",
                subtitle: "合法候选项展示求值语义，类型冲突项展示真实 GHC 类型检查诊断。"
            )

            VStack(alignment: .leading, spacing: 10) {
                ForEach(hole.candidates) { candidate in
                    let isChosen = selectedCandidate?.id == candidate.id

                    let tintColor: Color = {
                        guard isChosen else { return palette.folio }
                        return candidate.isValid ? palette.verifiedTint : palette.faultTint
                    }()

                    let borderColor: Color = {
                        guard isChosen else { return palette.hairline }
                        return candidate.isValid ? palette.verified : palette.fault
                    }()

                    Button {
                        testCandidate(candidate, for: hole)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(systemName: isChosen ? (candidate.isValid ? "checkmark.circle.fill" : "xmark.octagon.fill") : "circle")
                                .font(.title3)
                                .foregroundStyle(isChosen ? (candidate.isValid ? palette.verified : palette.fault) : palette.mutedInk)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(candidate.code)
                                    .font(EditorialFonts.codeBody)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.ink)
                                    .multilineTextAlignment(.leading)

                                Text(":: \(candidate.typeSignature)")
                                    .font(EditorialFonts.codeCaption)
                                    .foregroundStyle(palette.secondaryInk)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            if isChosen {
                                EditorialBadge(
                                    candidate.isValid ? "类型匹配" : "类型冲突",
                                    tone: candidate.isValid ? .verified : .fault
                                )
                            } else {
                                Text("检验")
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(palette.accentTint, in: Capsule())
                            }
                        }
                        .padding(14)
                        .background(tintColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(borderColor, lineWidth: isChosen ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("候选表达式 \(candidate.code)，类型 \(candidate.typeSignature)")
                    .accessibilityValue(isChosen ? (candidate.isValid ? "已验证通过" : "类型不匹配") : "未检验")
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : [.isButton])
                }
            }
        }
        .padding(16)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    private func candidateEvaluationCard(hole: TypedHoleChallenge, candidate: TypedHoleCandidate) -> some View {
        let accent = candidate.isValid ? palette.verified : palette.fault
        let tint = candidate.isValid ? palette.verifiedTint : palette.faultTint
        let copyKey = "candidate-\(hole.id)-\(candidate.id)"
        let unifiedExpr = "\(hole.exprBefore)\(candidate.code)\(hole.exprAfter)"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: candidate.isValid ? "checkmark.seal.fill" : "exclamationmark.octagon.fill")
                    .font(.headline)
                    .foregroundStyle(accent)

                Text(candidate.isValid ? "Hindley-Milner 类型统一成功" : "GHC 类型检查拒绝此候选项")
                    .font(EditorialFonts.cardTitle)
                    .foregroundStyle(accent)

                Spacer()
            }

            if candidate.isValid, let evalResult = candidate.evalResult, !evalResult.isEmpty {
                HStack(spacing: 8) {
                    Text("求值结果")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.verified)
                    Text(evalResult)
                        .font(EditorialFonts.codeBody)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.ink)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.folio, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.verified.opacity(0.4), lineWidth: 1)
                )
            }

            if !candidate.isValid, let ghcError = candidate.ghcError, !ghcError.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(ghcError)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(Color(hex: 0xF19595))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.fault.opacity(0.6), lineWidth: 1)
                )
            }

            Text(candidate.explanation)
                .font(EditorialFonts.bodyProse)
                .foregroundStyle(palette.ink)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button {
                    copyText(unifiedExpr, feedbackKey: copyKey)
                } label: {
                    Label(copiedFeedbackKey == copyKey ? "已复制完整代码" : "复制完整表达式", systemImage: copiedFeedbackKey == copyKey ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: accent))

                Spacer()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(accent.opacity(0.55), lineWidth: 1.25)
        )
    }

    private func ghcDiagnosticBox(hole: TypedHoleChallenge) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.codeAccent)
                Text("GHC Typed Hole 编译器诊断输出")
                    .font(EditorialFonts.codeCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.codeInk)
                Spacer()
                Text("GHC 9.10")
                    .font(EditorialFonts.monoBadge)
                    .foregroundStyle(palette.codeMuted)
            }

            ScrollView(.horizontal, showsIndicators: true) {
                Text(hole.ghcHoleDiagnostic)
                    .font(EditorialFonts.codeCaption)
                    .foregroundStyle(palette.codeInk.opacity(0.92))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .lineSpacing(4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.structuralRule, lineWidth: 1)
        )
    }

    private func unificationTimelineSection(hole: TypedHoleChallenge) -> some View {
        let total = hole.unificationSteps.count
        let revealedCount = revealedStepsCountByHole[hole.id] ?? total

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "UNIFICATION DERIVATION",
                title: "逐步类型统一推导（\(revealedCount) / \(total)）",
                subtitle: "观察 Hindley-Milner 如何从外层上下文与函数签名收窄空洞类型。"
            ) {
                HStack(spacing: 6) {
                    if revealedCount < total {
                        Button {
                            withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                                revealedStepsCountByHole[hole.id] = min(revealedCount + 1, total)
                            }
                        } label: {
                            Label("下一步", systemImage: "plus.circle")
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    }

                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                            revealedStepsCountByHole[hole.id] = (revealedCount == total && total > 1) ? 1 : total
                        }
                    } label: {
                        Text(revealedCount == total ? "单步演练" : "显示全部")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(hole.unificationSteps.prefix(revealedCount).enumerated()), id: \.element.id) { idx, step in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 4) {
                            Text("\(step.step)")
                                .font(EditorialFonts.monoNumeral)
                                .fontWeight(.bold)
                                .foregroundStyle(palette.isDark ? Color(hex: 0x0F1115) : Color(hex: 0xFCFBF8))
                                .frame(width: 24, height: 24)
                                .background(palette.accent, in: Circle())

                            if idx < revealedCount - 1 {
                                Rectangle()
                                    .fill(palette.accent.opacity(0.32))
                                    .frame(width: 2)
                                    .frame(minHeight: 28)
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                EditorialBadge(step.source, tone: .accent)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(step.constraint)
                                        .font(EditorialFonts.codeCaption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.ink)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }

                            Text(step.detail)
                                .font(EditorialFonts.captionProse)
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                        )
                    }
                }
            }
        }
        .padding(16)
        .background(palette.folio, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }

    // MARK: - Helpers & Actions

    private func syncInitialSelections() {
        if store.selectedTypeclassId == nil {
            store.selectedTypeclassId = repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
        }
        if selectedHoleId == nil {
            selectedHoleId = dataset.typedHoles.first?.id
        }
    }

    private func rebuildLayoutIfNeeded() {
        let key = layoutInvalidationKey
        guard key != cachedLayoutKey else { return }
        cachedLayoutKey = key
        cachedLayout = TypeclassDAGLayoutEngine.compute(
            dataset: dataset,
            clusterFilter: selectedClusterFilter
        )
        if let pendingId = pendingFocusNodeId {
            pendingFocusNodeId = nil
            cameraRequest = .focusNode(pendingId)
        } else {
            cameraRequest = .fitToScreen
        }
    }

    private func selectNode(_ id: String, focusOnCanvas: Bool) {
        guard let node = repository.typeclassNode(id: id) else { return }
        let needsFilterReset = selectedClusterFilter != "ALL" && node.cluster != selectedClusterFilter
        if focusOnCanvas {
            if needsFilterReset {
                pendingFocusNodeId = id
                selectedClusterFilter = "ALL"
            }
            suppressAutoFocusForNodeId = id
        } else {
            suppressAutoFocusForNodeId = id
            if needsFilterReset {
                selectedClusterFilter = "ALL"
            }
        }
        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
            store.selectedTypeclassId = id
        }
        if focusOnCanvas && !needsFilterReset {
            cameraRequest = .focusNode(id)
        }
    }

    private func selectHole(_ id: String) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
            selectedHoleId = id
        }
    }

    private func testCandidate(_ candidate: TypedHoleCandidate, for hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
            selectedCandidateByHole[hole.id] = candidate.id
        }
        if candidate.isValid {
            let newlySolved = solvedHoleIds.insert(hole.id).inserted
            if newlySolved {
                store.triggerCelebration("Typed Hole 验证通过：\(candidate.code) :: \(hole.inferredHoleType)")
            }
        }
    }

    private func copyText(_ text: String, feedbackKey: String) {
        UIPasteboard.general.string = text
        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
            copiedFeedbackKey = feedbackKey
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            await MainActor.run {
                if copiedFeedbackKey == feedbackKey {
                    withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                        copiedFeedbackKey = nil
                    }
                }
            }
        }
    }

    private func catalogRelationBadge(for nodeId: String) -> (text: String, tone: EditorialBadgeTone)? {
        guard let currentId = selectedNode?.id, nodeId != currentId else { return nil }
        if activeAncestors.contains(nodeId) {
            return ("超类", .accent)
        }
        if activeDescendants.contains(nodeId) {
            return ("子类", .verified)
        }
        if activeCompanions.contains(nodeId) {
            return ("关联", .warn)
        }
        return nil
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

    private func shortClusterTitle(for cluster: TypeclassCluster) -> String {
        switch cluster.id {
        case "value-algebra": return "代数"
        case "container-effect": return "效应脊柱"
        case "mtl-effects": return "MTL"
        case "traversal-dual": return "遍历/变型"
        case "generalised-morphism": return "范畴/态射"
        default: return cluster.labelZh
        }
    }

    private func clusterColor(for clusterId: String) -> Color {
        switch clusterId {
        case "value-algebra": return palette.warn
        case "container-effect": return palette.accent
        case "mtl-effects": return palette.verified
        case "traversal-dual": return Color(hex: palette.isDark ? 0x9C92E8 : 0x5B4FA8)
        case "generalised-morphism": return Color(hex: palette.isDark ? 0xD996B8 : 0x8F4167)
        default: return palette.secondaryInk
        }
    }
}

// MARK: - Camera Command Model

private enum GraphCameraRequest: Equatable {
    case fitToScreen
    case focusNode(String)
    case zoomBy(CGFloat)
}

// MARK: - Isolated GPU-Accelerated Graph Stage (60/120fps Pan & Zoom)

private struct TypeclassGraphStageView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: TypeclassGraphLayout
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    @Binding var cameraRequest: GraphCameraRequest?
    @Binding var reportedZoomPercent: Int
    let onSelectNode: (String) -> Void

    // Committed viewport transform (applied purely on GPU layer — zero child relayout during drag/pinch!)
    @State private var scale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastViewportSize: CGSize = .zero
    @State private var hasFittedInitial: Bool = false

    // Live gesture deltas
    @GestureState private var liveMagnification: CGFloat = 1.0
    @GestureState private var liveTranslation: CGSize = .zero

    private var minZoom: CGFloat {
        let fit = computeFitScale(for: lastViewportSize)
        return min(0.42, max(0.28, fit * 0.72))
    }

    private let maxZoom: CGFloat = 2.15

    private var effectiveScale: CGFloat {
        min(max(scale * liveMagnification, minZoom), maxZoom)
    }

    private var effectiveOffset: CGSize {
        CGSize(
            width: offset.width + liveTranslation.width,
            height: offset.height + liveTranslation.height
        )
    }

    var body: some View {
        GeometryReader { geo in
            let viewport = geo.size

            let dragGesture = DragGesture(minimumDistance: 5)
                .updating($liveTranslation) { value, state, _ in
                    state = value.translation
                }
                .onEnded { value in
                    let candidate = CGSize(
                        width: offset.width + value.translation.width,
                        height: offset.height + value.translation.height
                    )
                    offset = clampedOffset(candidate, scale: scale, viewport: viewport)
                }

            let magnifyGesture = MagnifyGesture()
                .updating($liveMagnification) { value, state, _ in
                    state = value.magnification
                }
                .onEnded { value in
                    let nextScale = min(max(scale * value.magnification, minZoom), maxZoom)
                    scale = nextScale
                    offset = clampedOffset(offset, scale: nextScale, viewport: viewport)
                    reportedZoomPercent = Int((nextScale * 100).rounded())
                }

            ZStack {
                // Static crisp editorial paper/ink dot backdrop (drawn once, never animated)
                TypeclassDotBackdrop(palette: palette)
                    .equatable()

                // Single composited graph world transformed purely via scaleEffect + offset
                ZStack(alignment: .topLeading) {
                    // Layer 1: Cluster frames, Bézier edges, arrowheads, and collision-free edge labels in ONE Canvas
                    TypeclassGraphEdgesCanvas(
                        layout: layout,
                        selectedNodeId: selectedNodeId,
                        ancestors: ancestors,
                        descendants: descendants,
                        companions: companions,
                        showConceptualEdges: showConceptualEdges,
                        showMutedLabels: scale >= 0.78,
                        palette: palette
                    )
                    .equatable()
                    .frame(width: layout.canvasSize.width, height: layout.canvasSize.height)
                    .allowsHitTesting(false)

                    // Layer 2: Lightweight, shadow-free interactive node cards at fixed precomputed positions
                    ForEach(layout.nodes) { item in
                        TypeclassGraphNodeCard(
                            item: item,
                            role: nodeRole(for: item.node.id),
                            hasSelection: selectedNodeId != nil,
                            palette: palette,
                            onTap: {
                                onSelectNode(item.node.id)
                            }
                        )
                        .equatable()
                        .position(item.center)
                    }
                }
                .frame(width: layout.canvasSize.width, height: layout.canvasSize.height)
                .scaleEffect(effectiveScale, anchor: .center)
                .offset(effectiveOffset)
            }
            .frame(width: viewport.width, height: viewport.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(dragGesture)
            .simultaneousGesture(magnifyGesture)
            .onTapGesture(count: 2) {
                fitToViewport(viewport, animated: true)
            }
            .onAppear {
                lastViewportSize = viewport
                if viewport.width > 40 && viewport.height > 40 {
                    hasFittedInitial = true
                    if let pending = cameraRequest {
                        handleCameraRequest(pending, viewport: viewport)
                        cameraRequest = nil
                    } else {
                        fitToViewport(viewport, animated: false)
                    }
                }
            }
            .onChange(of: viewport) { _, newSize in
                guard newSize.width > 40, newSize.height > 40 else { return }
                let wasEmpty = lastViewportSize.width <= 40
                lastViewportSize = newSize
                if wasEmpty || !hasFittedInitial {
                    hasFittedInitial = true
                    if let pending = cameraRequest {
                        handleCameraRequest(pending, viewport: newSize)
                        cameraRequest = nil
                    } else {
                        fitToViewport(newSize, animated: false)
                    }
                } else {
                    offset = clampedOffset(offset, scale: scale, viewport: newSize)
                }
            }
            .onChange(of: cameraRequest) { _, request in
                guard let request else { return }
                handleCameraRequest(request, viewport: viewport)
                cameraRequest = nil
            }
        }
    }

    private func nodeRole(for nodeId: String) -> GraphNodeRole {
        if nodeId == selectedNodeId { return .selected }
        if ancestors.contains(nodeId) { return .ancestor }
        if descendants.contains(nodeId) { return .descendant }
        if companions.contains(nodeId) { return .companion }
        return .neutral
    }

    private func computeFitScale(for viewport: CGSize) -> CGFloat {
        guard viewport.width > 40, viewport.height > 40,
              layout.canvasSize.width > 10, layout.canvasSize.height > 10 else {
            return 0.75
        }
        let padX: CGFloat = 28
        let padY: CGFloat = 32
        let sx = (viewport.width - padX) / layout.canvasSize.width
        let sy = (viewport.height - padY) / layout.canvasSize.height
        return min(max(min(sx, sy), 0.34), 1.15)
    }

    private func fitToViewport(_ viewport: CGSize, animated: Bool) {
        let targetScale = computeFitScale(for: viewport)
        let apply = {
            scale = targetScale
            offset = .zero
            reportedZoomPercent = Int((targetScale * 100).rounded())
        }
        if animated && !reduceMotion {
            withAnimation(EditorialMotion.smooth) { apply() }
        } else {
            apply()
        }
    }

    private func handleCameraRequest(_ request: GraphCameraRequest, viewport: CGSize) {
        switch request {
        case .fitToScreen:
            fitToViewport(viewport, animated: true)

        case .zoomBy(let delta):
            let next = min(max(scale + delta, minZoom), maxZoom)
            let clamped = clampedOffset(offset, scale: next, viewport: viewport)
            let apply = {
                scale = next
                offset = clamped
                reportedZoomPercent = Int((next * 100).rounded())
            }
            if reduceMotion {
                apply()
            } else {
                withAnimation(EditorialMotion.snappy) { apply() }
            }

        case .focusNode(let nodeId):
            guard let target = layout.nodesById[nodeId] else { return }
            let fitScale = computeFitScale(for: viewport)
            let focusScale = min(max(max(scale, fitScale * 1.25), 0.88), 1.28)
            let dx = (layout.canvasSize.width * 0.5 - target.center.x) * focusScale
            let dy = (layout.canvasSize.height * 0.5 - target.center.y) * focusScale
            let targetOffset = clampedOffset(CGSize(width: dx, height: dy), scale: focusScale, viewport: viewport)
            let apply = {
                scale = focusScale
                offset = targetOffset
                reportedZoomPercent = Int((focusScale * 100).rounded())
            }
            if reduceMotion {
                apply()
            } else {
                withAnimation(EditorialMotion.smooth) { apply() }
            }
        }
    }

    private func clampedOffset(_ proposed: CGSize, scale: CGFloat, viewport: CGSize) -> CGSize {
        let scaledW = layout.canvasSize.width * scale
        let scaledH = layout.canvasSize.height * scale
        let limitX = max(140, scaledW * 0.52 + viewport.width * 0.18)
        let limitY = max(120, scaledH * 0.52 + viewport.height * 0.18)
        return CGSize(
            width: min(max(proposed.width, -limitX), limitX),
            height: min(max(proposed.height, -limitY), limitY)
        )
    }
}

// MARK: - Static Editorial Dot Backdrop

private struct TypeclassDotBackdrop: View, Equatable {
    let palette: EditorialPalette

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.palette == rhs.palette
    }

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.canvas))
            let spacing: CGFloat = 28
            let dotColor = palette.structuralRule.opacity(palette.isDark ? 0.18 : 0.15)
            var dots = Path()
            var y: CGFloat = spacing * 0.5
            while y < size.height {
                var x: CGFloat = spacing * 0.5
                while x < size.width {
                    dots.addEllipse(in: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                    x += spacing
                }
                y += spacing
            }
            context.fill(dots, with: .color(dotColor))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Single-Pass High-Performance Canvas for Clusters, Edges & Labels

private struct TypeclassGraphEdgesCanvas: View, Equatable {
    let layout: TypeclassGraphLayout
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let showMutedLabels: Bool
    let palette: EditorialPalette

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.layout == rhs.layout
            && lhs.selectedNodeId == rhs.selectedNodeId
            && lhs.ancestors == rhs.ancestors
            && lhs.descendants == rhs.descendants
            && lhs.companions == rhs.companions
            && lhs.showConceptualEdges == rhs.showConceptualEdges
            && lhs.showMutedLabels == rhs.showMutedLabels
            && lhs.palette == rhs.palette
    }

    var body: some View {
        Canvas { context, _ in
            drawClusters(in: &context)
            drawEdges(in: &context)
        }
    }

    private func drawClusters(in context: inout GraphicsContext) {
        let fill = palette.folio.opacity(palette.isDark ? 0.58 : 0.72)
        let stroke = palette.structuralRule.opacity(palette.isHighContrast ? 0.62 : 0.34)

        for clusterItem in layout.clusters {
            let rect = clusterItem.rect
            let rounded = Path(roundedRect: rect, cornerRadius: 16)
            context.fill(rounded, with: .color(fill))
            context.stroke(
                rounded,
                with: .color(stroke),
                style: StrokeStyle(lineWidth: 1.2, dash: [6, 5])
            )

            // Cluster accent dot + bilingual editorial header
            let accentColor = clusterAccent(for: clusterItem.cluster.id)
            let dotRect = CGRect(x: rect.minX + 18, y: rect.minY + 18, width: 8, height: 8)
            context.fill(Path(ellipseIn: dotRect), with: .color(accentColor))

            let zhTitle = Text(clusterItem.cluster.labelZh)
                .font(.system(size: 13.5, weight: .semibold, design: .serif))
                .foregroundStyle(palette.ink)
            context.draw(
                zhTitle,
                at: CGPoint(x: rect.minX + 33, y: rect.minY + 22),
                anchor: .leading
            )

            let enTitle = Text(clusterItem.cluster.labelEn.uppercased())
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.mutedInk)
            context.draw(
                enTitle,
                at: CGPoint(x: rect.minX + 33, y: rect.minY + 38),
                anchor: .leading
            )
        }
    }

    private func drawEdges(in context: inout GraphicsContext) {
        let hasFocus = selectedNodeId != nil

        // Two-pass rendering: dimmed background edges first, highlighted lineage edges crisp on top
        var highlightedEdges: [(edge: LaidOutGraphEdge, kind: HighlightEdgeKind)] = []

        for item in layout.edges {
            if !item.isSuperclass && !showConceptualEdges { continue }

            let kind = highlightKind(for: item)
            if kind != .dimmed {
                highlightedEdges.append((item, kind))
                continue
            }

            let baseColor: Color = item.isSuperclass
                ? palette.structuralRule.opacity(hasFocus ? 0.28 : 0.56)
                : palette.mutedInk.opacity(hasFocus ? 0.16 : 0.36)

            let style: StrokeStyle = item.isSuperclass
                ? StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                : StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round, dash: [6, 5])

            context.stroke(item.path, with: .color(baseColor), style: style)
            context.fill(item.arrowPath, with: .color(baseColor))

            if !hasFocus && showMutedLabels, let label = item.labelText, let pt = item.labelCenter {
                drawEdgeLabel(label, at: pt, color: palette.mutedInk, isHighlighted: false, in: &context)
            }
        }

        // Foreground highlighted lineage edges
        for entry in highlightedEdges {
            let item = entry.edge
            let color: Color = {
                switch entry.kind {
                case .ancestorChain: return palette.accent
                case .descendantChain: return palette.verified
                case .conceptualActive: return palette.warn
                case .dimmed: return palette.structuralRule
                }
            }()

            // Subtle under-glow stroke for clear crossing separation
            context.stroke(
                item.path,
                with: .color(palette.canvas.opacity(0.88)),
                style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round)
            )

            let style: StrokeStyle = item.isSuperclass
                ? StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                : StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round, dash: [7, 4.5])

            context.stroke(item.path, with: .color(color), style: style)
            context.fill(item.arrowPath, with: .color(color))

            if let label = item.labelText, let pt = item.labelCenter {
                drawEdgeLabel(label, at: pt, color: color, isHighlighted: true, in: &context)
            }
        }
    }

    private func drawEdgeLabel(
        _ label: String,
        at point: CGPoint,
        color: Color,
        isHighlighted: Bool,
        in context: inout GraphicsContext
    ) {
        let estimatedW = max(56, CGFloat(label.count) * 11.2 + 16)
        let pillH: CGFloat = 20
        let pillRect = CGRect(
            x: point.x - estimatedW * 0.5,
            y: point.y - pillH * 0.5,
            width: estimatedW,
            height: pillH
        )
        let pillPath = Path(roundedRect: pillRect, cornerRadius: 6)
        context.fill(pillPath, with: .color(palette.folio.opacity(isHighlighted ? 0.96 : 0.88)))
        context.stroke(
            pillPath,
            with: .color(isHighlighted ? color.opacity(0.65) : palette.hairline),
            style: StrokeStyle(lineWidth: isHighlighted ? 1.1 : 0.8)
        )

        let text = Text(label)
            .font(.system(size: 10.5, weight: isHighlighted ? .semibold : .medium, design: .monospaced))
            .foregroundStyle(color)
        context.draw(text, at: point, anchor: .center)
    }

    private enum HighlightEdgeKind {
        case dimmed
        case ancestorChain
        case descendantChain
        case conceptualActive
    }

    private func highlightKind(for item: LaidOutGraphEdge) -> HighlightEdgeKind {
        guard let selectedId = selectedNodeId else { return .dimmed }
        let from = item.edge.from
        let to = item.edge.to

        if item.isSuperclass {
            let ancestorSet = ancestors.union([selectedId])
            if ancestorSet.contains(from) && ancestorSet.contains(to) {
                return .ancestorChain
            }
            let descendantSet = descendants.union([selectedId])
            if descendantSet.contains(from) && descendantSet.contains(to) {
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

    private func clusterAccent(for clusterId: String) -> Color {
        switch clusterId {
        case "value-algebra": return palette.warn
        case "container-effect": return palette.accent
        case "mtl-effects": return palette.verified
        case "traversal-dual": return Color(hex: palette.isDark ? 0x9C92E8 : 0x5B4FA8)
        case "generalised-morphism": return Color(hex: palette.isDark ? 0xD996B8 : 0x8F4167)
        default: return palette.secondaryInk
        }
    }
}

// MARK: - Lightweight Shadow-Free Node Card

private enum GraphNodeRole {
    case selected
    case ancestor
    case descendant
    case companion
    case neutral
}

private struct TypeclassGraphNodeCard: View, Equatable {
    let item: LaidOutGraphNode
    let role: GraphNodeRole
    let hasSelection: Bool
    let palette: EditorialPalette
    let onTap: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item.id == rhs.item.id
            && lhs.item.rect == rhs.item.rect
            && lhs.role == rhs.role
            && lhs.hasSelection == rhs.hasSelection
            && lhs.palette == rhs.palette
    }

    private var isHighlighted: Bool {
        role != .neutral
    }

    private var backgroundColor: Color {
        switch role {
        case .selected: return palette.accent
        case .ancestor: return palette.accentTint
        case .descendant: return palette.verifiedTint
        case .companion: return palette.warnTint
        case .neutral: return palette.folio
        }
    }

    private var titleColor: Color {
        switch role {
        case .selected: return palette.isDark ? Color(hex: 0x0F1115) : Color(hex: 0xFCFBF8)
        default: return palette.ink
        }
    }

    private var subtitleColor: Color {
        switch role {
        case .selected: return titleColor.opacity(0.82)
        default: return palette.mutedInk
        }
    }

    private var borderColor: Color {
        switch role {
        case .selected: return palette.accentDeep
        case .ancestor: return palette.accent
        case .descendant: return palette.verified
        case .companion: return palette.warn
        case .neutral: return palette.structuralRule.opacity(0.75)
        }
    }

    private var rolePillText: String? {
        switch role {
        case .selected: return nil
        case .ancestor: return "超类"
        case .descendant: return "子类"
        case .companion: return "关联"
        case .neutral: return nil
        }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(item.node.id)
                        .font(.system(size: 14, weight: role == .selected ? .bold : .semibold, design: .monospaced))
                        .foregroundStyle(titleColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)

                    Spacer(minLength: 2)

                    if let pill = rolePillText {
                        Text(pill)
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(borderColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(palette.folio.opacity(0.88), in: Capsule())
                    }
                }

                Text(item.node.kindShort)
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(subtitleColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(width: item.rect.width, height: item.rect.height, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: role == .selected ? 2.2 : (isHighlighted ? 1.6 : 1.0))
            )
            .overlay {
                if role == .selected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(palette.accent.opacity(0.38), lineWidth: 3)
                        .padding(-4)
                }
            }
            .opacity(!hasSelection || isHighlighted ? 1.0 : 0.42)
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.node.id)，种类 \(item.node.kind)")
        .accessibilityHint("轻点查看详情并高亮超类与子类关系链")
        .accessibilityAddTraits(role == .selected ? [.isButton, .isSelected] : [.isButton])
    }
}

// MARK: - Dynamic Cluster-Aware Layered DAG Auto-Layout Engine

private struct LaidOutGraphCluster: Identifiable {
    let cluster: TypeclassCluster
    let rect: CGRect

    var id: String { cluster.id }
}

private struct LaidOutGraphNode: Identifiable {
    let node: TypeclassNode
    let rect: CGRect
    let layer: Int

    var id: String { node.id }
    var center: CGPoint { CGPoint(x: rect.midX, y: rect.midY) }
}

private struct LaidOutGraphEdge: Identifiable {
    let edge: TypeclassEdge
    let path: Path
    let arrowPath: Path
    let labelText: String?
    let labelCenter: CGPoint?
    let isSuperclass: Bool

    var id: String { edge.id }
}

private struct TypeclassGraphLayout: Equatable {
    let layoutKey: String
    let canvasSize: CGSize
    let clusters: [LaidOutGraphCluster]
    let nodes: [LaidOutGraphNode]
    let nodesById: [String: LaidOutGraphNode]
    let edges: [LaidOutGraphEdge]

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.layoutKey == rhs.layoutKey && lhs.canvasSize == rhs.canvasSize
    }

    static let empty = TypeclassGraphLayout(
        layoutKey: "empty",
        canvasSize: CGSize(width: 960, height: 560),
        clusters: [],
        nodes: [],
        nodesById: [:],
        edges: []
    )
}

private enum TypeclassDAGLayoutEngine {
    // Generous iPad logical typography & spacing constants
    private static let nodeWidth: CGFloat = 154
    private static let nodeHeight: CGFloat = 54
    private static let hGap: CGFloat = 32
    private static let vGap: CGFloat = 72
    private static let clusterPadX: CGFloat = 26
    private static let clusterPadTop: CGFloat = 58
    private static let clusterPadBottom: CGFloat = 24
    private static let clusterGapX: CGFloat = 56
    private static let clusterGapY: CGFloat = 58
    private static let outerMargin: CGFloat = 44

    /// Computes a deterministic, zero-overlap cluster-aware Sugiyama DAG layout for ANY valid
    /// Typeclassopedia dataset (full graph or cluster-filtered subset).
    static func compute(
        dataset: TypeclassGraphDataset,
        clusterFilter: String
    ) -> TypeclassGraphLayout {
        let visibleNodes: [TypeclassNode] = clusterFilter == "ALL"
            ? dataset.nodes
            : dataset.nodes.filter { $0.cluster == clusterFilter }

        guard !visibleNodes.isEmpty else { return .empty }

        let visibleNodeIds = Set(visibleNodes.map(\.id))
        let visibleEdges = dataset.edges.filter {
            visibleNodeIds.contains($0.from) && visibleNodeIds.contains($0.to)
        }

        // Preserve declared cluster order + synthesize fallback clusters if any node uses an undeclared cluster ID
        var nodesByCluster: [String: [TypeclassNode]] = [:]
        for node in visibleNodes {
            nodesByCluster[node.cluster, default: []].append(node)
        }

        var orderedClusters: [TypeclassCluster] = []
        var seenClusterIds: Set<String> = []
        for cluster in dataset.clusters {
            if let list = nodesByCluster[cluster.id], !list.isEmpty {
                orderedClusters.append(cluster)
                seenClusterIds.insert(cluster.id)
            }
        }
        for (cid, list) in nodesByCluster where !seenClusterIds.contains(cid) && !list.isEmpty {
            orderedClusters.append(TypeclassCluster(id: cid, labelZh: cid, labelEn: cid))
        }

        // Step 1: Compute internal topological layering + barycenter ordering for each cluster independently
        struct LocalClusterLayout {
            let cluster: TypeclassCluster
            let size: CGSize
            let localNodes: [(node: TypeclassNode, localRect: CGRect, layer: Int)]
        }

        var localLayouts: [String: LocalClusterLayout] = [:]
        for cluster in orderedClusters {
            let clusterNodes = nodesByCluster[cluster.id] ?? []
            let local = layoutSingleCluster(
                cluster: cluster,
                nodes: clusterNodes,
                allEdges: visibleEdges,
                isSingleClusterView: orderedClusters.count == 1
            )
            localLayouts[cluster.id] = LocalClusterLayout(
                cluster: cluster,
                size: local.size,
                localNodes: local.nodes
            )
        }

        // Step 2: Position cluster bounding boxes into a clean, guaranteed non-overlapping macro grid
        var clusterOrigins: [String: CGPoint] = [:]

        if orderedClusters.count == 1, let only = orderedClusters.first {
            clusterOrigins[only.id] = CGPoint(x: outerMargin, y: outerMargin)
        } else {
            // Semantic band placement for canonical Typeclassopedia clusters + automatic flow packing for any extras
            let canonicalTopIds = ["value-algebra", "container-effect", "traversal-dual"]
            let canonicalBottomIds = ["mtl-effects", "generalised-morphism"]

            let presentIds = Set(orderedClusters.map(\.id))
            let topRowIds = canonicalTopIds.filter { presentIds.contains($0) }
            let bottomRowIds = canonicalBottomIds.filter { presentIds.contains($0) }
            let extraIds = orderedClusters.map(\.id).filter {
                !canonicalTopIds.contains($0) && !canonicalBottomIds.contains($0)
            }

            // Place top row left-to-right
            var cursorX = outerMargin
            var topRowMaxY = outerMargin

            for cid in topRowIds {
                guard let box = localLayouts[cid] else { continue }
                clusterOrigins[cid] = CGPoint(x: cursorX, y: outerMargin)
                cursorX += box.size.width + clusterGapX
                topRowMaxY = max(topRowMaxY, outerMargin + box.size.height)
            }

            // Place bottom row respecting exact non-overlap beneath each column!
            var bottomCursorX = outerMargin
            var bottomRowMaxY = topRowMaxY

            for cid in bottomRowIds {
                guard let box = localLayouts[cid] else { continue }

                if cid == "generalised-morphism",
                   let travOrigin = clusterOrigins["traversal-dual"],
                   let travBox = localLayouts["traversal-dual"] {
                    // Tuck Generalised Morphisms directly beneath Traversal & Variance (left-aligned or centered)
                    let preferredX = travOrigin.x + max(0, (travBox.size.width - box.size.width) * 0.5)
                    let preferredY = travOrigin.y + travBox.size.height + clusterGapY
                    // Ensure zero collision with any bottom-left cluster (e.g. mtl-effects)
                    let mtlRight: CGFloat = {
                        if let mtlOrigin = clusterOrigins["mtl-effects"],
                           let mtlBox = localLayouts["mtl-effects"] {
                            return mtlOrigin.x + mtlBox.size.width + clusterGapX
                        }
                        return bottomCursorX
                    }()
                    let finalX = max(preferredX, mtlRight)
                    clusterOrigins[cid] = CGPoint(x: finalX, y: preferredY)
                    bottomCursorX = finalX + box.size.width + clusterGapX
                    bottomRowMaxY = max(bottomRowMaxY, preferredY + box.size.height)
                } else {
                    // Place mtl-effects below the taller of value-algebra and container-effect
                    let leftBottomY: CGFloat = {
                        var y = outerMargin
                        for leftId in ["value-algebra", "container-effect"] {
                            if let o = clusterOrigins[leftId], let b = localLayouts[leftId] {
                                y = max(y, o.y + b.size.height)
                            }
                        }
                        return y == outerMargin ? topRowMaxY : y
                    }()
                    let yPos = leftBottomY + clusterGapY
                    clusterOrigins[cid] = CGPoint(x: bottomCursorX, y: yPos)
                    bottomCursorX += box.size.width + clusterGapX
                    bottomRowMaxY = max(bottomRowMaxY, yPos + box.size.height)
                }
            }

            // Pack any unexpected / future clusters cleanly into an extra bottom row (zero overlap guaranteed)
            if !extraIds.isEmpty {
                var extraX = outerMargin
                let extraY = bottomRowMaxY + clusterGapY
                for cid in extraIds {
                    guard let box = localLayouts[cid] else { continue }
                    clusterOrigins[cid] = CGPoint(x: extraX, y: extraY)
                    extraX += box.size.width + clusterGapX
                }
            }
        }

        // Step 3: Materialize world-space clusters & nodes
        var laidOutClusters: [LaidOutGraphCluster] = []
        var laidOutNodes: [LaidOutGraphNode] = []
        var nodesById: [String: LaidOutGraphNode] = [:]
        var maxX: CGFloat = 0
        var maxY: CGFloat = 0

        for cluster in orderedClusters {
            guard let local = localLayouts[cluster.id],
                  let origin = clusterOrigins[cluster.id] else { continue }
            let worldClusterRect = CGRect(origin: origin, size: local.size)
            laidOutClusters.append(LaidOutGraphCluster(cluster: cluster, rect: worldClusterRect))
            maxX = max(maxX, worldClusterRect.maxX)
            maxY = max(maxY, worldClusterRect.maxY)

            for item in local.localNodes {
                let worldRect = item.localRect.offsetBy(dx: origin.x, dy: origin.y)
                let laid = LaidOutGraphNode(node: item.node, rect: worldRect, layer: item.layer)
                laidOutNodes.append(laid)
                nodesById[laid.id] = laid
            }
        }

        let canvasSize = CGSize(
            width: max(680, maxX + outerMargin),
            height: max(420, maxY + outerMargin)
        )

        // Step 4: Route obstacle-aware cubic Bézier edges with evenly distributed ports & non-overlapping labels
        let laidOutEdges = routeEdges(
            edges: visibleEdges,
            nodesById: nodesById,
            allNodes: laidOutNodes
        )

        return TypeclassGraphLayout(
            layoutKey: "\(clusterFilter)::\(laidOutNodes.count)::\(laidOutEdges.count)",
            canvasSize: canvasSize,
            clusters: laidOutClusters,
            nodes: laidOutNodes,
            nodesById: nodesById,
            edges: laidOutEdges
        )
    }

    // MARK: - Single Cluster Sugiyama Layering & Barycenter Ordering

    private static func layoutSingleCluster(
        cluster: TypeclassCluster,
        nodes: [TypeclassNode],
        allEdges: [TypeclassEdge],
        isSingleClusterView: Bool
    ) -> (size: CGSize, nodes: [(node: TypeclassNode, localRect: CGRect, layer: Int)]) {
        let clusterNodeIds = Set(nodes.map(\.id))
        let indexById = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($0.element.id, $0.offset) })

        // Build intra-cluster directed superclass graph
        var parents: [String: [String]] = [:]
        var children: [String: [String]] = [:]
        var inDegree: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })

        for edge in allEdges where edge.relation == "superclass" {
            guard clusterNodeIds.contains(edge.from), clusterNodeIds.contains(edge.to), edge.from != edge.to else {
                continue
            }
            children[edge.from, default: []].append(edge.to)
            parents[edge.to, default: []].append(edge.from)
            inDegree[edge.to, default: 0] += 1
        }

        // Kahn's topological sort + longest-path layering (with cycle-safe fallback)
        var layerOf: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })
        var queue = nodes.filter { (inDegree[$0.id] ?? 0) == 0 }.map(\.id)

        while !queue.isEmpty {
            let u = queue.removeFirst()
            let uLayer = layerOf[u] ?? 0
            for v in children[u] ?? [] {
                layerOf[v] = max(layerOf[v] ?? 0, uLayer + 1)
                let nextDeg = (inDegree[v] ?? 1) - 1
                inDegree[v] = nextDeg
                if nextDeg == 0 {
                    queue.append(v)
                }
            }
        }

        // Group into layers
        let maxLayer = layerOf.values.max() ?? 0
        var layers: [[TypeclassNode]] = Array(repeating: [], count: maxLayer + 1)
        for node in nodes {
            let l = layerOf[node.id] ?? 0
            layers[l].append(node)
        }

        // Keep single-cluster view compact if a single flat layer has many nodes (>4 -> wrap into 2 rows)
        if isSingleClusterView && layers.count == 1 && layers[0].count > 4 {
            let all = layers[0]
            let split = (all.count + 1) / 2
            layers = [Array(all.prefix(split)), Array(all.dropFirst(split))]
        }

        // Barycenter crossing minimization (4 alternating sweeps)
        if layers.count > 1 {
            var orderIndex: [String: CGFloat] = [:]
            func refreshIndices() {
                for row in layers {
                    for (idx, n) in row.enumerated() {
                        orderIndex[n.id] = CGFloat(idx)
                    }
                }
            }
            refreshIndices()

            for _ in 0..<2 {
                // Top-down pass
                for l in 1..<layers.count {
                    layers[l].sort { a, b in
                        let pa = parents[a.id] ?? []
                        let pb = parents[b.id] ?? []
                        let ba = pa.isEmpty ? (orderIndex[a.id] ?? 0) : pa.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(pa.count)
                        let bb = pb.isEmpty ? (orderIndex[b.id] ?? 0) : pb.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(pb.count)
                        if abs(ba - bb) > 0.01 { return ba < bb }
                        return (indexById[a.id] ?? 0) < (indexById[b.id] ?? 0)
                    }
                    refreshIndices()
                }
                // Bottom-up pass
                for l in stride(from: layers.count - 2, through: 0, by: -1) {
                    layers[l].sort { a, b in
                        let ca = children[a.id] ?? []
                        let cb = children[b.id] ?? []
                        let ba = ca.isEmpty ? (orderIndex[a.id] ?? 0) : ca.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(ca.count)
                        let bb = cb.isEmpty ? (orderIndex[b.id] ?? 0) : cb.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(cb.count)
                        if abs(ba - bb) > 0.01 { return ba < bb }
                        return (indexById[a.id] ?? 0) < (indexById[b.id] ?? 0)
                    }
                    refreshIndices()
                }
            }
        }

        // Compute exact bounding dimensions with guaranteed non-overlapping slots
        let maxCountInRow = max(1, layers.map(\.count).max() ?? 1)
        let rowGap: CGFloat = maxCountInRow >= 5 ? 24 : hGap
        let contentWidth = CGFloat(maxCountInRow) * nodeWidth + CGFloat(max(0, maxCountInRow - 1)) * rowGap
        let headerMinWidth: CGFloat = 210
        let innerWidth = max(contentWidth, headerMinWidth)

        let totalWidth = innerWidth + clusterPadX * 2
        let contentHeight = CGFloat(layers.count) * nodeHeight + CGFloat(max(0, layers.count - 1)) * vGap
        let totalHeight = clusterPadTop + contentHeight + clusterPadBottom

        // Assign centered x positions per layer, then gently align single-parent children beneath parents when safe
        var positionedById: [String: CGRect] = [:]
        var result: [(node: TypeclassNode, localRect: CGRect, layer: Int)] = []

        for (layerIdx, row) in layers.enumerated() {
            let rowWidth = CGFloat(row.count) * nodeWidth + CGFloat(max(0, row.count - 1)) * rowGap
            let startX = clusterPadX + (innerWidth - rowWidth) * 0.5
            let y = clusterPadTop + CGFloat(layerIdx) * (nodeHeight + vGap)

            var xs: [CGFloat] = row.enumerated().map { idx, _ in
                startX + CGFloat(idx) * (nodeWidth + rowGap)
            }

            // Gently align children toward their parent centers while enforcing strict min spacing
            if layerIdx > 0 {
                for (idx, node) in row.enumerated() {
                    let pIds = parents[node.id] ?? []
                    let pRects = pIds.compactMap { positionedById[$0] }
                    if !pRects.isEmpty {
                        let desiredCenterX = pRects.map(\.midX).reduce(0, +) / CGFloat(pRects.count)
                        let desiredX = min(max(desiredCenterX - nodeWidth * 0.5, clusterPadX), totalWidth - clusterPadX - nodeWidth)
                        xs[idx] = desiredX
                    }
                }
                // Enforce monotonic non-overlapping spacing left-to-right
                for idx in 1..<xs.count {
                    let minAllowed = xs[idx - 1] + nodeWidth + rowGap
                    if xs[idx] < minAllowed {
                        xs[idx] = minAllowed
                    }
                }
                // Clamp right overflow back leftwards if needed
                let maxAllowedRight = totalWidth - clusterPadX - nodeWidth
                if let last = xs.last, last > maxAllowedRight {
                    let shift = last - maxAllowedRight
                    for idx in xs.indices {
                        xs[idx] -= shift
                    }
                    for idx in stride(from: xs.count - 2, through: 0, by: -1) {
                        let maxAllowed = xs[idx + 1] - nodeWidth - rowGap
                        if xs[idx] > maxAllowed {
                            xs[idx] = maxAllowed
                        }
                    }
                }
            }

            for (idx, node) in row.enumerated() {
                let rect = CGRect(x: xs[idx], y: y, width: nodeWidth, height: nodeHeight)
                positionedById[node.id] = rect
                result.append((node: node, localRect: rect, layer: layerIdx))
            }
        }

        return (CGSize(width: totalWidth, height: totalHeight), result)
    }

    // MARK: - Obstacle-Aware Cubic Bézier Edge Router & Label Placement

    private enum PortSide {
        case top, bottom, left, right
    }

    private struct PortKey: Hashable {
        let nodeId: String
        let side: PortSide
    }

    private static func routeEdges(
        edges: [TypeclassEdge],
        nodesById: [String: LaidOutGraphNode],
        allNodes: [LaidOutGraphNode]
    ) -> [LaidOutGraphEdge] {
        // Assign natural exit/entry port sides for every edge
        var edgeSides: [String: (fromSide: PortSide, toSide: PortSide)] = [:]
        var portBuckets: [PortKey: [(edgeId: String, sortCoord: CGFloat)]] = [:]

        for edge in edges {
            guard let src = nodesById[edge.from], let dst = nodesById[edge.to] else { continue }
            let dx = dst.center.x - src.center.x
            let dy = dst.center.y - src.center.y

            let sides: (PortSide, PortSide) = {
                if edge.relation == "superclass" {
                    if dy > 28 {
                        return (.bottom, .top)
                    } else if dy < -28 {
                        return (.top, .bottom)
                    } else {
                        return dx >= 0 ? (.right, .left) : (.left, .right)
                    }
                } else {
                    if abs(dx) > abs(dy) * 1.15 {
                        return dx >= 0 ? (.right, .left) : (.left, .right)
                    } else {
                        return dy >= 0 ? (.bottom, .top) : (.top, .bottom)
                    }
                }
            }()

            edgeSides[edge.id] = sides
            let outSort = (sides.0 == .top || sides.0 == .bottom) ? dst.center.x : dst.center.y
            let inSort = (sides.1 == .top || sides.1 == .bottom) ? src.center.x : src.center.y
            portBuckets[PortKey(nodeId: src.id, side: sides.0), default: []].append((edge.id, outSort))
            portBuckets[PortKey(nodeId: dst.id, side: sides.1), default: []].append((edge.id, inSort))
        }

        // Sort each port bucket so adjacent outgoing/incoming arrows never twist at node borders
        var portOffsets: [String: (fromFrac: CGFloat, toFrac: CGFloat)] = [:]
        var fromFracByEdge: [String: CGFloat] = [:]
        var toFracByEdge: [String: CGFloat] = [:]

        for (key, list) in portBuckets {
            let sorted = list.sorted { $0.sortCoord < $1.sortCoord }
            let count = sorted.count
            for (idx, item) in sorted.enumerated() {
                let frac: CGFloat = count == 1
                    ? 0.5
                    : (0.18 + 0.64 * CGFloat(idx) / CGFloat(count - 1))
                if let sides = edgeSides[item.edgeId] {
                    if let edge = edges.first(where: { $0.id == item.edgeId }) {
                        if edge.from == key.nodeId && sides.fromSide == key.side {
                            fromFracByEdge[item.edgeId] = frac
                        }
                        if edge.to == key.nodeId && sides.toSide == key.side {
                            toFracByEdge[item.edgeId] = frac
                        }
                    }
                }
            }
        }
        for edge in edges {
            portOffsets[edge.id] = (fromFracByEdge[edge.id] ?? 0.5, toFracByEdge[edge.id] ?? 0.5)
        }

        var placedLabelRects: [CGRect] = []
        var result: [LaidOutGraphEdge] = []
        result.reserveCapacity(edges.count)

        for edge in edges {
            guard let src = nodesById[edge.from],
                  let dst = nodesById[edge.to],
                  let sides = edgeSides[edge.id] else { continue }

            let fracs = portOffsets[edge.id] ?? (0.5, 0.5)
            let start = portPoint(on: src.rect, side: sides.fromSide, fraction: fracs.fromFrac)
            let end = portPoint(on: dst.rect, side: sides.toSide, fraction: fracs.toFrac)

            let dist = hypot(end.x - start.x, end.y - start.y)
            let handle = min(max(dist * 0.36, 36), 140)

            var c1 = offsetPoint(start, along: sides.fromSide, distance: handle)
            var c2 = offsetPoint(end, along: sides.toSide, distance: handle)

            // Obstacle avoidance: nudge curve control points cleanly around any intermediate node boxes
            let obstacles = allNodes.filter { $0.id != src.id && $0.id != dst.id }
            let clearance = adjustControlPointsForObstacles(
                start: start,
                c1: c1,
                c2: c2,
                end: end,
                obstacles: obstacles
            )
            c1 = clearance.c1
            c2 = clearance.c2

            var path = Path()
            path.move(to: start)
            path.addCurve(to: end, control1: c1, control2: c2)

            let tangent = CGVector(dx: end.x - c2.x, dy: end.y - c2.y)
            let arrow = makeArrowhead(at: end, direction: tangent, size: edge.relation == "superclass" ? 9.5 : 8.2)

            var labelCenter: CGPoint? = nil
            if let label = edge.label, !label.isEmpty {
                labelCenter = chooseCollisionFreeLabelPoint(
                    label: label,
                    start: start,
                    c1: c1,
                    c2: c2,
                    end: end,
                    allNodes: allNodes,
                    placedLabels: &placedLabelRects
                )
            }

            result.append(
                LaidOutGraphEdge(
                    edge: edge,
                    path: path,
                    arrowPath: arrow,
                    labelText: edge.label,
                    labelCenter: labelCenter,
                    isSuperclass: edge.relation == "superclass"
                )
            )
        }

        return result
    }

    private static func portPoint(on rect: CGRect, side: PortSide, fraction: CGFloat) -> CGPoint {
        let f = min(max(fraction, 0.14), 0.86)
        switch side {
        case .top:    return CGPoint(x: rect.minX + rect.width * f, y: rect.minY)
        case .bottom: return CGPoint(x: rect.minX + rect.width * f, y: rect.maxY)
        case .left:   return CGPoint(x: rect.minX, y: rect.minY + rect.height * f)
        case .right:  return CGPoint(x: rect.maxX, y: rect.minY + rect.height * f)
        }
    }

    private static func offsetPoint(_ pt: CGPoint, along side: PortSide, distance: CGFloat) -> CGPoint {
        switch side {
        case .top:    return CGPoint(x: pt.x, y: pt.y - distance)
        case .bottom: return CGPoint(x: pt.x, y: pt.y + distance)
        case .left:   return CGPoint(x: pt.x - distance, y: pt.y)
        case .right:  return CGPoint(x: pt.x + distance, y: pt.y)
        }
    }

    private static func cubicPoint(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint, t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t
        let x = uuu * start.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + ttt * end.x
        let y = uuu * start.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + ttt * end.y
        return CGPoint(x: x, y: y)
    }

    private static func adjustControlPointsForObstacles(
        start: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        end: CGPoint,
        obstacles: [LaidOutGraphNode]
    ) -> (c1: CGPoint, c2: CGPoint) {
        func hitCount(_ a: CGPoint, _ b: CGPoint) -> Int {
            var hits = 0
            for step in 1...7 {
                let t = CGFloat(step) / 8.0
                let pt = cubicPoint(start: start, c1: a, c2: b, end: end, t: t)
                for obs in obstacles where obs.rect.insetBy(dx: -8, dy: -8).contains(pt) {
                    hits += 1
                    break
                }
            }
            return hits
        }

        if hitCount(c1, c2) == 0 {
            return (c1, c2)
        }

        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(hypot(dx, dy), 1)
        let nx = -dy / len
        let ny = dx / len

        var best = (c1, c2)
        var bestHits = hitCount(c1, c2)

        for mag in [CGFloat(54), 96, 145] {
            for sign in [CGFloat(1), -1] {
                let shiftX = nx * mag * sign
                let shiftY = ny * mag * sign
                let cand1 = CGPoint(x: c1.x + shiftX, y: c1.y + shiftY)
                let cand2 = CGPoint(x: c2.x + shiftX, y: c2.y + shiftY)
                let h = hitCount(cand1, cand2)
                if h < bestHits {
                    bestHits = h
                    best = (cand1, cand2)
                    if h == 0 { return best }
                }
            }
        }
        return best
    }

    private static func chooseCollisionFreeLabelPoint(
        label: String,
        start: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        end: CGPoint,
        allNodes: [LaidOutGraphNode],
        placedLabels: inout [CGRect]
    ) -> CGPoint {
        let estW = max(58, CGFloat(label.count) * 11.2 + 18)
        let estH: CGFloat = 22
        let candidateTs: [CGFloat] = [0.50, 0.40, 0.60, 0.32, 0.68]
        let normalOffsets: [CGFloat] = [0, -16, 16, -28, 28]

        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(hypot(dx, dy), 1)
        let nx = -dy / len
        let ny = dx / len

        for t in candidateTs {
            let base = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: t)
            for off in normalOffsets {
                let pt = CGPoint(x: base.x + nx * off, y: base.y + ny * off)
                let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - estH * 0.5, width: estW, height: estH)
                let hitsNode = allNodes.contains { $0.rect.insetBy(dx: -6, dy: -6).intersects(rect) }
                let hitsLabel = placedLabels.contains { $0.insetBy(dx: -4, dy: -4).intersects(rect) }
                if !hitsNode && !hitsLabel {
                    placedLabels.append(rect)
                    return pt
                }
            }
        }

        let fallback = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: 0.5)
        placedLabels.append(CGRect(x: fallback.x - estW * 0.5, y: fallback.y - estH * 0.5, width: estW, height: estH))
        return fallback
    }

    private static func makeArrowhead(at tip: CGPoint, direction: CGVector, size: CGFloat) -> Path {
        let length = hypot(direction.dx, direction.dy)
        guard length > 0.001 else { return Path() }
        let ux = direction.dx / length
        let uy = direction.dy / length
        let px = -uy
        let py = ux

        let base = CGPoint(x: tip.x - ux * size, y: tip.y - uy * size)
        let left = CGPoint(x: base.x + px * size * 0.44, y: base.y + py * size * 0.44)
        let right = CGPoint(x: base.x - px * size * 0.44, y: base.y - py * size * 0.44)

        var path = Path()
        path.move(to: tip)
        path.addLine(to: left)
        path.addLine(to: right)
        path.closeSubpath()
        return path
    }
}
