import Observation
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

/// Single-identity modal destination so tapping related nodes inside the sheet
/// smoothly morphs monograph content without dismissing & re-presenting the sheet.
private enum TypeclassSheetDestination: Identifiable {
    case specimen

    var id: String { "specimen" }
}

/// Disciplined Swiss-Japanese 3-hue + Slate chromatic mapping for Typeclass clusters.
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

    static func color(for clusterId: String, palette: EditorialPalette) -> Color {
        switch clusterId {
        case "container-effect":
            return palette.accent
        case "value-algebra":
            return palette.vermilion
        case "mtl-effects":
            return palette.jade
        case "traversal-dual":
            return palette.accentDeep
        case "generalised-morphism":
            return palette.secondaryInk
        default:
            return palette.accent
        }
    }

    static func secondaryShaderColor(for clusterId: String, palette: EditorialPalette) -> Color {
        switch clusterId {
        case "container-effect":
            return palette.jade
        case "value-algebra":
            return palette.accent
        case "mtl-effects":
            return palette.accent
        case "traversal-dual":
            return palette.jade
        case "generalised-morphism":
            return palette.accent
        default:
            return palette.vermilion
        }
    }
}

// MARK: - Layout-Stable Tactile Button Style (Zero Bounds Shift)

private struct ConstellationTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var pressedOpacity: Double = 0.72

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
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
                                withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
                                    store.selectedTypeclassId = node.id
                                }
                                studio.requestFocus(on: node.id, in: repository)
                            },
                            leading: {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(TypeclassClusterStyle.color(for: node.cluster, palette: palette))
                                    .frame(width: 3.5, height: 14)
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
                                    .foregroundStyle(palette.jade)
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

// MARK: - Full-Bleed Spatial Constellation Instrument & Typed Holes Detail (`TypeclassDetailView`)

/// Full-bleed iPadOS spatial studio for the Typeclassopedia Algebraic Constellation:
/// - Zero right-side inspector sidebar: 100% edge-to-edge living canvas with Metal `ConstellationShaderSurface`.
/// - O(1) off-main-thread `PrecomputedTypeclassLayout` + 120fps GPU pan/pinch & spring spotlight tracking.
/// - Floating Spatial Specimen Card + Camera Control Pill dock paired via `ViewThatFits` (zero collision).
/// - Native iPadOS detent `.sheet` (`.medium` / `.large`, background interaction up through `.medium`).
public struct TypeclassDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var studio = TypeclassStudioCoordinator.shared

    private static let sheetMediumDetent: PresentationDetent = .fraction(0.64)

    // Full-bleed constellation camera & spatial sheet state
    @State private var showConceptualEdges: Bool = true
    @State private var cameraRequest: GraphCameraRequest? = nil
    @State private var currentZoomPercent: Int = 100
    @State private var pendingFocusNodeId: String? = nil
    @State private var presentedSheet: TypeclassSheetDestination? = nil
    @State private var sheetDetent: PresentationDetent = TypeclassDetailView.sheetMediumDetent

    // Zero-latency single-tap selection + double-tap sheet open tracking
    @State private var lastTappedNodeId: String? = nil
    @State private var lastNodeTapTime: Date = .distantPast

    // Typed Holes responsive split breakpoint
    @State private var isWideHolesCanvas: Bool = false

    public init() {}

    // MARK: - O(1) Derived Lookups (Zero Main-Thread Layout Computation)

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    /// O(1) lookup from off-main-thread precomputed layout cache — zero stutter on tab or filter switch.
    private var activeLayout: PrecomputedTypeclassLayout {
        repository.precomputedTypeclassLayout(forClusterFilter: studio.selectedClusterFilter)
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
        .toolbar {
            detailToolbarItems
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
                    presentedSheet = nil
                    store.jumpToChapter(chapterId)
                },
                onOpenHackage: { query in
                    presentedSheet = nil
                    store.jumpToHackage(query: query)
                },
                onOpenPattern: { patternId in
                    presentedSheet = nil
                    store.jumpToPattern(patternId)
                },
                onOpenTypedHole: { holeId in
                    presentedSheet = nil
                    store.jumpToTypedHole(holeId)
                }
            )
            .environment(\.editorialPalette, palette)
            .preferredColorScheme(palette.theme.preferredColorScheme)
            .presentationDetents([Self.sheetMediumDetent, .large], selection: $sheetDetent)
            .presentationBackgroundInteraction(.enabled(upThrough: Self.sheetMediumDetent))
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(24)
            .presentationBackground(palette.folio)
        }
        .onAppear {
            syncInitialSelections()
            consumeDebugSheetFlagIfNeeded()
        }
        .onChange(of: store.debugOpenTypeclassSheet) { _, shouldOpen in
            if shouldOpen {
                consumeDebugSheetFlagIfNeeded()
            }
        }
        .onChange(of: store.typeclassSubmode) { _, newMode in
            if newMode != .graph && presentedSheet != nil {
                presentedSheet = nil
            }
        }
        .onChange(of: activeLayout.layoutKey) { _, _ in
            if let pendingId = pendingFocusNodeId, activeLayout.nodesById[pendingId] != nil {
                pendingFocusNodeId = nil
                cameraRequest = .focusNode(pendingId)
            } else {
                cameraRequest = .fitToScreen
            }
        }
        .onChange(of: studio.focusRequestToken) { _, _ in
            guard let targetId = studio.focusRequestNodeId else { return }
            if store.typeclassSubmode != .graph {
                store.typeclassSubmode = .graph
            }
            if activeLayout.nodesById[targetId] != nil {
                cameraRequest = .focusNode(targetId)
            } else {
                pendingFocusNodeId = targetId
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

    // MARK: - Native Detail Toolbar (ZERO Inspector Sidebar Toggle — Appearance Owned by RootShellView)

    @ToolbarContentBuilder
    private var detailToolbarItems: some ToolbarContent {
        if store.typeclassSubmode == .typedHoles,
           let hole = activeHole,
           let relatedTC = hole.relatedTypeclass,
           repository.typeclassNode(id: relatedTC) != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    selectNode(relatedTC, focusOnCanvas: true)
                    withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                        store.typeclassSubmode = .graph
                    }
                } label: {
                    Label("查看 \(relatedTC)", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
            }
        }
    }

    // MARK: - Full-Bleed Spatial Constellation Stage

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
                    layout: activeLayout,
                    selectedNodeId: selectedNode?.id,
                    selectedClusterId: selectedNode?.cluster,
                    ancestors: activeAncestors,
                    descendants: activeDescendants,
                    companions: activeCompanions,
                    showConceptualEdges: showConceptualEdges,
                    isDetailSheetOpen: presentedSheet != nil,
                    cameraRequest: $cameraRequest,
                    reportedZoomPercent: $currentZoomPercent,
                    onTapNode: { nodeId in
                        handleNodeTap(nodeId)
                    }
                )
                .ignoresSafeArea(edges: .bottom)

                // Floating Spatial Specimen Card + Camera Control Pill (Hidden while Spatial Sheet is open to avoid duplication)
                VStack {
                    Spacer(minLength: 0)
                    floatingBottomDock
                }
                .opacity(presentedSheet == nil ? 1 : 0)
                .allowsHitTesting(presentedSheet == nil)
                .accessibilityHidden(presentedSheet != nil)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion),
                    value: presentedSheet != nil
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Floating Spatial Specimen Dock + Camera Pill (`ViewThatFits` Guaranteed Zero Overlap)

    @ViewBuilder
    private var floatingBottomDock: some View {
        let dockContent = ViewThatFits(in: .horizontal) {
            // 1. Wide (Full-bleed portrait >= 780pt & Landscape): Specimen Card leading + full-label Camera Pill trailing
            HStack(alignment: .bottom, spacing: 10) {
                if let node = selectedNode {
                    floatingSpecimenCard(for: node, compact: false)
                        .frame(minWidth: 356, idealWidth: 400, maxWidth: 420, alignment: .leading)
                }
                Spacer(minLength: 6)
                floatingCameraControlPill(compactLabels: false, iconOnlyConceptual: false)
            }

            // 2. Medium (~650pt...779pt): Compact Specimen Card leading + icon-led Camera Pill trailing
            HStack(alignment: .bottom, spacing: 8) {
                if let node = selectedNode {
                    floatingSpecimenCard(for: node, compact: true)
                        .frame(minWidth: 304, idealWidth: 340, maxWidth: 380, alignment: .leading)
                }
                Spacer(minLength: 6)
                floatingCameraControlPill(compactLabels: true, iconOnlyConceptual: false)
            }

            // 3. Narrow Split / Sidebar Open (~390pt...649pt): Clean vertical stack with 12pt glass-halo clearance
            VStack(alignment: .trailing, spacing: 12) {
                if let node = selectedNode {
                    floatingSpecimenCard(for: node, compact: false)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                floatingCameraControlPill(compactLabels: false, iconOnlyConceptual: false)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)

            // 4. Compact Slide Over (< 390pt): Compact Specimen Card + compact icon-only Camera Pill with 12pt clearance
            VStack(alignment: .trailing, spacing: 12) {
                if let node = selectedNode {
                    floatingSpecimenCard(for: node, compact: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                floatingCameraControlPill(compactLabels: true, iconOnlyConceptual: true)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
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

    private func floatingSpecimenCard(for node: TypeclassNode, compact: Bool) -> some View {
        let clusterColor = TypeclassClusterStyle.color(for: node.cluster, palette: palette)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let lineageText = specimenLineageReadout(for: node)

        let cardBody = HStack(alignment: .center, spacing: compact ? 10 : 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 7) {
                    Circle()
                        .fill(clusterColor)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)

                    Text(node.id)
                        .font(.system(size: compact ? 15.5 : 16.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)
                        .layoutPriority(2)

                    Text(node.kindShort)
                        .font(EditorialFonts.monoBadge)
                        .foregroundStyle(clusterColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule()
                                .fill(clusterColor.opacity(palette.isDark ? 0.20 : 0.11))
                        )
                        .layoutPriority(1)

                    if !compact {
                        Text(lineageText)
                            .font(EditorialFonts.footnote.monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                    }
                }

                EditorialInlineText(
                    node.intuition,
                    font: EditorialFonts.footnote,
                    color: palette.secondaryInk,
                    codePointSize: 12,
                    lineSpacing: 1,
                    lineLimit: 1,
                    showCodeBackground: false
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Tactile Primary Capsule Action (>= 44pt tap target) opening the Spatial Detail Sheet
            Button {
                openDetailSheet()
            } label: {
                HStack(spacing: 4) {
                    Text("定律与定义")
                        .font(EditorialFonts.footnote)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .bold))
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
            .buttonStyle(ConstellationTactileButtonStyle(pressedOpacity: 0.84))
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
        let controlsRow = HStack(spacing: 1) {
            // Conceptual edges toggle (>= 44x44pt hit target)
            Button {
                withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                    showConceptualEdges.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    HStack(spacing: 2) {
                        Capsule()
                            .fill(showConceptualEdges ? palette.vermilion : palette.mutedInk)
                            .frame(width: 4, height: 2)
                        Capsule()
                            .fill(showConceptualEdges ? palette.vermilion : palette.mutedInk)
                            .frame(width: 4, height: 2)
                    }
                    .accessibilityHidden(true)

                    if !iconOnlyConceptual {
                        Text("概念边")
                            .font(.caption.weight(showConceptualEdges ? .semibold : .medium))
                            .foregroundStyle(showConceptualEdges ? palette.vermilion : palette.secondaryInk)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, iconOnlyConceptual ? 10 : 10)
                .frame(height: 34)
                .background(
                    Capsule()
                        .fill(showConceptualEdges ? palette.vermilionTint : Color.clear)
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
                cameraRequest = .zoomBy(-0.2)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ConstellationTactileButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel("缩小图谱")

            // Zoom percentage readout (static telemetry — not interactive)
            Text("\(currentZoomPercent)%")
                .font(EditorialFonts.monoNumeral)
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: 36)
                .accessibilityLabel("当前缩放比例 \(currentZoomPercent)%")

            // Zoom in (>= 44x44pt hit target)
            Button {
                cameraRequest = .zoomBy(0.2)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ConstellationTactileButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel("放大图谱")

            hudDivider

            // Focus selected node (>= 44x44pt hit target)
            if let node = selectedNode, activeLayout.nodesById[node.id] != nil {
                Button {
                    cameraRequest = .focusNode(node.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "scope")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(!compactLabels)
                        if !compactLabels {
                            Text("聚焦")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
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
                cameraRequest = .fitToScreen
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(!compactLabels)
                    if !compactLabels {
                        Text("全景")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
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

    // MARK: - Clean Sculptural Typed Holes Workbench (Zero Copy Buttons, Zero Web Kickers)

    @ViewBuilder
    private var typedHolesWorkbench: some View {
        if let hole = activeHole {
            let selectedCandidateId = studio.selectedCandidateByHole[hole.id]
            let selectedCandidate = hole.candidates.first(where: { $0.id == selectedCandidateId })

            ZStack {
                StudioCanvasBackdrop()

                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        typedHoleHeader(hole: hole)
                        typedHoleExpressionPlate(hole: hole, selectedCandidate: selectedCandidate)

                        if isWideHolesCanvas {
                            HStack(alignment: .top, spacing: 26) {
                                VStack(alignment: .leading, spacing: 20) {
                                    candidateListSection(hole: hole, selectedCandidate: selectedCandidate)
                                    if let candidate = selectedCandidate {
                                        candidateVerificationPanel(candidate: candidate)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                VStack(alignment: .leading, spacing: 20) {
                                    ghcHintDisclosurePanel(hole: hole)
                                    unificationDerivationSection(hole: hole)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        } else {
                            candidateListSection(hole: hole, selectedCandidate: selectedCandidate)
                            if let candidate = selectedCandidate {
                                candidateVerificationPanel(candidate: candidate)
                            }
                            ghcHintDisclosurePanel(hole: hole)
                            unificationDerivationSection(hole: hole)
                        }
                    }
                    .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                    .padding(.horizontal, isWideHolesCanvas ? 32 : 18)
                    .padding(.vertical, 26)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.size.width >= 760
            } action: { wide in
                isWideHolesCanvas = wide
            }
        } else {
            ContentUnavailableView(
                "暂无 Typed Holes 挑战",
                systemImage: "questionmark.square.dashed",
                description: Text("请从左侧目录选择一道类型推导题。")
            )
        }
    }

    private func typedHoleHeader(hole: TypedHoleChallenge) -> some View {
        VStack(alignment: .leading, spacing: 10) {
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
            guard let candidate = selectedCandidate else { return palette.vermilion }
            return candidate.isValid ? palette.jade : palette.vermilion
        }()
        let holeFillTint: Color = {
            guard let candidate = selectedCandidate else { return palette.vermilionTint }
            return candidate.isValid ? palette.jadeTint : palette.vermilionTint
        }()
        let statusTitle: String = {
            guard let candidate = selectedCandidate else { return "类型空洞推导式" }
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
                        .font(EditorialFonts.codeCaption)
                        .fontWeight(.semibold)
                        .foregroundStyle(holeAccent)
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
            .padding(.vertical, selectedCandidate != nil ? 2 : 10)
            .background(palette.codeHeader)

            HairlineDivider()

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
                title: "选择候选表达式填入 `_`",
                subtitle: "合法候选项展示求值结果，冲突项展示真实 GHC 类型检查诊断。"
            )

            VStack(alignment: .leading, spacing: 8) {
                ForEach(hole.candidates) { candidate in
                    let isChosen = selectedCandidate?.id == candidate.id
                    let surfaceColor: Color = {
                        guard isChosen else { return palette.folio }
                        return candidate.isValid ? palette.jadeTint : palette.vermilionTint
                    }()
                    let statusColor: Color = candidate.isValid ? palette.jade : palette.vermilion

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
                            .accessibilityHidden(true)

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
                    }
                    .buttonStyle(ConstellationTactileButtonStyle(pressedOpacity: 0.80))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("候选表达式 \(candidate.code)，类型 \(candidate.typeSignature)")
                    .accessibilityValue(isChosen ? (candidate.isValid ? "已验证通过" : "类型不匹配") : "未检验")
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : [.isButton])
                }
            }
        }
    }

    private func candidateVerificationPanel(
        candidate: TypedHoleCandidate
    ) -> some View {
        let accent = candidate.isValid ? palette.jade : palette.vermilion
        let tint = candidate.isValid ? palette.jadeTint : palette.vermilionTint

        return HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accent)
                .frame(width: 3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: candidate.isValid ? "checkmark.seal.fill" : "exclamationmark.octagon.fill")
                        .font(.headline)
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)

                    Text(candidate.isValid ? "Hindley-Milner 类型统一成功" : "GHC 类型检查拒绝此候选项")
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(accent)

                    Spacer(minLength: 8)
                }

                if candidate.isValid, let evalResult = candidate.evalResult, !evalResult.isEmpty {
                    HStack(spacing: 8) {
                        Text("求值结果")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.jade)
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
                            .foregroundStyle(palette.vermilion)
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
                        .accessibilityHidden(true)

                    Text("GHC 编译器空洞诊断")
                        .font(EditorialFonts.codeCaption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Image(systemName: isRevealed ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(palette.codeHeader)
                .contentShape(Rectangle())
            }
            .buttonStyle(ConstellationTactileButtonStyle())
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
                                    .accessibilityHidden(true)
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
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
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

    private func consumeDebugSheetFlagIfNeeded() {
        guard store.debugOpenTypeclassSheet else { return }
        store.debugOpenTypeclassSheet = false
        if store.typeclassSubmode != .graph {
            store.typeclassSubmode = .graph
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            openDetailSheet()
        }
    }

    private func openDetailSheet() {
        sheetDetent = Self.sheetMediumDetent
        presentedSheet = .specimen
    }

    /// Returns all transitive superclass ancestors in canonical root-to-parent topological order
    /// (e.g. `["Functor", "Applicative"]` for `Monad`), matching the exact `超类 N` readout.
    private func orderedAncestors(for node: TypeclassNode?) -> [String] {
        guard let node else { return [] }
        let ancestorSet = repository.typeclassAncestors(for: node.id)
        guard !ancestorSet.isEmpty else { return [] }
        return dataset.nodes.map(\.id).filter { ancestorSet.contains($0) }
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
        let needsFilterReset = studio.selectedClusterFilter != "ALL" && node.cluster != studio.selectedClusterFilter
        if needsFilterReset {
            if focusOnCanvas {
                pendingFocusNodeId = id
            }
            studio.selectedClusterFilter = "ALL"
        }

        withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
            store.selectedTypeclassId = id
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
}

// MARK: - Backwards-Compatible Entrypoint Shim

public struct TypeclassGraphView: View {
    public init() {}

    public var body: some View {
        TypeclassDetailView()
    }
}

// MARK: - Native Spatial Detent Monograph Sheet (`TypeclassSpecimenSheetView`)

private struct TypeclassSpecimenSheetView: View {
    @Environment(\.editorialPalette) private var palette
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
                let clusterColor = TypeclassClusterStyle.color(for: node.cluster, palette: palette)
                let relatedHoles = dataset.typedHoles.filter { $0.relatedTypeclass == node.id }
                let relatedPatterns = matchingPatterns(for: node)
                let hasExtendedDescendants = activeDescendantsCount > node.subclasses.count
                let lineageLabelWidth: CGFloat = hasExtendedDescendants ? 54 : 34

                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            Color.clear
                                .frame(height: 0)
                                .id("specimen-top")

                            // 1. Magazine-Grade Monograph Header
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .center, spacing: 10) {
                                    Capsule()
                                        .fill(clusterColor)
                                        .frame(width: 30, height: 3.5)
                                        .accessibilityHidden(true)

                                    HStack(spacing: 6) {
                                        if let cluster = repository.typeclassCluster(id: node.cluster) {
                                            Text(cluster.labelZh)
                                                .font(EditorialFonts.footnote)
                                                .fontWeight(.semibold)
                                                .foregroundStyle(clusterColor)
                                        }

                                        Text("·")
                                            .foregroundStyle(palette.mutedInk)
                                            .accessibilityHidden(true)

                                        Text(node.module)
                                            .font(EditorialFonts.codeCaption)
                                            .foregroundStyle(palette.secondaryInk)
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
                                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                                        .foregroundStyle(palette.ink)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)

                                    Text(node.kindShort)
                                        .font(EditorialFonts.codeCaption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(clusterColor)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 3.5)
                                        .background(
                                            Capsule()
                                                .fill(clusterColor.opacity(palette.isDark ? 0.20 : 0.11))
                                        )

                                    Spacer(minLength: 4)
                                }

                                if node.kind != node.kindShort {
                                    Text(node.kind)
                                        .font(EditorialFonts.codeCaption)
                                        .foregroundStyle(palette.mutedInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                EditorialInlineText(
                                    node.intuition,
                                    font: EditorialFonts.bodyProse,
                                    color: palette.secondaryInk,
                                    codePointSize: 14,
                                    lineSpacing: 5
                                )
                                .fixedSize(horizontal: false, vertical: true)
                            }

                            // 2. Interactive Wrapping Lineage Matrix (Tapping glides the live constellation behind the sheet)
                            if !orderedAncestors.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text("关系谱系")
                                            .font(EditorialFonts.footnote)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(palette.ink)

                                        if let summary = lineageHeaderSummary(for: node) {
                                            Text(summary)
                                                .font(EditorialFonts.monoBadge)
                                                .foregroundStyle(palette.mutedInk)
                                        }

                                        Spacer(minLength: 4)

                                        Text("轻点联动上方星图")
                                            .font(EditorialFonts.footnote)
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
                                                tone: .warn,
                                                labelWidth: lineageLabelWidth
                                            )
                                        }
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.canvas, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                                )
                            }

                            // 3. Minimal Complete Definition & Core Class Definition (Zero Clipping, Zero Copy Buttons)
                            VStack(alignment: .leading, spacing: 14) {
                                if !node.minimalDefinition.isEmpty {
                                    monographCodePlate(
                                        title: "最小完整定义",
                                        code: node.minimalDefinition,
                                        accentColor: clusterColor
                                    )
                                }

                                if !node.coreSignature.isEmpty {
                                    monographCodePlate(
                                        title: "核心类定义",
                                        code: node.coreSignature,
                                        accentColor: clusterColor
                                    )
                                }
                            }

                            // 4. Algebraic Laws (Hairline-Separated Editorial Rhythm)
                            if !node.laws.isEmpty {
                                VStack(alignment: .leading, spacing: 14) {
                                    sheetSectionHeader("代数定律", count: node.laws.count)

                                    ForEach(Array(node.laws.enumerated()), id: \.element.id) { idx, law in
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text(law.name)
                                                .font(EditorialFonts.cardTitle)
                                                .foregroundStyle(palette.accent)

                                            HStack(spacing: 0) {
                                                Rectangle()
                                                    .fill(palette.accent.opacity(palette.isDark ? 0.65 : 0.50))
                                                    .frame(width: 2.5)
                                                    .accessibilityHidden(true)

                                                Text(HaskellSyntaxHighlighter.highlight(law.equation, onDarkWell: palette.isDark))
                                                    .font(EditorialFonts.codeInline)
                                                    .lineSpacing(4)
                                                    .multilineTextAlignment(.leading)
                                                    .textSelection(.enabled)
                                                    .fixedSize(horizontal: false, vertical: true)
                                                    .padding(.horizontal, 12)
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
                                                font: EditorialFonts.captionProse,
                                                color: palette.secondaryInk,
                                                codePointSize: 13,
                                                lineSpacing: 4.5
                                            )
                                            .fixedSize(horizontal: false, vertical: true)
                                        }

                                        if idx < node.laws.count - 1 {
                                            HairlineDivider()
                                        }
                                    }
                                }
                            }

                            // 5. Canonical Instances (Hairline-Separated)
                            if !node.instances.isEmpty {
                                VStack(alignment: .leading, spacing: 14) {
                                    sheetSectionHeader("经典实例", count: node.instances.count)

                                    ForEach(Array(node.instances.enumerated()), id: \.element.id) { idx, inst in
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(inst.typeName)
                                                .font(EditorialFonts.codeInline)
                                                .fontWeight(.semibold)
                                                .foregroundStyle(palette.ink)
                                                .fixedSize(horizontal: false, vertical: true)

                                            EditorialInlineText(
                                                inst.behavior,
                                                font: EditorialFonts.captionProse,
                                                color: palette.secondaryInk,
                                                codePointSize: 13,
                                                lineSpacing: 4.5
                                            )
                                            .fixedSize(horizontal: false, vertical: true)

                                            if let example = inst.example, !example.isEmpty {
                                                Text(HaskellSyntaxHighlighter.highlight(example, onDarkWell: palette.isDark))
                                                    .font(EditorialFonts.codeCaption)
                                                    .lineSpacing(4)
                                                    .multilineTextAlignment(.leading)
                                                    .textSelection(.enabled)
                                                    .fixedSize(horizontal: false, vertical: true)
                                                    .padding(.horizontal, 12)
                                                    .padding(.vertical, 9)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                    .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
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
                                    .font(EditorialFonts.footnote)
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
                        withAnimation(.easeOut(duration: 0.22)) {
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
    }

    private func sheetSectionHeader(_ title: String, count: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(EditorialFonts.subheading)
                .foregroundStyle(palette.ink)
            if let count {
                Text("\(count)")
                    .font(EditorialFonts.monoNumeral)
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
                        .font(EditorialFonts.footnote.weight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold)))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.codeHeader.opacity(0.68))

                HairlineDivider()

                Text(HaskellSyntaxHighlighter.highlight(code, onDarkWell: palette.isDark))
                    .font(EditorialFonts.codeInline)
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4.5)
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
                .font(EditorialFonts.monoBadge)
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
            .font(EditorialFonts.codeCaption)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minHeight: 32)
            .background(Capsule().fill(bg))
            .overlay(
                Capsule()
                    .strokeBorder(palette.isHighContrast ? fg.opacity(0.6) : fg.opacity(0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.6)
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

// MARK: - Isolated GPU-Accelerated Full-Bleed Constellation Stage (120fps Pan, Zoom & Metal Spotlight)

private struct TypeclassGraphStageView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: PrecomputedTypeclassLayout
    let selectedNodeId: String?
    let selectedClusterId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let isDetailSheetOpen: Bool
    @Binding var cameraRequest: GraphCameraRequest?
    @Binding var reportedZoomPercent: Int
    let onTapNode: (String) -> Void

    // Committed viewport transform (applied purely on GPU layer — zero child relayout during drag/pinch)
    @State private var scale: CGFloat = 0.85
    @State private var offset: CGSize = .zero
    @State private var lastViewportSize: CGSize = .zero
    @State private var hasFittedInitial: Bool = false
    @State private var userHasManuallyTransformed: Bool = false

    // Spring-driven Metal shader wave phase & selected node sheen sweep angle (zero idle timer!)
    @State private var shaderPhase: Double = 0.0
    @State private var selectionSheenAngle: Double = 0.35

    // Transient live gesture deltas (auto-reset via @GestureState)
    @GestureState private var liveMagnification: CGFloat = 1.0
    @GestureState private var liveTranslation: CGSize = .zero

    private let maxZoom: CGFloat = 2.25

    private func dockMetrics(for viewport: CGSize) -> (topInset: CGFloat, bottomInset: CGFloat, sideInset: CGFloat) {
        if viewport.width >= 660 {
            // Single-row floating Specimen Card + Camera Control Pill at bottom
            return (topInset: 18, bottomInset: 122, sideInset: 22)
        } else {
            // Stacked Specimen Card + Camera Control Pill (12pt glass-halo spacing) on narrow / sidebar-open detail panes
            return (topInset: 18, bottomInset: 184, sideInset: 16)
        }
    }

    private func defaultCenterOffset(for viewport: CGSize) -> CGSize {
        let m = dockMetrics(for: viewport)
        return CGSize(width: 0, height: (m.topInset - m.bottomInset) * 0.5)
    }

    private func minZoom(for viewport: CGSize) -> CGFloat {
        let fit = computeFitScale(for: viewport)
        return min(0.45, max(0.32, fit * 0.72))
    }

    /// Projects the selected node's world-space center into viewport-normalized `0...1` coordinates
    /// so the Metal `constellationField` radial spotlight & interference rings sit directly behind it.
    private func projectedFocusUV(
        viewport: CGSize,
        effectiveScale: CGFloat,
        effectiveOffset: CGSize
    ) -> CGPoint {
        guard viewport.width > 10, viewport.height > 10,
              let selectedId = selectedNodeId,
              let item = layout.nodesById[selectedId] else {
            return CGPoint(x: 0.44, y: 0.40)
        }
        let vx = viewport.width * 0.5 + (item.center.x - layout.canvasSize.width * 0.5) * effectiveScale + effectiveOffset.width
        let vy = viewport.height * 0.5 + (item.center.y - layout.canvasSize.height * 0.5) * effectiveScale + effectiveOffset.height
        return CGPoint(
            x: min(max(vx / viewport.width, 0.06), 0.94),
            y: min(max(vy / viewport.height, 0.06), 0.94)
        )
    }

    var body: some View {
        GeometryReader { geo in
            let viewport = geo.size
            let minZ = minZoom(for: viewport)
            // Frame 0 uses computed dock-aware fit immediately so there is ZERO initial jump on tab switch
            let baseScale = hasFittedInitial ? scale : computeFitScale(for: viewport)
            let baseOffset = hasFittedInitial ? offset : defaultCenterOffset(for: viewport)
            let currentScale = min(max(baseScale * liveMagnification, minZ), maxZoom)
            let currentOffset = CGSize(
                width: baseOffset.width + liveTranslation.width,
                height: baseOffset.height + liveTranslation.height
            )

            let focusUV = projectedFocusUV(
                viewport: viewport,
                effectiveScale: currentScale,
                effectiveOffset: currentOffset
            )
            let activeCluster = selectedClusterId ?? "container-effect"
            let spotlightAccent = TypeclassClusterStyle.color(for: activeCluster, palette: palette)
            let spotlightSecondary = TypeclassClusterStyle.secondaryShaderColor(for: activeCluster, palette: palette)

            let dragGesture = DragGesture(minimumDistance: 5)
                .updating($liveTranslation) { value, state, _ in
                    state = value.translation
                }
                .onEnded { value in
                    userHasManuallyTransformed = true
                    let candidate = CGSize(
                        width: baseOffset.width + value.translation.width,
                        height: baseOffset.height + value.translation.height
                    )
                    let clamped = clampedOffset(candidate, scale: baseScale, viewport: viewport)
                    if reduceMotion {
                        offset = clamped
                    } else {
                        withAnimation(EditorialMotion.snappy) {
                            offset = clamped
                        }
                    }
                }

            let magnifyGesture = MagnifyGesture()
                .updating($liveMagnification) { value, state, _ in
                    state = value.magnification
                }
                .onEnded { value in
                    userHasManuallyTransformed = true
                    let nextScale = min(max(baseScale * value.magnification, minZ), maxZoom)
                    let clamped = clampedOffset(baseOffset, scale: nextScale, viewport: viewport)
                    let apply = {
                        scale = nextScale
                        offset = clamped
                        reportedZoomPercent = Int((nextScale * 100).rounded())
                    }
                    if reduceMotion {
                        apply()
                    } else {
                        withAnimation(EditorialMotion.snappy) { apply() }
                    }
                }

            ZStack {
                // Layer 0: Custom Metal Shader Atmospheric Constellation Field
                // Soft radial spotlight + precision lattice dots + interference contour rings glide smoothly behind active node
                ConstellationShaderSurface(
                    focus: focusUV,
                    accentColor: spotlightAccent,
                    secondaryColor: spotlightSecondary,
                    baseColor: palette.canvas,
                    phase: shaderPhase
                )
                .frame(width: viewport.width, height: viewport.height)

                // Layer 0.5: Background double-tap target behind nodes (zero conflict with node double-tap to open sheet)
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        userHasManuallyTransformed = false
                        fitToViewport(viewport, animated: true)
                    }

                // Layer 1 + 2: Single composited graph world transformed purely via GPU scaleEffect + offset
                ZStack(alignment: .topLeading) {
                    // Single-pass Canvas: translucent cluster architectural zones + Bézier edges + luminous lineage beams
                    TypeclassGraphEdgesCanvas(
                        layout: layout,
                        selectedNodeId: selectedNodeId,
                        ancestors: ancestors,
                        descendants: descendants,
                        companions: companions,
                        showConceptualEdges: showConceptualEdges,
                        showMutedLabels: baseScale >= 0.90,
                        palette: palette
                    )
                    .equatable()
                    .frame(width: layout.canvasSize.width, height: layout.canvasSize.height)
                    .allowsHitTesting(false)

                    // Lightweight Equatable sculptural node pills (zero nested GeometryReaders, zero shadows, zero blurs)
                    ForEach(layout.nodes) { item in
                        let role = nodeRole(for: item.node.id)
                        TypeclassGraphNodeCard(
                            item: item,
                            role: role,
                            hasSelection: selectedNodeId != nil,
                            sheenAngle: role == .selected ? selectionSheenAngle : 0.35,
                            palette: palette,
                            onTap: {
                                onTapNode(item.node.id)
                            }
                        )
                        .equatable()
                        .position(item.center)
                    }
                }
                .frame(width: layout.canvasSize.width, height: layout.canvasSize.height)
                .scaleEffect(currentScale, anchor: .center)
                .offset(currentOffset)
            }
            .frame(width: viewport.width, height: viewport.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(dragGesture)
            .simultaneousGesture(magnifyGesture)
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
                } else if !userHasManuallyTransformed && sizeDelta > 20 {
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
            .onChange(of: selectedNodeId) { _, _ in
                guard !reduceMotion else { return }
                // Gently ripple the interference rings & sweep the selected node's metallic sheen once per selection
                withAnimation(EditorialMotion.smooth) {
                    shaderPhase += 0.9
                    selectionSheenAngle = selectionSheenAngle > 0 ? -0.45 : 0.45
                }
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
            return 0.78
        }
        let metrics = dockMetrics(for: viewport)
        let usableW = max(200, viewport.width - metrics.sideInset * 2)
        let usableH = max(200, viewport.height - metrics.topInset - metrics.bottomInset)
        let sx = usableW / layout.canvasSize.width
        let sy = usableH / layout.canvasSize.height
        return min(max(min(sx, sy), 0.40), 1.24)
    }

    private func fitToViewport(_ viewport: CGSize, animated: Bool) {
        let targetScale = computeFitScale(for: viewport)
        let targetOffset = defaultCenterOffset(for: viewport)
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
        let minZ = minZoom(for: viewport)
        switch request {
        case .fitToScreen:
            userHasManuallyTransformed = false
            fitToViewport(viewport, animated: true)

        case .zoomBy(let delta):
            userHasManuallyTransformed = true
            let next = min(max(scale + delta, minZ), maxZoom)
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
            let focusScale = min(max(max(scale, fitScale * 1.22), 0.94), 1.32)
            let dx = (layout.canvasSize.width * 0.5 - target.center.x) * focusScale
            // When the 0.64 spatial sheet is open, bias the focused node cleanly into the visible upper 36% sky
            let verticalBias: CGFloat = isDetailSheetOpen
                ? -viewport.height * 0.28
                : defaultCenterOffset(for: viewport).height * 0.85
            let dy = (layout.canvasSize.height * 0.5 - target.center.y) * focusScale + verticalBias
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
        let limitY = max(140, scaledH * 0.52 + viewport.height * 0.24)
        return CGSize(
            width: min(max(proposed.width, -limitX), limitX),
            height: min(max(proposed.height, -limitY), limitY)
        )
    }
}

// MARK: - Single-Pass Architectural Canvas for Translucent Cluster Zones, Edges & Luminous Lineage

private struct TypeclassGraphEdgesCanvas: View, Equatable {
    let layout: PrecomputedTypeclassLayout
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
            drawClusterZones(in: &context)
            drawEdges(in: &context)
        }
    }

    private func drawClusterZones(in context: inout GraphicsContext) {
        let activeClusterId = selectedNodeId.flatMap { layout.nodesById[$0]?.node.cluster }

        for clusterItem in layout.clusters {
            let rect = clusterItem.rect
            let rounded = Path(roundedRect: rect, cornerRadius: 20)
            let accentColor = TypeclassClusterStyle.color(for: clusterItem.cluster.id, palette: palette)
            let isActiveCluster = activeClusterId == clusterItem.cluster.id

            // Translucent architectural veil so the Metal ConstellationShaderSurface rings & spotlight shine through
            let veilOpacity: Double = palette.isDark
                ? (isActiveCluster ? 0.40 : 0.28)
                : (isActiveCluster ? 0.58 : 0.44)
            let strokeOpacity: Double = palette.isHighContrast
                ? 0.50
                : (isActiveCluster ? (palette.isDark ? 0.42 : 0.30) : (palette.isDark ? 0.18 : 0.15))

            context.fill(rounded, with: .color(palette.folio.opacity(veilOpacity)))
            context.stroke(
                rounded,
                with: .color(accentColor.opacity(strokeOpacity)),
                style: StrokeStyle(lineWidth: isActiveCluster ? 1.15 : 0.75)
            )

            // Crisp architectural accent bar + clean Chinese zone title
            let barRect = CGRect(x: rect.minX + 16, y: rect.minY + 15, width: 3.5, height: 13)
            context.fill(Path(roundedRect: barRect, cornerRadius: 1.75), with: .color(accentColor))

            let zhTitle = Text(clusterItem.cluster.labelZh)
                .font(.system(size: 13, weight: .semibold, design: .default))
                .foregroundStyle(isActiveCluster ? palette.ink : palette.secondaryInk)
            context.draw(
                zhTitle,
                at: CGPoint(x: rect.minX + 26, y: rect.minY + 21.5),
                anchor: .leading
            )
        }
    }

    private func drawEdges(in context: inout GraphicsContext) {
        let hasFocus = selectedNodeId != nil
        var highlightedEdges: [(edge: PrecomputedTypeclassEdge, kind: HighlightEdgeKind)] = []

        // Pass 1: Calm low-contrast architectural background edges
        for item in layout.edges {
            if !item.isSuperclass && !showConceptualEdges { continue }

            let kind = highlightKind(for: item)
            if kind != .dimmed {
                highlightedEdges.append((item, kind))
                continue
            }

            let baseColor: Color = item.isSuperclass
                ? palette.structuralRule.opacity(hasFocus ? 0.28 : 0.55)
                : palette.mutedInk.opacity(hasFocus ? 0.16 : 0.36)

            let style: StrokeStyle = item.isSuperclass
                ? StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
                : StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round, dash: [5, 4])

            let curve = item.curvePath
            context.stroke(curve, with: .color(baseColor), style: style)
            context.fill(item.arrowPath, with: .color(baseColor))

            if !hasFocus && showMutedLabels, let label = item.labelText, let pt = item.labelCenter {
                drawEdgeLabel(label, at: pt, color: palette.secondaryInk, isHighlighted: false, in: &context)
            }
        }

        // Pass 2: Luminous directional lineage beams & crisp foreground curves
        for entry in highlightedEdges {
            let item = entry.edge
            let curve = item.curvePath
            let color: Color = {
                switch entry.kind {
                case .ancestorChain: return palette.accent
                case .descendantChain: return palette.jade
                case .conceptualActive: return palette.vermilion
                case .dimmed: return palette.structuralRule
                }
            }()

            // Soft luminous under-beam (pure Canvas stroke — zero blur cost!)
            context.stroke(
                curve,
                with: .color(color.opacity(palette.isDark ? 0.24 : 0.15)),
                style: StrokeStyle(lineWidth: item.isSuperclass ? 7.5 : 5.2, lineCap: .round, lineJoin: .round)
            )

            // Crisp directional foreground curve
            let style: StrokeStyle = item.isSuperclass
                ? StrokeStyle(lineWidth: 2.35, lineCap: .round, lineJoin: .round)
                : StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round, dash: [6, 4])

            context.stroke(curve, with: .color(color), style: style)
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
        let weightedWidth: CGFloat = label.unicodeScalars.reduce(0) { acc, scalar in
            acc + (scalar.isASCII ? 6.6 : 11.2)
        }
        let pillW = max(58, weightedWidth + 18)
        let pillH: CGFloat = 20
        let pillRect = CGRect(
            x: point.x - pillW * 0.5,
            y: point.y - pillH * 0.5,
            width: pillW,
            height: pillH
        )
        let pillPath = Path(roundedRect: pillRect, cornerRadius: 10)
        context.fill(pillPath, with: .color(palette.elevatedSurface.opacity(isHighlighted ? 0.97 : 0.88)))
        context.stroke(
            pillPath,
            with: .color(isHighlighted ? color.opacity(0.55) : palette.hairline),
            style: StrokeStyle(lineWidth: isHighlighted ? 0.95 : 0.5)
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

    private func highlightKind(for item: PrecomputedTypeclassEdge) -> HighlightEdgeKind {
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

// MARK: - Lightweight Sculptural Constellation Node Pill (Zero Shadows, Zero Blurs, GPU Sheen on Selected)

private enum GraphNodeRole {
    case selected
    case ancestor
    case descendant
    case companion
    case neutral
}

private struct TypeclassGraphNodeCard: View, Equatable {
    let item: PrecomputedTypeclassNode
    let role: GraphNodeRole
    let hasSelection: Bool
    let sheenAngle: Double
    let palette: EditorialPalette
    let onTap: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item.id == rhs.item.id
            && lhs.item.rect == rhs.item.rect
            && lhs.role == rhs.role
            && lhs.hasSelection == rhs.hasSelection
            && lhs.sheenAngle == rhs.sheenAngle
            && lhs.palette == rhs.palette
    }

    private var isHighlighted: Bool {
        role != .neutral
    }

    private var isRecessed: Bool {
        hasSelection && !isHighlighted
    }

    private var clusterAccent: Color {
        TypeclassClusterStyle.color(for: item.node.cluster, palette: palette)
    }

    private var backgroundColor: Color {
        switch role {
        case .selected:
            return clusterAccent
        case .ancestor, .descendant, .companion:
            return palette.elevatedSurface
        case .neutral:
            return palette.elevatedSurface.opacity(isRecessed ? (palette.isDark ? 0.76 : 0.96) : 1.0)
        }
    }

    private var tintOverlay: Color {
        switch role {
        case .selected: return Color.clear
        case .ancestor: return palette.accentTint
        case .descendant: return palette.jadeTint
        case .companion: return palette.vermilionTint
        case .neutral: return Color.clear
        }
    }

    private var titleColor: Color {
        switch role {
        case .selected:
            return palette.accentForeground
        case .ancestor, .descendant, .companion:
            return palette.ink
        case .neutral:
            return isRecessed ? palette.secondaryInk : palette.ink
        }
    }

    private var subtitleColor: Color {
        role == .selected ? palette.accentForeground.opacity(0.90) : palette.mutedInk
    }

    private var borderColor: Color {
        switch role {
        case .selected: return clusterAccent
        case .ancestor: return palette.accent.opacity(0.76)
        case .descendant: return palette.jade.opacity(0.76)
        case .companion: return palette.vermilion.opacity(0.76)
        case .neutral: return palette.structuralRule.opacity(isRecessed ? (palette.isDark ? 0.42 : 0.72) : 0.62)
        }
    }

    private var roleTag: (text: String, fg: Color, bg: Color)? {
        switch role {
        case .selected: return nil
        case .ancestor: return ("超类", palette.accent, palette.accentTint)
        case .descendant: return ("子类", palette.jade, palette.jadeTint)
        case .companion: return ("关联", palette.vermilion, palette.vermilionTint)
        case .neutral: return nil
        }
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                // Sculptural vertical cluster indicator bar
                Capsule()
                    .fill(
                        role == .selected
                            ? palette.accentForeground.opacity(0.90)
                            : clusterAccent.opacity(isRecessed ? (palette.isDark ? 0.62 : 0.76) : 1.0)
                    )
                    .frame(width: 3, height: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(alignment: .center, spacing: 4) {
                        Text(item.node.id)
                            .font(.system(size: 14, weight: role == .selected ? .bold : .semibold, design: .monospaced))
                            .foregroundStyle(titleColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)

                        Spacer(minLength: 2)

                        if let tag = roleTag {
                            Text(tag.text)
                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(tag.fg)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(tag.bg, in: Capsule())
                        }
                    }

                    Text(item.node.kindShort)
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundStyle(subtitleColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(width: item.rect.width, height: item.rect.height, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(backgroundColor)
                    if tintOverlay != .clear {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(tintOverlay)
                    }
                }
            )
            .overlay {
                // Subtle pure-GPU Metal refractive sheen ONLY on the active selected node
                if role == .selected {
                    SpectralSheenOverlay(angle: sheenAngle, intensity: 0.58)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        borderColor,
                        lineWidth: role == .selected ? 1.5 : (isHighlighted ? 1.25 : 0.75)
                    )
            )
            .overlay {
                if role == .selected {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(clusterAccent.opacity(palette.isDark ? 0.44 : 0.32), lineWidth: 2.5)
                        .padding(-4.5)
                }
            }
            .scaleEffect(role == .selected ? 1.04 : 1.0)
            .opacity(isRecessed ? (palette.isDark ? 0.78 : 0.94) : 1.0)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(ConstellationTactileButtonStyle(pressedOpacity: 0.82))
        .hoverEffect(.lift)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.node.id)，种类 \(item.node.kind)")
        .accessibilityHint("轻点选中并高亮超类与子类关系链，双击打开定律与定义详情")
        .accessibilityAddTraits(role == .selected ? [.isButton, .isSelected] : [.isButton])
    }
}
