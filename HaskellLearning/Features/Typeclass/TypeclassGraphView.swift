import Observation
import SwiftUI
import UIKit

// MARK: - Cross-Column Typeclass Studio State (Scoped to Typeclass Module)

@MainActor
@Observable
private final class TypeclassStudioCoordinator {
    static let shared = TypeclassStudioCoordinator()

    // Graph filter & camera focus coordination between Sidebar and Detail
    var selectedClusterFilter: String = "ALL"
    var focusRequestToken: Int = 0
    var focusRequestNodeId: String? = nil

    // Typed Holes progress & filter coordination between Sidebar and Detail
    var holeFilterRaw: String = TypedHoleFilter.all.rawValue
    var solvedHoleIds: Set<String> = []
    var selectedCandidateByHole: [String: String] = [:]
    var revealedStepsCountByHole: [String: Int] = [:]
    var showGhcHintByHole: [String: Bool] = [:]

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

private enum TypedHoleFilter: String, CaseIterable, Identifiable {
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

private enum TypeclassClusterStyle {
    static func shortTitle(for cluster: TypeclassCluster) -> String {
        switch cluster.id {
        case "value-algebra": return "代数"
        case "container-effect": return "效应脊柱"
        case "mtl-effects": return "MTL"
        case "traversal-dual": return "遍历/变型"
        case "generalised-morphism": return "范畴/态射"
        default: return cluster.labelZh
        }
    }

    static func color(for clusterId: String, palette: EditorialPalette) -> Color {
        switch clusterId {
        case "value-algebra":
            return palette.warn
        case "container-effect":
            return palette.accent
        case "mtl-effects":
            return palette.verified
        case "traversal-dual":
            return Color(hex: palette.isDark ? 0xA89DF5 : 0x5E52B8)
        case "generalised-morphism":
            return Color(hex: palette.isDark ? 0xE299BE : 0x9C3E6E)
        default:
            return palette.secondaryInk
        }
    }
}

// MARK: - Unified Native Sidebar (`TypeclassSidebarView`)

/// Native iPadOS sidebar for the Typeclass Graph & Typed Holes studio.
/// Renders inside the single root `NavigationSplitView` sidebar using shared `StudioSidebar*` primitives.
public struct TypeclassSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var graphSearchQuery: String = ""
    @State private var holeSearchQuery: String = ""

    public init() {}

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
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

    private var submodeBinding: Binding<TypeclassSubmode> {
        Binding(
            get: { store.typeclassSubmode },
            set: { newMode in
                if reduceMotion {
                    store.typeclassSubmode = newMode
                } else {
                    withAnimation(EditorialMotion.quick) {
                        store.typeclassSubmode = newMode
                    }
                }
            }
        )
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

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId,
           let matched = dataset.typedHoles.first(where: { $0.id == id }) {
            return matched
        }
        return dataset.typedHoles.first
    }

    private var clusterFilterOptions: [StudioSidebarFilterOption] {
        var counts: [String: Int] = [:]
        for node in dataset.nodes {
            counts[node.cluster, default: 0] += 1
        }
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(
                id: "ALL",
                title: "全部",
                count: dataset.nodes.count,
                systemImage: "square.grid.2x2"
            )
        ]
        for cluster in dataset.clusters {
            let count = counts[cluster.id] ?? 0
            guard count > 0 else { continue }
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

    private var filteredNodeGroups: [(cluster: TypeclassCluster, nodes: [TypeclassNode])] {
        let trimmed = graphSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var byCluster: [String: [TypeclassNode]] = [:]

        for node in dataset.nodes {
            if studio.selectedClusterFilter != "ALL" && node.cluster != studio.selectedClusterFilter {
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

    private var visibleGraphNodeCount: Int {
        filteredNodeGroups.reduce(0) { $0 + $1.nodes.count }
    }

    private var filteredHoles: [(index: Int, hole: TypedHoleChallenge)] {
        let trimmed = holeSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filterMode = TypedHoleFilter(rawValue: studio.holeFilterRaw) ?? .all

        return dataset.typedHoles.enumerated().compactMap { idx, hole in
            let isSolved = studio.solvedHoleIds.contains(hole.id)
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

    public var body: some View {
        List {
            // Leading ungrouped control section: Segmented submode switcher + summary + filter strip
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("工作台模式", selection: submodeBinding) {
                        ForEach(TypeclassSubmode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityLabel("切换代数图谱与 Typed Holes")

                    if store.typeclassSubmode == .graph {
                        StudioSidebarHeader(
                            subtitle: "\(dataset.nodes.count) 个类型类 · \(dataset.edges.count) 条关系"
                        ) {
                            EditorialBadge("\(visibleGraphNodeCount) 项", tone: .accent)
                        } controls: {
                            StudioSidebarFilterStrip(
                                options: clusterFilterOptions,
                                selection: $studio.selectedClusterFilter
                            )
                        }
                    } else {
                        let total = dataset.typedHoles.count
                        let solved = studio.solvedHoleIds.count
                        let progress = total > 0 ? Double(solved) / Double(total) : 0
                        let holeFilterOptions: [StudioSidebarFilterOption] = [
                            StudioSidebarFilterOption(id: TypedHoleFilter.all.rawValue, title: "全部", count: total),
                            StudioSidebarFilterOption(id: TypedHoleFilter.unsolved.rawValue, title: "待推导", count: max(0, total - solved)),
                            StudioSidebarFilterOption(id: TypedHoleFilter.solved.rawValue, title: "已通过", count: solved)
                        ]

                        StudioSidebarHeader(
                            subtitle: "已验证 \(solved) / \(total) 题",
                            progress: progress
                        ) {
                            EditorialBadge(
                                "\(solved)/\(total)",
                                tone: solved == total && total > 0 ? .verified : .accent
                            )
                        } controls: {
                            StudioSidebarFilterStrip(
                                options: holeFilterOptions,
                                selection: $studio.holeFilterRaw
                            )
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            // Directory rows
            if store.typeclassSubmode == .graph {
                graphDirectorySections
            } else {
                typedHolesDirectorySections
            }
        }
        .studioSidebarStyle(title: "类型类图谱")
        .searchable(
            text: activeSearchBinding,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: store.typeclassSubmode == .graph
                ? "搜索 Functor、Monad、模块…"
                : "搜索空洞类型、概念标签…"
        )
    }

    @ViewBuilder
    private var graphDirectorySections: some View {
        let groups = filteredNodeGroups
        if dataset.nodes.isEmpty {
            StudioSidebarEmptyState(
                systemImage: "point.3.connected.trianglepath.dotted",
                title: "正在载入代数图谱",
                message: "核心类型类层级数据即将就绪。",
                resetLabel: nil,
                onReset: nil
            )
        } else if groups.isEmpty {
            StudioSidebarEmptyState(
                systemImage: "magnifyingglass",
                title: "未找到匹配的类型类",
                message: "请尝试清空关键词或切换回“全部”分类。"
            ) {
                graphSearchQuery = ""
                studio.selectedClusterFilter = "ALL"
            }
        } else {
            ForEach(groups, id: \.cluster.id) { group in
                Section {
                    ForEach(group.nodes) { node in
                        let isSelected = selectedNode?.id == node.id
                        let badge = relationBadge(for: node.id)

                        StudioSidebarRow(
                            title: node.id,
                            subtitle: "\(node.module) · \(node.kindShort)",
                            isSelected: isSelected,
                            isMonospacedTitle: true,
                            action: {
                                store.selectedTypeclassId = node.id
                                studio.requestFocus(on: node.id, in: repository)
                            },
                            leading: {
                                Circle()
                                    .fill(TypeclassClusterStyle.color(for: node.cluster, palette: palette))
                                    .frame(width: 8, height: 8)
                                    .accessibilityHidden(true)
                            },
                            trailing: {
                                if let badge {
                                    EditorialBadge(badge.text, tone: badge.tone)
                                }
                            }
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(group.cluster.labelZh, countText: "\(group.nodes.count)")
                }
            }
        }
    }

    @ViewBuilder
    private var typedHolesDirectorySections: some View {
        let items = filteredHoles
        if dataset.typedHoles.isEmpty {
            StudioSidebarEmptyState(
                systemImage: "questionmark.square.dashed",
                title: "暂无 Typed Holes 挑战",
                message: "类型推导数据集尚未加载。",
                resetLabel: nil,
                onReset: nil
            )
        } else if items.isEmpty {
            StudioSidebarEmptyState(
                systemImage: "questionmark.square.dashed",
                title: "没有匹配的推导题",
                message: "尝试清空搜索词或切换到“全部”列表。"
            ) {
                holeSearchQuery = ""
                studio.holeFilterRaw = TypedHoleFilter.all.rawValue
            }
        } else {
            Section {
                ForEach(items, id: \.hole.id) { entry in
                    let isSelected = activeHole?.id == entry.hole.id
                    let isSolved = studio.solvedHoleIds.contains(entry.hole.id)

                    StudioSidebarRow(
                        title: entry.hole.title,
                        subtitle: "`_ :: \(entry.hole.inferredHoleType)`",
                        isSelected: isSelected,
                        action: {
                            store.selectedTypedHoleId = entry.hole.id
                        },
                        leading: {
                            StudioSidebarIndexBadge(
                                String(format: "%02d", entry.index + 1),
                                isSelected: isSelected,
                                isCompleted: isSolved
                            )
                        },
                        trailing: {
                            if isSolved {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.verified)
                                    .accessibilityLabel("已验证")
                            }
                        }
                    )
                }
            } header: {
                StudioSidebarSectionHeader("Hindley-Milner 推导题", countText: "\(items.count)")
            }
        }
    }

    private func relationBadge(for nodeId: String) -> (text: String, tone: EditorialBadgeTone)? {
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
}

// MARK: - Full-Bleed Graph Studio & Typed Holes Detail (`TypeclassDetailView`)

/// Native iPadOS detail studio for the Typeclassopedia Graph (full-bleed GPU canvas + native `.inspector`)
/// and the Hindley-Milner Typed Holes inference workbench.
public struct TypeclassDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var studio = TypeclassStudioCoordinator.shared

    // Graph presentation & camera state
    @State private var showConceptualEdges: Bool = true
    @State private var isInspectorPresented: Bool = false
    @State private var isWideDetail: Bool = false
    @State private var userDidOverrideInspector: Bool = false
    @State private var cachedLayout: TypeclassGraphLayout = .empty
    @State private var cachedLayoutKey: String = ""
    @State private var cameraRequest: GraphCameraRequest? = nil
    @State private var currentZoomPercent: Int = 100
    @State private var pendingFocusNodeId: String? = nil

    // Copy feedback state
    @State private var copiedFeedbackKey: String? = nil

    public init() {}

    // MARK: - Derived Lookups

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

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId,
           let matched = dataset.typedHoles.first(where: { $0.id == id }) {
            return matched
        }
        return dataset.typedHoles.first
    }

    private var layoutInvalidationKey: String {
        "\(dataset.nodes.count)-\(dataset.edges.count)-\(dataset.clusters.count)-\(studio.selectedClusterFilter)"
    }

    private var inspectorPresentationBinding: Binding<Bool> {
        Binding(
            get: { store.typeclassSubmode == .graph && isInspectorPresented },
            set: { newValue in
                if store.typeclassSubmode == .graph {
                    userDidOverrideInspector = true
                    isInspectorPresented = newValue
                }
            }
        )
    }

    // MARK: - Body

    public var body: some View {
        Group {
            switch store.typeclassSubmode {
            case .graph:
                graphStudioStage
            case .typedHoles:
                typedHolesWorkbench
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .inspector(isPresented: inspectorPresentationBinding) {
            TypeclassInspectorContentView(
                node: selectedNode,
                dataset: dataset,
                repository: repository,
                onSelectRelatedNode: { targetId in
                    selectNode(targetId, focusOnCanvas: true, openInspector: true)
                },
                onOpenChapter: { chapterId in
                    store.jumpToChapter(chapterId)
                },
                onOpenHackage: { query in
                    store.jumpToHackage(query: query)
                },
                onOpenPattern: { patternId in
                    store.jumpToPattern(patternId)
                },
                onOpenTypedHole: { holeId in
                    store.jumpToTypedHole(holeId)
                }
            )
            .inspectorColumnWidth(min: 280, ideal: 310, max: 360)
        }
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width >= 720
        } action: { wide in
            isWideDetail = wide
            if !userDidOverrideInspector {
                isInspectorPresented = wide
            }
        }
        .toolbar {
            detailToolbarItems
        }
        .onAppear {
            syncInitialSelections()
            rebuildLayoutIfNeeded()
        }
        .onChange(of: layoutInvalidationKey) { _, _ in
            rebuildLayoutIfNeeded()
        }
        .onChange(of: studio.focusRequestToken) { _, _ in
            guard let targetId = studio.focusRequestNodeId else { return }
            if store.typeclassSubmode != .graph {
                store.typeclassSubmode = .graph
            }
            if cachedLayout.nodesById[targetId] != nil {
                cameraRequest = .focusNode(targetId)
            } else {
                pendingFocusNodeId = targetId
            }
            if isWideDetail && !isInspectorPresented {
                withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
                    isInspectorPresented = true
                }
            }
        }
        .onChange(of: store.selectedTypeclassId) { _, newId in
            guard let newId, store.typeclassSubmode == .graph else { return }
            if studio.selectedClusterFilter != "ALL",
               let node = repository.typeclassNode(id: newId),
               node.cluster != studio.selectedClusterFilter {
                pendingFocusNodeId = newId
                studio.selectedClusterFilter = "ALL"
            }
        }
    }

    // MARK: - Native Detail Toolbar

    @ToolbarContentBuilder
    private var detailToolbarItems: some ToolbarContent {
        if store.typeclassSubmode == .graph {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    userDidOverrideInspector = true
                    withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
                        isInspectorPresented.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.trailing")
                        .symbolVariant(isInspectorPresented ? .fill : .none)
                }
                .tint(isInspectorPresented ? palette.accent : nil)
                .accessibilityLabel(isInspectorPresented ? "隐藏类型类详情检查器" : "显示类型类详情检查器")
            }
        } else if let hole = activeHole {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let relatedTC = hole.relatedTypeclass, repository.typeclassNode(id: relatedTC) != nil {
                    Button {
                        selectNode(relatedTC, focusOnCanvas: true, openInspector: true)
                        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                            store.typeclassSubmode = .graph
                        }
                    } label: {
                        Label("查看 \(relatedTC)", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                    .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
                }

                let selectedCandidate = hole.candidates.first { $0.id == studio.selectedCandidateByHole[hole.id] }
                let expr = "\(hole.exprBefore)\(selectedCandidate?.code ?? hole.holeDisplay)\(hole.exprAfter)"
                let copyKey = "toolbar-hole-\(hole.id)"

                Button {
                    copyText(expr, feedbackKey: copyKey)
                } label: {
                    Image(systemName: copiedFeedbackKey == copyKey ? "checkmark" : "doc.on.doc")
                }
                .accessibilityLabel("复制当前表达式")
            }
        }
    }

    // MARK: - Full-Bleed Typeclass Graph Studio

    @ViewBuilder
    private var graphStudioStage: some View {
        if dataset.nodes.isEmpty {
            ContentUnavailableView(
                "正在载入 Typeclassopedia 代数图谱",
                systemImage: "point.3.connected.trianglepath.dotted",
                description: Text("核心类型类节点与超类关系即将就绪。")
            )
        } else {
            ZStack {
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
                        selectNode(nodeId, focusOnCanvas: false, openInspector: true)
                    }
                )
                .ignoresSafeArea(edges: .bottom)

                // Floating translucent native HUD layer (guaranteed single-line chips at all widths)
                VStack {
                    Spacer(minLength: 0)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .bottom, spacing: 12) {
                            if let node = selectedNode {
                                floatingLineageStatusPill(for: node)
                            }
                            Spacer(minLength: 8)
                            floatingCameraControlPill(compactLabels: false)
                        }

                        HStack(alignment: .bottom, spacing: 10) {
                            if let node = selectedNode {
                                floatingLineageStatusPill(for: node)
                            }
                            Spacer(minLength: 6)
                            floatingCameraControlPill(compactLabels: true)
                        }

                        VStack(alignment: .trailing, spacing: 8) {
                            if let node = selectedNode {
                                floatingLineageStatusPill(for: node)
                            }
                            floatingCameraControlPill(compactLabels: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func floatingLineageStatusPill(for node: TypeclassNode) -> some View {
        let content = HStack(spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(TypeclassClusterStyle.color(for: node.cluster, palette: palette))
                    .frame(width: 7, height: 7)
                Text(node.id)
                    .font(EditorialFonts.codeCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Rectangle()
                .fill(palette.hairline)
                .frame(width: 1, height: 12)

            HStack(spacing: 8) {
                lineageCounterDot(color: palette.accent, label: "超类", count: activeAncestors.count)
                lineageCounterDot(color: palette.verified, label: "子类", count: activeDescendants.count)
                if !activeCompanions.isEmpty {
                    lineageCounterDot(color: palette.warn, label: "关联", count: activeCompanions.count)
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 8)
        .fixedSize(horizontal: true, vertical: false)

        return Group {
            if #available(iOS 26.0, *) {
                content
                    .glassEffect(.regular, in: Capsule())
            } else {
                content
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(node.id)：超类 \(activeAncestors.count) 个，子类 \(activeDescendants.count) 个")
    }

    private func lineageCounterDot(color: Color, label: String, count: Int) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text("\(label) \(count)")
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func floatingCameraControlPill(compactLabels: Bool) -> some View {
        let controlsRow = HStack(spacing: 2) {
            // Conceptual edges toggle
            Button {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    showConceptualEdges.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    HStack(spacing: 2) {
                        Capsule()
                            .fill(showConceptualEdges ? palette.warn : palette.mutedInk)
                            .frame(width: 3.5, height: 2)
                        Capsule()
                            .fill(showConceptualEdges ? palette.warn : palette.mutedInk)
                            .frame(width: 3.5, height: 2)
                    }
                    Text("概念边")
                        .font(.caption.weight(showConceptualEdges ? .semibold : .medium))
                        .foregroundStyle(showConceptualEdges ? palette.warn : palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(
                    Capsule()
                        .fill(showConceptualEdges ? palette.warnTint : Color.clear)
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(showConceptualEdges ? "隐藏概念关联连线" : "显示概念关联连线")

            hudDivider

            // Zoom out
            Button {
                cameraRequest = .zoomBy(-0.2)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .frame(width: 28, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel("缩小图谱")

            // Static zoom readout (non-interactive status text)
            Text("\(currentZoomPercent)%")
                .font(EditorialFonts.monoNumeral)
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: 36)
                .accessibilityLabel("当前缩放比例 \(currentZoomPercent)%")

            // Zoom in
            Button {
                cameraRequest = .zoomBy(0.2)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .frame(width: 28, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel("放大图谱")

            hudDivider

            // Focus selected node
            if let node = selectedNode, cachedLayout.nodesById[node.id] != nil {
                Button {
                    cameraRequest = .focusNode(node.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "scope")
                            .font(.caption.weight(.semibold))
                        if !compactLabels {
                            Text("聚焦")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, compactLabels ? 8 : 9)
                    .frame(height: 32)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("将视图聚焦到 \(node.id)")
            }

            // Fit all nodes to screen
            Button {
                cameraRequest = .fitToScreen
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                        .font(.caption.weight(.semibold))
                    if !compactLabels {
                        Text("全景")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, compactLabels ? 8 : 9)
                .frame(height: 32)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel("缩放图谱以完整显示全景")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .fixedSize(horizontal: true, vertical: false)

        return Group {
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 12) {
                    controlsRow
                        .glassEffect(.regular, in: Capsule())
                }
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
            .frame(width: 1, height: 16)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }

    // MARK: - Refined Typed Holes Workbench

    @ViewBuilder
    private var typedHolesWorkbench: some View {
        if let hole = activeHole {
            let selectedCandidateId = studio.selectedCandidateByHole[hole.id]
            let selectedCandidate = hole.candidates.first(where: { $0.id == selectedCandidateId })

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    typedHoleHeader(hole: hole)
                    typedHoleExpressionPlate(hole: hole, selectedCandidate: selectedCandidate)

                    if isWideDetail {
                        HStack(alignment: .top, spacing: 24) {
                            VStack(alignment: .leading, spacing: 18) {
                                candidateListSection(hole: hole, selectedCandidate: selectedCandidate)
                                if let candidate = selectedCandidate {
                                    candidateVerificationPanel(hole: hole, candidate: candidate)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(alignment: .leading, spacing: 18) {
                                ghcHintDisclosurePanel(hole: hole)
                                unificationDerivationSection(hole: hole)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        candidateListSection(hole: hole, selectedCandidate: selectedCandidate)
                        if let candidate = selectedCandidate {
                            candidateVerificationPanel(hole: hole, candidate: candidate)
                        }
                        ghcHintDisclosurePanel(hole: hole)
                        unificationDerivationSection(hole: hole)
                    }
                }
                .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                .padding(.horizontal, isWideDetail ? 32 : 18)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .background(palette.canvas)
        } else {
            ContentUnavailableView(
                "暂无 Typed Holes 挑战",
                systemImage: "questionmark.square.dashed",
                description: Text("请从左侧目录选择一道类型推导题。")
            )
        }
    }

    private func typedHoleHeader(hole: TypedHoleChallenge) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                EditorialBadge(hole.conceptTag, tone: .accent, systemImage: "questionmark.square.dashed")
                EditorialBadge("_ :: \(hole.inferredHoleType)", tone: .neutral)
                if studio.solvedHoleIds.contains(hole.id) {
                    EditorialBadge("已验证", tone: .verified, systemImage: "checkmark.circle.fill")
                }
            }

            EditorialInlineText(
                hole.title,
                font: EditorialFonts.chapterTitle,
                color: palette.ink,
                codePointSize: 24,
                lineSpacing: 3,
                showCodeBackground: false
            )
        }
    }

    private func typedHoleExpressionPlate(
        hole: TypedHoleChallenge,
        selectedCandidate: TypedHoleCandidate?
    ) -> some View {
        let holeText = selectedCandidate?.code ?? hole.holeDisplay
        let holeAccent: Color = {
            guard let candidate = selectedCandidate else { return palette.warn }
            return candidate.isValid ? palette.verified : palette.fault
        }()
        let holeFillTint: Color = {
            guard let candidate = selectedCandidate else { return palette.warnTint }
            return candidate.isValid ? palette.verifiedTint : palette.faultTint
        }()
        let statusTitle: String = {
            guard let candidate = selectedCandidate else { return "TYPED HOLE EXPRESSION" }
            return candidate.isValid ? "TYPE UNIFIED" : "TYPE MISMATCH"
        }()
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"

        return VStack(alignment: .leading, spacing: 0) {
            // Tonal header bar
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(holeAccent)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)

                    Text(statusTitle)
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(holeAccent)
                        .tracking(0.4)
                }

                Spacer(minLength: 8)

                if selectedCandidate != nil {
                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                            _ = studio.selectedCandidateByHole.removeValue(forKey: hole.id)
                        }
                    } label: {
                        Label("恢复 _ 空洞", systemImage: "arrow.counterclockwise")
                            .font(EditorialFonts.codeCaption)
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(palette.canvas.opacity(palette.isDark ? 0.45 : 0.8), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("重置表达式为空洞占位符")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(palette.codeHeader)

            HairlineDivider()

            // Crisp syntax-highlighted Haskell prompt with highlighted `_hole`
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .center, spacing: 0) {
                    if !hole.exprBefore.isEmpty {
                        Text(HaskellSyntaxHighlighter.highlight(hole.exprBefore, onDarkWell: palette.isDark))
                            .font(.system(.title3, design: .monospaced))
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Text(holeText)
                        .font(.system(.title3, design: .monospaced).weight(.bold))
                        .foregroundStyle(holeAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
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

                    if !hole.exprAfter.isEmpty {
                        Text(HaskellSyntaxHighlighter.highlight(hole.exprAfter, onDarkWell: palette.isDark))
                            .font(.system(.title3, design: .monospaced))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 22)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(
                    selectedCandidate != nil ? holeAccent.opacity(0.45) : palette.hairline,
                    lineWidth: selectedCandidate != nil ? 1.25 : 0.5
                )
        )
        .draggable(filledExpression)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
    }

    private func candidateListSection(
        hole: TypedHoleChallenge,
        selectedCandidate: TypedHoleCandidate?
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "TEST CANDIDATE TERMS",
                title: "选择候选表达式填入 `_`",
                subtitle: "合法候选项展示求值结果，冲突项展示真实 GHC 类型检查诊断。"
            )

            VStack(alignment: .leading, spacing: 8) {
                ForEach(hole.candidates) { candidate in
                    let isChosen = selectedCandidate?.id == candidate.id
                    let surfaceColor: Color = {
                        guard isChosen else { return palette.folio }
                        return candidate.isValid ? palette.verifiedTint : palette.faultTint
                    }()
                    let statusColor: Color = candidate.isValid ? palette.verified : palette.fault

                    Button {
                        testCandidate(candidate, for: hole)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(
                                systemName: isChosen
                                    ? (candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    : "circle"
                            )
                            .font(.title3)
                            .foregroundStyle(isChosen ? statusColor : palette.mutedInk)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(HaskellSyntaxHighlighter.highlight(candidate.code, onDarkWell: palette.isDark))
                                    .font(EditorialFonts.codeBody)
                                    .fontWeight(.semibold)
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
                                Text("验证")
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(palette.accentTint, in: Capsule())
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(surfaceColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(
                                    isChosen ? statusColor.opacity(0.6) : (palette.isHighContrast ? palette.hairline : Color.clear),
                                    lineWidth: isChosen ? 1.25 : 0.5
                                )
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
    }

    private func candidateVerificationPanel(
        hole: TypedHoleChallenge,
        candidate: TypedHoleCandidate
    ) -> some View {
        let accent = candidate.isValid ? palette.verified : palette.fault
        let tint = candidate.isValid ? palette.verifiedTint : palette.faultTint
        let copyKey = "candidate-\(hole.id)-\(candidate.id)"
        let unifiedExpr = "\(hole.exprBefore)\(candidate.code)\(hole.exprAfter)"

        return HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accent)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: candidate.isValid ? "checkmark.seal.fill" : "exclamationmark.octagon.fill")
                        .font(.headline)
                        .foregroundStyle(accent)

                    Text(candidate.isValid ? "Hindley-Milner 类型统一成功" : "GHC 类型检查拒绝此候选项")
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(accent)

                    Spacer(minLength: 8)

                    Button {
                        copyText(unifiedExpr, feedbackKey: copyKey)
                    } label: {
                        Label(
                            copiedFeedbackKey == copyKey ? "已复制" : "复制代码",
                            systemImage: copiedFeedbackKey == copyKey ? "checkmark" : "doc.on.doc"
                        )
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: accent))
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
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if !candidate.isValid, let ghcError = candidate.ghcError, !ghcError.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(ghcError)
                            .font(EditorialFonts.codeCaption)
                            .foregroundStyle(palette.fault)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                EditorialInlineText(
                    candidate.explanation,
                    font: EditorialFonts.bodyProse,
                    color: palette.ink,
                    codePointSize: 14,
                    lineSpacing: 5
                )
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(tint)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
    }

    private func ghcHintDisclosurePanel(hole: TypedHoleChallenge) -> some View {
        let isRevealed = studio.showGhcHintByHole[hole.id] ?? true

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    studio.showGhcHintByHole[hole.id] = !isRevealed
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "terminal")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.codeAccent)

                    Text("GHC Typed Hole 编译器提示")
                        .font(EditorialFonts.codeCaption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Text("GHC 9.10")
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(palette.codeMuted)

                    Image(systemName: isRevealed ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(palette.codeHeader)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(isRevealed ? "收起 GHC 编译器提示" : "展开 GHC 编译器提示")

            if isRevealed {
                HairlineDivider()

                ScrollView(.horizontal, showsIndicators: true) {
                    Text(hole.ghcHoleDiagnostic)
                        .font(EditorialFonts.codeCaption)
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .lineSpacing(4)
                        .padding(14)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    private func unificationDerivationSection(hole: TypedHoleChallenge) -> some View {
        let total = hole.unificationSteps.count
        let revealedCount = studio.revealedStepsCountByHole[hole.id] ?? total

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                eyebrow: "UNIFICATION DERIVATION",
                title: "逐步类型统一推导（\(revealedCount)/\(total)）",
                subtitle: "观察 Hindley-Milner 如何从外层上下文逐步收窄 `_` 空洞类型。"
            ) {
                HStack(spacing: 6) {
                    if revealedCount < total {
                        Button {
                            withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                                studio.revealedStepsCountByHole[hole.id] = min(revealedCount + 1, total)
                            }
                        } label: {
                            Label("下一步", systemImage: "plus.circle")
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                    }

                    Button {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                            studio.revealedStepsCountByHole[hole.id] = (revealedCount == total && total > 1) ? 1 : total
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
                                .foregroundStyle(palette.accentForeground)
                                .frame(width: 24, height: 24)
                                .background(palette.accent, in: Circle())

                            if idx < revealedCount - 1 {
                                Rectangle()
                                    .fill(palette.accent.opacity(0.28))
                                    .frame(width: 2)
                                    .frame(minHeight: 26)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                EditorialBadge(step.source, tone: .accent)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(HaskellSyntaxHighlighter.highlight(step.constraint, onDarkWell: palette.isDark))
                                        .font(EditorialFonts.codeCaption)
                                        .fontWeight(.semibold)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }

                            EditorialInlineText(
                                step.detail,
                                font: EditorialFonts.captionProse,
                                color: palette.secondaryInk,
                                codePointSize: 13,
                                lineSpacing: 4
                            )
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.folio, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
    }

    // MARK: - Actions & Helpers

    private func syncInitialSelections() {
        if store.selectedTypeclassId == nil {
            store.selectedTypeclassId = repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
        }
        if store.selectedTypedHoleId == nil {
            store.selectedTypedHoleId = dataset.typedHoles.first?.id
        }
    }

    private func rebuildLayoutIfNeeded() {
        let key = layoutInvalidationKey
        guard key != cachedLayoutKey else { return }
        cachedLayoutKey = key
        cachedLayout = TypeclassDAGLayoutEngine.compute(
            dataset: dataset,
            clusterFilter: studio.selectedClusterFilter
        )
        if let pendingId = pendingFocusNodeId {
            pendingFocusNodeId = nil
            cameraRequest = .focusNode(pendingId)
        } else {
            cameraRequest = .fitToScreen
        }
    }

    private func selectNode(_ id: String, focusOnCanvas: Bool, openInspector: Bool) {
        guard let node = repository.typeclassNode(id: id) else { return }
        let needsFilterReset = studio.selectedClusterFilter != "ALL" && node.cluster != studio.selectedClusterFilter
        if needsFilterReset {
            if focusOnCanvas {
                pendingFocusNodeId = id
            }
            studio.selectedClusterFilter = "ALL"
        }

        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
            store.selectedTypeclassId = id
            if openInspector && !isInspectorPresented {
                userDidOverrideInspector = true
                isInspectorPresented = true
            }
        }

        if focusOnCanvas && !needsFilterReset {
            cameraRequest = .focusNode(id)
        }
    }

    private func testCandidate(_ candidate: TypedHoleCandidate, for hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
            studio.selectedCandidateByHole[hole.id] = candidate.id
        }
        if candidate.isValid {
            let newlySolved = studio.solvedHoleIds.insert(hole.id).inserted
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
}

// MARK: - Backwards-Compatible Entrypoint Shim

public struct TypeclassGraphView: View {
    public init() {}

    public var body: some View {
        TypeclassDetailView()
    }
}

// MARK: - Native iPadOS Inspector Panel (`TypeclassInspectorContentView`)

private struct TypeclassInspectorContentView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    let node: TypeclassNode?
    let dataset: TypeclassGraphDataset
    let repository: CurriculumRepository
    let onSelectRelatedNode: (String) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void

    var body: some View {
        Group {
            if let node {
                let relatedHoles = dataset.typedHoles.filter { $0.relatedTypeclass == node.id }
                let relatedPatterns = matchingPatterns(for: node)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Hero Identity
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(node.id)
                                    .font(.system(.title2, design: .monospaced).weight(.bold))
                                    .foregroundStyle(palette.ink)

                                Spacer(minLength: 4)

                                EditorialBadge(node.kindShort, tone: .accent)
                            }

                            HStack(spacing: 8) {
                                if let cluster = repository.typeclassCluster(id: node.cluster) {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(TypeclassClusterStyle.color(for: cluster.id, palette: palette))
                                            .frame(width: 6.5, height: 6.5)
                                        Text(cluster.labelZh)
                                            .font(EditorialFonts.monoBadge)
                                            .foregroundStyle(palette.secondaryInk)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(palette.linen, in: Capsule())
                                }

                                Text(node.module)
                                    .font(EditorialFonts.codeCaption)
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)
                            }

                            Text(node.kind)
                                .font(EditorialFonts.monoBadge)
                                .foregroundStyle(palette.mutedInk)

                            EditorialInlineText(
                                node.intuition,
                                font: EditorialFonts.captionProse,
                                color: palette.secondaryInk,
                                codePointSize: 13,
                                lineSpacing: 4.5
                            )
                            .padding(.top, 2)
                        }

                        // Tappable Superclass / Subclass / Companion Lineage Chips
                        if !node.superclasses.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
                            VStack(alignment: .leading, spacing: 9) {
                                if !node.superclasses.isEmpty {
                                    lineageChipRow(title: "超类", ids: node.superclasses, tone: .accent)
                                }
                                if !node.subclasses.isEmpty {
                                    lineageChipRow(title: "子类", ids: node.subclasses, tone: .verified)
                                }
                                if let companions = node.companions, !companions.isEmpty {
                                    lineageChipRow(title: "关联", ids: companions, tone: .warn)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        // Minimal Complete Definition
                        if !node.minimalDefinition.isEmpty {
                            CodePlateView(
                                title: "最小完整定义",
                                code: node.minimalDefinition,
                                languageLabel: "MINIMAL",
                                codeFont: EditorialFonts.codeCaption
                            )
                        }

                        // Core Class Signature
                        if !node.coreSignature.isEmpty {
                            CodePlateView(
                                title: "核心类定义",
                                code: node.coreSignature,
                                languageLabel: "Haskell",
                                codeFont: EditorialFonts.codeCaption
                            )
                        }

                        // Algebraic Laws
                        if !node.laws.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                inspectorSectionLabel("代数定律", count: node.laws.count)

                                ForEach(node.laws) { law in
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(law.name)
                                            .font(EditorialFonts.footnote)
                                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                                            .foregroundStyle(palette.accent)

                                        Text(HaskellSyntaxHighlighter.highlight(law.equation, onDarkWell: palette.isDark))
                                            .font(EditorialFonts.codeCaption)
                                            .lineSpacing(3)
                                            .multilineTextAlignment(.leading)
                                            .textSelection(.enabled)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                                        EditorialInlineText(
                                            law.explanation,
                                            font: EditorialFonts.footnote,
                                            color: palette.secondaryInk,
                                            codePointSize: 12,
                                            lineSpacing: 3
                                        )
                                    }
                                    .padding(11)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                        }

                        // Canonical Instances
                        if !node.instances.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                inspectorSectionLabel("经典实例", count: node.instances.count)

                                ForEach(node.instances) { inst in
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(inst.typeName)
                                            .font(EditorialFonts.codeCaption)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(palette.ink)

                                        EditorialInlineText(
                                            inst.behavior,
                                            font: EditorialFonts.footnote,
                                            color: palette.secondaryInk,
                                            codePointSize: 12,
                                            lineSpacing: 3
                                        )

                                        if let example = inst.example, !example.isEmpty {
                                            Text(HaskellSyntaxHighlighter.highlight(example, onDarkWell: palette.isDark))
                                                .font(EditorialFonts.codeCaption)
                                                .lineSpacing(3)
                                                .multilineTextAlignment(.leading)
                                                .textSelection(.enabled)
                                                .fixedSize(horizontal: false, vertical: true)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                                .padding(.top, 2)
                                        }
                                    }
                                    .padding(11)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                        }

                        HairlineDivider()

                        // Subtle Cross-Module Deep Links
                        VStack(alignment: .leading, spacing: 8) {
                            inspectorSectionLabel("深入探索", count: nil)

                            HStack(spacing: 8) {
                                Button {
                                    onOpenChapter(node.chapterId)
                                } label: {
                                    Label("精读章节", systemImage: "book.closed")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                                .accessibilityLabel("跳转至\(node.chapterLabel)")

                                Button {
                                    onOpenHackage(node.id)
                                } label: {
                                    Label("Hackage", systemImage: "books.vertical")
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
                                    onOpenTypedHole(firstHole.id)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "questionmark.square.dashed")
                                            .font(.caption.weight(.semibold))
                                        Text("演练 Typed Hole：\(firstHole.title)")
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                            }

                            if !relatedPatterns.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(relatedPatterns) { pattern in
                                            Button {
                                                onOpenPattern(pattern.id)
                                            } label: {
                                                EditorialBadge(
                                                    pattern.title,
                                                    tone: .neutral,
                                                    systemImage: "square.stack.3d.up"
                                                )
                                            }
                                            .buttonStyle(.plain)
                                            .hoverEffect(.highlight)
                                        }
                                    }
                                }
                                .padding(.top, 2)
                            }
                        }
                    }
                    .padding(16)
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
    }

    private func inspectorSectionLabel(_ title: String, count: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(EditorialFonts.captionProse)
                .fontWeight(.semibold)
                .foregroundStyle(palette.ink)
            if let count {
                Text("\(count)")
                    .font(EditorialFonts.monoNumeral)
                    .foregroundStyle(palette.mutedInk)
            }
            Spacer(minLength: 4)
        }
    }

    private func lineageChipRow(title: String, ids: [String], tone: EditorialBadgeTone) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(title)
                .font(EditorialFonts.monoBadge)
                .foregroundStyle(palette.mutedInk)
                .frame(width: 30, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ids, id: \.self) { targetId in
                        Button {
                            onSelectRelatedNode(targetId)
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

    // Committed viewport transform (applied purely on GPU layer — zero child relayout during drag/pinch)
    @State private var scale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastViewportSize: CGSize = .zero
    @State private var hasFittedInitial: Bool = false
    @State private var userHasManuallyTransformed: Bool = false

    // Transient live gesture deltas (auto-reset via @GestureState)
    @GestureState private var liveMagnification: CGFloat = 1.0
    @GestureState private var liveTranslation: CGSize = .zero

    private var minZoom: CGFloat {
        let fit = computeFitScale(for: lastViewportSize)
        return min(0.45, max(0.32, fit * 0.72))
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
                    userHasManuallyTransformed = true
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
                    userHasManuallyTransformed = true
                    let nextScale = min(max(scale * value.magnification, minZoom), maxZoom)
                    scale = nextScale
                    offset = clampedOffset(offset, scale: nextScale, viewport: viewport)
                    reportedZoomPercent = Int((nextScale * 100).rounded())
                }

            ZStack {
                // Static crisp studio dot-grid backdrop (drawn once, never animated)
                TypeclassDotBackdrop(palette: palette)
                    .equatable()

                // Single composited graph world transformed purely via scaleEffect + offset
                ZStack(alignment: .topLeading) {
                    // Layer 1: Cluster halos, obstacle-aware Bézier edges, arrowheads & labels in ONE Canvas
                    TypeclassGraphEdgesCanvas(
                        layout: layout,
                        selectedNodeId: selectedNodeId,
                        ancestors: ancestors,
                        descendants: descendants,
                        companions: companions,
                        showConceptualEdges: showConceptualEdges,
                        showMutedLabels: scale >= 0.80,
                        palette: palette
                    )
                    .equatable()
                    .frame(width: layout.canvasSize.width, height: layout.canvasSize.height)
                    .allowsHitTesting(false)

                    // Layer 2: Lightweight, shadow-free interactive node cards at precomputed positions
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
                userHasManuallyTransformed = false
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
            .onChange(of: viewport) { oldSize, newSize in
                guard newSize.width > 40, newSize.height > 40 else { return }
                let wasEmpty = oldSize.width <= 40 || lastViewportSize.width <= 40
                let sizeDelta = abs(newSize.width - lastViewportSize.width) + abs(newSize.height - lastViewportSize.height)
                lastViewportSize = newSize

                if wasEmpty || !hasFittedInitial {
                    hasFittedInitial = true
                    if let pending = cameraRequest {
                        handleCameraRequest(pending, viewport: newSize)
                        cameraRequest = nil
                    } else {
                        fitToViewport(newSize, animated: false)
                    }
                } else if !userHasManuallyTransformed && sizeDelta > 24 {
                    // Keep the whole Typeclassopedia gracefully framed when sidebar or inspector toggles
                    fitToViewport(newSize, animated: true)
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
        let padX: CGFloat = 24
        let padY: CGFloat = 78 // Reserve breathing room above the bottom floating HUD pills
        let sx = (viewport.width - padX) / layout.canvasSize.width
        let sy = (viewport.height - padY) / layout.canvasSize.height
        return min(max(min(sx, sy), 0.36), 1.12)
    }

    private func fitToViewport(_ viewport: CGSize, animated: Bool) {
        let targetScale = computeFitScale(for: viewport)
        let targetOffset = CGSize(width: 0, height: -18)
        let apply = {
            scale = targetScale
            offset = targetOffset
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
            userHasManuallyTransformed = false
            fitToViewport(viewport, animated: true)

        case .zoomBy(let delta):
            userHasManuallyTransformed = true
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
            userHasManuallyTransformed = true
            let fitScale = computeFitScale(for: viewport)
            let focusScale = min(max(max(scale, fitScale * 1.28), 0.90), 1.28)
            let dx = (layout.canvasSize.width * 0.5 - target.center.x) * focusScale
            let dy = (layout.canvasSize.height * 0.5 - target.center.y) * focusScale - 14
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

// MARK: - Static Crisp Studio Dot-Grid Backdrop

private struct TypeclassDotBackdrop: View, Equatable {
    let palette: EditorialPalette

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.palette == rhs.palette
    }

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.canvas))
            let spacing: CGFloat = 26
            let dotColor = palette.structuralRule.opacity(palette.isDark ? 0.22 : (palette.isPaper ? 0.18 : 0.16))
            var dots = Path()
            var y: CGFloat = spacing * 0.5
            while y < size.height {
                var x: CGFloat = spacing * 0.5
                while x < size.width {
                    dots.addEllipse(in: CGRect(x: x - 0.85, y: y - 0.85, width: 1.7, height: 1.7))
                    x += spacing
                }
                y += spacing
            }
            context.fill(dots, with: .color(dotColor))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Single-Pass High-Performance Canvas for Cluster Halos, Edges & Labels

private struct TypeclassGraphEdgesCanvas: View, Equatable {
    let layout: TypeclassGraphLayout
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let showMutedLabels: Bool
    let palette: EditorialPalette

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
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
            drawClusterHalos(in: &context)
            drawEdges(in: &context)
        }
    }

    private func drawClusterHalos(in context: inout GraphicsContext) {
        for clusterItem in layout.clusters {
            let rect = clusterItem.rect
            let rounded = Path(roundedRect: rect, cornerRadius: 18)
            let accentColor = TypeclassClusterStyle.color(for: clusterItem.cluster.id, palette: palette)

            // Refined translucent tonal halo (clean Apple studio look — zero noisy dashed boxes)
            let baseFill = palette.folio.opacity(palette.isDark ? 0.68 : 0.82)
            let subtleTint = accentColor.opacity(palette.isDark ? 0.055 : 0.032)
            let hairlineStroke = accentColor.opacity(palette.isHighContrast ? 0.45 : (palette.isDark ? 0.22 : 0.16))

            context.fill(rounded, with: .color(baseFill))
            context.fill(rounded, with: .color(subtleTint))
            context.stroke(
                rounded,
                with: .color(hairlineStroke),
                style: StrokeStyle(lineWidth: palette.isHighContrast ? 1.25 : 0.85)
            )

            // Crisp cluster header: accent dot + clean title + quiet English descriptor
            let dotRect = CGRect(x: rect.minX + 16, y: rect.minY + 15.5, width: 7.5, height: 7.5)
            context.fill(Path(ellipseIn: dotRect), with: .color(accentColor))

            let zhTitle = Text(clusterItem.cluster.labelZh)
                .font(.system(size: 13, weight: .semibold, design: .default))
                .foregroundStyle(palette.ink)
            context.draw(
                zhTitle,
                at: CGPoint(x: rect.minX + 30, y: rect.minY + 19),
                anchor: .leading
            )

            let enTitle = Text(clusterItem.cluster.labelEn.uppercased())
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.mutedInk)
            context.draw(
                enTitle,
                at: CGPoint(x: rect.minX + 30, y: rect.minY + 33),
                anchor: .leading
            )
        }
    }

    private func drawEdges(in context: inout GraphicsContext) {
        let hasFocus = selectedNodeId != nil
        var highlightedEdges: [(edge: LaidOutGraphEdge, kind: HighlightEdgeKind)] = []

        // Pass 1: Quiet background edges
        for item in layout.edges {
            if !item.isSuperclass && !showConceptualEdges { continue }

            let kind = highlightKind(for: item)
            if kind != .dimmed {
                highlightedEdges.append((item, kind))
                continue
            }

            let baseColor: Color = item.isSuperclass
                ? palette.structuralRule.opacity(hasFocus ? 0.30 : 0.58)
                : palette.mutedInk.opacity(hasFocus ? 0.18 : 0.38)

            let style: StrokeStyle = item.isSuperclass
                ? StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                : StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round, dash: [5, 4])

            context.stroke(item.path, with: .color(baseColor), style: style)
            context.fill(item.arrowPath, with: .color(baseColor))

            if !hasFocus && showMutedLabels, let label = item.labelText, let pt = item.labelCenter {
                drawEdgeLabel(label, at: pt, color: palette.mutedInk, isHighlighted: false, in: &context)
            }
        }

        // Pass 2: Crisp foreground lineage edges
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

            // Clean canvas halo separator where edges cross
            context.stroke(
                item.path,
                with: .color(palette.canvas.opacity(0.86)),
                style: StrokeStyle(lineWidth: 5.0, lineCap: .round, lineJoin: .round)
            )

            let style: StrokeStyle = item.isSuperclass
                ? StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)
                : StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round, dash: [6, 4])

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
        let estimatedW = max(54, CGFloat(label.count) * 11.0 + 16)
        let pillH: CGFloat = 19
        let pillRect = CGRect(
            x: point.x - estimatedW * 0.5,
            y: point.y - pillH * 0.5,
            width: estimatedW,
            height: pillH
        )
        let pillPath = Path(roundedRect: pillRect, cornerRadius: 9.5)
        context.fill(pillPath, with: .color(palette.elevatedSurface.opacity(isHighlighted ? 0.96 : 0.88)))
        context.stroke(
            pillPath,
            with: .color(isHighlighted ? color.opacity(0.55) : palette.hairline),
            style: StrokeStyle(lineWidth: isHighlighted ? 1.0 : 0.6)
        )

        let text = Text(label)
            .font(.system(size: 10, weight: isHighlighted ? .semibold : .medium, design: .monospaced))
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
}

// MARK: - Lightweight Shadow-Free Studio Node Card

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

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item.id == rhs.item.id
            && lhs.item.rect == rhs.item.rect
            && lhs.role == rhs.role
            && lhs.hasSelection == rhs.hasSelection
            && lhs.palette == rhs.palette
    }

    private var isHighlighted: Bool {
        role != .neutral
    }

    private var clusterDotColor: Color {
        TypeclassClusterStyle.color(for: item.node.cluster, palette: palette)
    }

    private var backgroundColor: Color {
        switch role {
        case .selected: return palette.accent
        case .ancestor: return palette.elevatedSurface
        case .descendant: return palette.elevatedSurface
        case .companion: return palette.elevatedSurface
        case .neutral: return palette.elevatedSurface
        }
    }

    private var tintOverlay: Color {
        switch role {
        case .selected: return Color.clear
        case .ancestor: return palette.accentTint
        case .descendant: return palette.verifiedTint
        case .companion: return palette.warnTint
        case .neutral: return Color.clear
        }
    }

    private var titleColor: Color {
        role == .selected ? palette.accentForeground : palette.ink
    }

    private var subtitleColor: Color {
        role == .selected ? palette.accentForeground.opacity(0.84) : palette.mutedInk
    }

    private var borderColor: Color {
        switch role {
        case .selected: return palette.accentDeep
        case .ancestor: return palette.accent.opacity(0.75)
        case .descendant: return palette.verified.opacity(0.75)
        case .companion: return palette.warn.opacity(0.75)
        case .neutral: return palette.structuralRule.opacity(palette.isDark ? 0.65 : 0.55)
        }
    }

    private var rolePill: (text: String, fg: Color, bg: Color)? {
        switch role {
        case .selected: return nil
        case .ancestor: return ("超类", palette.accent, palette.accentTint)
        case .descendant: return ("子类", palette.verified, palette.verifiedTint)
        case .companion: return ("关联", palette.warn, palette.warnTint)
        case .neutral: return nil
        }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .center, spacing: 5) {
                    Circle()
                        .fill(role == .selected ? palette.accentForeground : clusterDotColor)
                        .frame(width: 6.5, height: 6.5)
                        .accessibilityHidden(true)

                    Text(item.node.id)
                        .font(.system(size: 14.5, weight: role == .selected ? .bold : .semibold, design: .monospaced))
                        .foregroundStyle(titleColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.80)

                    Spacer(minLength: 2)

                    if let pill = rolePill {
                        Text(pill.text)
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(pill.fg)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(pill.bg, in: Capsule())
                    }
                }

                Text(item.node.kindShort)
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(subtitleColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .padding(.leading, 11.5)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .frame(width: item.rect.width, height: item.rect.height, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(backgroundColor)
                    if tintOverlay != .clear {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(tintOverlay)
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        borderColor,
                        lineWidth: role == .selected ? 1.8 : (isHighlighted ? 1.35 : 0.85)
                    )
            )
            .overlay {
                if role == .selected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(palette.accent.opacity(0.32), lineWidth: 3)
                        .padding(-4)
                }
            }
            .opacity(!hasSelection || isHighlighted ? 1.0 : 0.48)
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.node.id)，种类 \(item.node.kind)")
        .accessibilityHint("轻点在右侧检查器查看详情并高亮超类与子类关系链")
        .accessibilityAddTraits(role == .selected ? [.isButton, .isSelected] : [.isButton])
    }
}

// MARK: - Zero-Overlap Cluster-Aware Layered DAG Auto-Layout Engine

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
        canvasSize: CGSize(width: 960, height: 640),
        clusters: [],
        nodes: [],
        nodesById: [:],
        edges: []
    )
}

private enum TypeclassDAGLayoutEngine {
    // Calibrated studio proportions: generous node typography + balanced aspect ratio (~1.2:1)
    // so all 24 typeclasses stay sharp and legible at a glance on iPad Pro 11" & 13" landscape.
    private static let nodeWidth: CGFloat = 156
    private static let nodeHeight: CGFloat = 56
    private static let hGap: CGFloat = 24
    private static let vGap: CGFloat = 58
    private static let clusterPadX: CGFloat = 20
    private static let clusterPadTop: CGFloat = 48
    private static let clusterPadBottom: CGFloat = 18
    private static let clusterGapX: CGFloat = 38
    private static let clusterGapY: CGFloat = 38
    private static let outerMargin: CGFloat = 32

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

        // Step 1: Compute internal topological layering + barycenter ordering for each cluster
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
                allEdges: visibleEdges
            )
            localLayouts[cluster.id] = LocalClusterLayout(
                cluster: cluster,
                size: local.size,
                localNodes: local.nodes
            )
        }

        // Step 2: Balanced architectural 2-column macro placement (~1020 x 830, zero overlap guaranteed)
        // Left spine:  container-effect (tall 4-row spine) -> mtl-effects (3x2 directly below Monad)
        // Right stack: value-algebra (3x2) -> traversal-dual (3x2) -> generalised-morphism (2x2)
        var clusterOrigins: [String: CGPoint] = [:]

        if orderedClusters.count == 1, let only = orderedClusters.first {
            clusterOrigins[only.id] = CGPoint(x: outerMargin, y: outerMargin)
        } else {
            let canonicalIds: Set<String> = [
                "container-effect",
                "value-algebra",
                "traversal-dual",
                "mtl-effects",
                "generalised-morphism"
            ]

            let leftSpineWidth = localLayouts["container-effect"]?.size.width ?? 0
            let leftSpineHeight = localLayouts["container-effect"]?.size.height ?? 0

            // Top-Left: container-effect (the core Functor -> Applicative -> Monad spine)
            if localLayouts["container-effect"] != nil {
                clusterOrigins["container-effect"] = CGPoint(x: outerMargin, y: outerMargin)
            }

            // Right Stack Top: value-algebra
            let rightColX = leftSpineWidth > 0 ? (outerMargin + leftSpineWidth + clusterGapX) : outerMargin
            var rightCursorY = outerMargin

            if let vaBox = localLayouts["value-algebra"] {
                clusterOrigins["value-algebra"] = CGPoint(x: rightColX, y: rightCursorY)
                rightCursorY += vaBox.size.height + clusterGapY
            }

            // Right Stack Middle: traversal-dual (beside Functor/Applicative & below Monoid)
            if let travBox = localLayouts["traversal-dual"] {
                clusterOrigins["traversal-dual"] = CGPoint(x: rightColX, y: rightCursorY)
                rightCursorY += travBox.size.height + clusterGapY
            }

            // Bottom Row Y: strictly below BOTH container-effect and traversal-dual
            let topTierBottomY = max(
                leftSpineHeight > 0 ? (outerMargin + leftSpineHeight) : outerMargin,
                rightCursorY - clusterGapY
            )
            let bottomRowY = topTierBottomY + clusterGapY

            // Bottom-Left: mtl-effects (directly below Monad so all 6 Monad -> MTL edges drop cleanly)
            var bottomCursorX = outerMargin
            var bottomRowMaxY = bottomRowY

            if let mtlBox = localLayouts["mtl-effects"] {
                clusterOrigins["mtl-effects"] = CGPoint(x: bottomCursorX, y: bottomRowY)
                bottomCursorX += mtlBox.size.width + clusterGapX
                bottomRowMaxY = max(bottomRowMaxY, bottomRowY + mtlBox.size.height)
            }

            // Bottom-Right: generalised-morphism (right-aligned under traversal-dual, zero collision with mtl-effects)
            if let gmBox = localLayouts["generalised-morphism"] {
                let preferredX: CGFloat = {
                    if let travOrigin = clusterOrigins["traversal-dual"],
                       let travBox = localLayouts["traversal-dual"] {
                        return travOrigin.x + max(0, travBox.size.width - gmBox.size.width)
                    }
                    return bottomCursorX
                }()
                let finalX = max(preferredX, bottomCursorX)
                clusterOrigins["generalised-morphism"] = CGPoint(x: finalX, y: bottomRowY)
                bottomRowMaxY = max(bottomRowMaxY, bottomRowY + gmBox.size.height)
            }

            // Pack any future/extra clusters safely into an extra bottom row
            let extraIds = orderedClusters.map(\.id).filter { !canonicalIds.contains($0) }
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

        // Step 4: Route obstacle-aware cubic Bézier edges with evenly distributed ports & collision-free labels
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
        allEdges: [TypeclassEdge]
    ) -> (size: CGSize, nodes: [(node: TypeclassNode, localRect: CGRect, layer: Int)]) {
        let clusterNodeIds = Set(nodes.map(\.id))
        let indexById = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($0.element.id, $0.offset) })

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

        // Kahn's topological sort + longest-path layering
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

        let maxLayer = layerOf.values.max() ?? 0
        var layers: [[TypeclassNode]] = Array(repeating: [], count: maxLayer + 1)
        for node in nodes {
            let l = layerOf[node.id] ?? 0
            layers[l].append(node)
        }

        // Wrap flat single-layer clusters (>3 nodes, e.g. 6 MTL nodes) into a crisp 2-row grid
        if layers.count == 1 && layers[0].count > 3 {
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

        let maxCountInRow = max(1, layers.map(\.count).max() ?? 1)
        let rowGap: CGFloat = maxCountInRow >= 4 ? 20 : hGap
        let contentWidth = CGFloat(maxCountInRow) * nodeWidth + CGFloat(max(0, maxCountInRow - 1)) * rowGap
        let headerMinWidth: CGFloat = 210
        let innerWidth = max(contentWidth, headerMinWidth)

        let totalWidth = innerWidth + clusterPadX * 2
        let effectiveVGap: CGFloat = (cluster.id == "mtl-effects" && layers.count == 2) ? 34 : vGap
        let contentHeight = CGFloat(layers.count) * nodeHeight + CGFloat(max(0, layers.count - 1)) * effectiveVGap
        let totalHeight = clusterPadTop + contentHeight + clusterPadBottom

        var positionedById: [String: CGRect] = [:]
        var result: [(node: TypeclassNode, localRect: CGRect, layer: Int)] = []

        for (layerIdx, row) in layers.enumerated() {
            let rowWidth = CGFloat(row.count) * nodeWidth + CGFloat(max(0, row.count - 1)) * rowGap
            let startX = clusterPadX + (innerWidth - rowWidth) * 0.5
            let y = clusterPadTop + CGFloat(layerIdx) * (nodeHeight + effectiveVGap)

            var xs: [CGFloat] = row.enumerated().map { idx, _ in
                startX + CGFloat(idx) * (nodeWidth + rowGap)
            }

            if layerIdx > 0 {
                for (idx, node) in row.enumerated() {
                    let pIds = parents[node.id] ?? []
                    let pRects = pIds.compactMap { positionedById[$0] }
                    if !pRects.isEmpty {
                        let desiredCenterX = pRects.map(\.midX).reduce(0, +) / CGFloat(pRects.count)
                        let desiredX = min(
                            max(desiredCenterX - nodeWidth * 0.5, clusterPadX),
                            totalWidth - clusterPadX - nodeWidth
                        )
                        xs[idx] = desiredX
                    }
                }
                for idx in 1..<xs.count {
                    let minAllowed = xs[idx - 1] + nodeWidth + rowGap
                    if xs[idx] < minAllowed {
                        xs[idx] = minAllowed
                    }
                }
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
                if let sides = edgeSides[item.edgeId],
                   let edge = edges.first(where: { $0.id == item.edgeId }) {
                    if edge.from == key.nodeId && sides.fromSide == key.side {
                        fromFracByEdge[item.edgeId] = frac
                    }
                    if edge.to == key.nodeId && sides.toSide == key.side {
                        toFracByEdge[item.edgeId] = frac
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
            let handle = min(max(dist * 0.35, 34), 130)

            var c1 = offsetPoint(start, along: sides.fromSide, distance: handle)
            var c2 = offsetPoint(end, along: sides.toSide, distance: handle)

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
            let arrow = makeArrowhead(at: end, direction: tangent, size: edge.relation == "superclass" ? 9.0 : 8.0)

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

        for mag in [CGFloat(50), 90, 140] {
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
        let estW = max(56, CGFloat(label.count) * 11.0 + 16)
        let estH: CGFloat = 21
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
