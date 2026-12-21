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

    // Typed Holes progress & filter coordination between Sidebar and Detail
    var holeFilterRaw: String = TypedHoleFilter.all.rawValue
    var solvedHoleIds: Set<String> = []
    var selectedCandidateByHole: [String: String] = [:]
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
/// Renders inside the single root `NavigationSplitView` sidebar using shared `StudioSidebar*` primitives.
public struct TypeclassSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var segmentedSubmode: TypeclassSubmode = .graph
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

    /// Syncs `segmentedSubmode` (whose `StudioSlidingSegmentedControl` thumb glides at 120fps via
    /// `matchedGeometryEffect`) with `store.typeclassSubmode` inside a non-animated transaction so
    /// the sidebar `List` swaps 30+ rows instantaneously with zero structural-diff lag.
    private func commitSubmodeChange(_ newMode: TypeclassSubmode) {
        guard store.typeclassSubmode != newMode else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            store.typeclassSubmode = newMode
        }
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
                    StudioSlidingSegmentedControl(
                        options: TypeclassSubmode.allCases,
                        selection: $segmentedSubmode,
                        style: .fullWidth,
                        accessibilityTitle: "切换代数图谱与 Typed Holes",
                        title: \.title
                    )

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
        .onAppear {
            segmentedSubmode = store.typeclassSubmode
        }
        .onChange(of: segmentedSubmode) { _, newMode in
            commitSubmodeChange(newMode)
        }
        .onChange(of: store.typeclassSubmode) { _, newMode in
            guard segmentedSubmode != newMode else { return }
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                segmentedSubmode = newMode
            }
        }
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
                                StudioHaptics.selection()
                                withAnimation(EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion)) {
                                    store.selectedTypeclassId = node.id
                                }
                                studio.requestFocus(on: node.id, in: repository)
                            },
                            leading: {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(TypeclassClusterStyle.color(for: node.cluster, palette: palette))
                                    .frame(width: 3.5, height: max(14, round(14 * fontScale.scaleMultiplier)))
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
                            StudioHaptics.selection()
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
                                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)
                                    .symbolEffect(.bounce.byLayer, value: isSolved)
                                    .symbolEffectsRemoved(reduceMotion)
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
/// - Clean architectural world-space infinite drafting dot grid over matte `StudioCanvasBackdrop` (ZERO circular rings).
/// - Apple Freeform / Maps-grade 1:1 pixel-locked pan, two-finger focal-point pinch zoom & damped inertial deceleration.
/// - Keep-alive lazy-mounted `ZStack` + pre-warmed `PreparedTypedHole` cache for 0ms instant `代数图谱 <-> Typed Holes` switching.
/// - Weighted spring specimen card / spatial sheet & `EditorialFluidDisclosure` GHC diagnostics with full `\.studioFontScale` scaling.
public struct TypeclassDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.isWorkspaceActive) private var isWorkspaceActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var cameraHUD = TypeclassCameraHUDState()

    private static let sheetMediumDetent: PresentationDetent = .fraction(0.64)

    // Keep-alive submode mount flags (each submode mounts once on first visit and stays warm with 0ms toggle cost)
    @State private var hasMountedGraph: Bool = false
    @State private var hasMountedTypedHoles: Bool = false

    // Full-bleed graph camera & spatial sheet state
    @State private var showConceptualEdges: Bool = true
    @State private var cameraRequest: GraphCameraRequest? = nil
    @State private var pendingFocusNodeId: String? = nil
    @State private var presentedSheet: TypeclassSheetDestination? = nil
    @State private var sheetDetent: PresentationDetent = TypeclassDetailView.sheetMediumDetent

    // Zero-latency single-tap selection + double-tap sheet open tracking
    @State private var lastTappedNodeId: String? = nil
    @State private var lastNodeTapTime: Date = .distantPast

    // Discrete SF Symbol micro-bounce tokens for HUD controls
    @State private var zoomOutBounceCount: Int = 0
    @State private var zoomInBounceCount: Int = 0
    @State private var focusBounceCount: Int = 0
    @State private var fitBounceCount: Int = 0

    public init() {}

    // MARK: - O(1) Derived Lookups (Zero Main-Thread Layout or Parsing)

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

    private var activePreparedHole: PreparedTypedHole? {
        guard let hole = activeHole else { return nil }
        return repository.preparedTypedHole(id: hole.id, palette: palette, fontScale: fontScale)
    }

    // MARK: - Body

    public var body: some View {
        let isGraphActive = store.typeclassSubmode == .graph
        let isHolesActive = store.typeclassSubmode == .typedHoles
        let shouldMountGraph = hasMountedGraph || isGraphActive
        let shouldMountHoles = hasMountedTypedHoles || isHolesActive

        ZStack {
            if shouldMountGraph {
                graphStudioStage(isActive: isGraphActive && isWorkspaceActive)
                    .opacity(isGraphActive ? 1 : 0)
                    .allowsHitTesting(isGraphActive)
                    .accessibilityHidden(!isGraphActive)
                    .zIndex(isGraphActive ? 1 : 0)
            }

            if shouldMountHoles {
                TypedHolesWorkbenchView(
                    hole: activeHole,
                    allHoles: dataset.typedHoles,
                    preparedHole: activePreparedHole,
                    isActive: isHolesActive && isWorkspaceActive,
                    onSelectCandidate: { candidate, hole in
                        testCandidate(candidate, for: hole)
                    },
                    onAdvanceToNextHole: {
                        advanceToNextTypedHole()
                    }
                )
                .opacity(isHolesActive ? 1 : 0)
                .allowsHitTesting(isHolesActive)
                .accessibilityHidden(!isHolesActive)
                .zIndex(isHolesActive ? 1 : 0)
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion),
            value: store.typeclassSubmode
        )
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
            .environment(\.studioFontScale, fontScale)
            .preferredColorScheme(palette.theme.preferredColorScheme)
            .presentationDetents([Self.sheetMediumDetent, .large], selection: $sheetDetent)
            .presentationBackgroundInteraction(.enabled(upThrough: Self.sheetMediumDetent))
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(24)
            .presentationBackground(palette.folio)
        }
        .task(id: "\(palette.cacheKey)::\(fontScale.rawValue)") {
            await repository.prewarmTypedHoles(palette: palette, fontScale: fontScale)
        }
        .onAppear {
            syncInitialSelections()
            recordMountedSubmode(store.typeclassSubmode)
            consumeDebugSheetFlagIfNeeded()
        }
        .onChange(of: store.debugOpenTypeclassSheet) { _, shouldOpen in
            if shouldOpen {
                consumeDebugSheetFlagIfNeeded()
            }
        }
        .onChange(of: store.typeclassSubmode) { _, newMode in
            recordMountedSubmode(newMode)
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

    // MARK: - Native Detail Toolbar

    @ToolbarContentBuilder
    private var detailToolbarItems: some ToolbarContent {
        if store.typeclassSubmode == .typedHoles,
           let hole = activeHole,
           let relatedTC = hole.relatedTypeclass,
           repository.typeclassNode(id: relatedTC) != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    selectNode(relatedTC, focusOnCanvas: true)
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        store.typeclassSubmode = .graph
                    }
                } label: {
                    Label("查看 \(relatedTC)", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
            }
        }
    }

    // MARK: - Full-Bleed Architectural Graph Stage

    @ViewBuilder
    private func graphStudioStage(isActive: Bool) -> some View {
        if dataset.nodes.isEmpty {
            ContentUnavailableView(
                "正在载入 Typeclassopedia 代数图谱",
                systemImage: "point.3.connected.trianglepath.dotted",
                description: Text("核心类型类节点与超类关系即将就绪。")
            )
        } else {
            let isSheetOpen = presentedSheet != nil

            ZStack {
                TypeclassGraphStageView(
                    layout: activeLayout,
                    selectedNodeId: selectedNode?.id,
                    ancestors: activeAncestors,
                    descendants: activeDescendants,
                    companions: activeCompanions,
                    showConceptualEdges: showConceptualEdges,
                    isDetailSheetOpen: isSheetOpen,
                    isStageActive: isActive,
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
        }
    }

    // MARK: - Floating Spatial Specimen Dock + Camera Pill (`ViewThatFits` Guaranteed Zero Overlap)

    @ViewBuilder
    private func floatingBottomDock(isSheetOpen: Bool) -> some View {
        let wideCardMax: CGFloat = fontScale == .large ? 464 : 420
        let medCardMax: CGFloat = fontScale == .large ? 412 : 380

        let dockContent = ViewThatFits(in: .horizontal) {
            // 1. Wide (Full-bleed portrait >= 780pt & Landscape): Specimen Card leading + full-label Camera Pill trailing
            HStack(alignment: .bottom, spacing: 10) {
                if let node = selectedNode {
                    floatingSpecimenCard(for: node, compact: false, isSheetOpen: isSheetOpen)
                        .frame(minWidth: 356, idealWidth: wideCardMax - 16, maxWidth: wideCardMax, alignment: .leading)
                }
                Spacer(minLength: 6)
                floatingCameraControlPill(compactLabels: false, iconOnlyConceptual: false)
            }

            // 2. Medium (~650pt...779pt): Compact Specimen Card leading + icon-led Camera Pill trailing
            HStack(alignment: .bottom, spacing: 8) {
                if let node = selectedNode {
                    floatingSpecimenCard(for: node, compact: true, isSheetOpen: isSheetOpen)
                        .frame(minWidth: 304, idealWidth: medCardMax - 18, maxWidth: medCardMax, alignment: .leading)
                }
                Spacer(minLength: 6)
                floatingCameraControlPill(compactLabels: true, iconOnlyConceptual: false)
            }

            // 3. Narrow Split / Sidebar Open (~390pt...649pt): Clean vertical stack with 12pt glass-halo clearance
            VStack(alignment: .trailing, spacing: 12) {
                if let node = selectedNode {
                    floatingSpecimenCard(for: node, compact: false, isSheetOpen: isSheetOpen)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                floatingCameraControlPill(compactLabels: false, iconOnlyConceptual: false)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)

            // 4. Compact Slide Over (< 390pt): Compact Specimen Card + compact icon-only Camera Pill with 12pt clearance
            VStack(alignment: .trailing, spacing: 12) {
                if let node = selectedNode {
                    floatingSpecimenCard(for: node, compact: true, isSheetOpen: isSheetOpen)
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

    private func floatingSpecimenCard(
        for node: TypeclassNode,
        compact: Bool,
        isSheetOpen: Bool
    ) -> some View {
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
                        .font(EditorialFonts.scaledCode(compact ? 15.5 : 16.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .contentTransition(.opacity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .layoutPriority(2)

                    Text(node.kindShort)
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(clusterColor)
                        .contentTransition(.opacity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.80)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule()
                                .fill(clusterColor.opacity(palette.isDark ? 0.20 : 0.11))
                        )
                        .layoutPriority(1)

                    if !compact {
                        Text(lineageText)
                            .font(EditorialFonts.scaled(12.5, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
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
                    node.intuition,
                    font: EditorialFonts.scaledFootnote(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 12,
                    lineSpacing: 1,
                    lineLimit: 1,
                    showCodeBackground: false
                )
                .contentTransition(.opacity)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion), value: node.id)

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
            // Conceptual edges toggle (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    showConceptualEdges.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "link")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(showConceptualEdges ? palette.vermilion : palette.mutedInk)
                        .symbolEffect(.bounce, value: showConceptualEdges)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)

                    if !iconOnlyConceptual {
                        Text("概念边")
                            .font(showConceptualEdges ? activeLabelFont : controlLabelFont)
                            .foregroundStyle(showConceptualEdges ? palette.vermilion : palette.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(
                    Capsule()
                        .fill(showConceptualEdges ? palette.vermilionTint : Color.clear)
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
            if let node = selectedNode, activeLayout.nodesById[node.id] != nil {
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

    private func recordMountedSubmode(_ mode: TypeclassSubmode) {
        switch mode {
        case .graph:
            if !hasMountedGraph { hasMountedGraph = true }
        case .typedHoles:
            if !hasMountedTypedHoles { hasMountedTypedHoles = true }
        }
    }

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
        StudioHaptics.tap()
        sheetDetent = Self.sheetMediumDetent
        if reduceMotion {
            presentedSheet = .specimen
        } else {
            withAnimation(EditorialMotion.disclosure) {
                presentedSheet = .specimen
            }
        }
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
        if store.selectedTypeclassId != id {
            StudioHaptics.selection()
        }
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
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            studio.selectedCandidateByHole[hole.id] = candidate.id
        }
        if candidate.isValid {
            StudioHaptics.success()
            _ = studio.solvedHoleIds.insert(hole.id)
            let awarded = store.awardXP(
                25,
                reason: "Typed Hole 类型统一通过",
                awardKey: "typed-hole::\(hole.id)",
                showHudToast: true
            )
            if !awarded {
                store.showHud(
                    icon: "checkmark.seal.fill",
                    message: "类型统一通过 · \(candidate.code)",
                    tone: .jade
                )
            }
        } else {
            StudioHaptics.softError()
            studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)", default: 0] &+= 1
        }
    }

    private func advanceToNextTypedHole() {
        let holes = dataset.typedHoles
        guard !holes.isEmpty else { return }
        StudioHaptics.impact()

        let currentIndex = activeHole.flatMap { current in
            holes.firstIndex(where: { $0.id == current.id })
        } ?? 0

        // Prefer the next unsolved hole after current index; fall back cleanly to sequential wrap-around
        let total = holes.count
        var nextHole: TypedHoleChallenge?
        for offset in 1...total {
            let candidate = holes[(currentIndex + offset) % total]
            if !studio.solvedHoleIds.contains(candidate.id) {
                nextHole = candidate
                break
            }
        }
        let target = nextHole ?? holes[(currentIndex + 1) % total]
        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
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
    @State private var isWideCanvas: Bool = false

    let hole: TypedHoleChallenge?
    let allHoles: [TypedHoleChallenge]
    let preparedHole: PreparedTypedHole?
    let isActive: Bool
    let onSelectCandidate: (TypedHoleCandidate, TypedHoleChallenge) -> Void
    let onAdvanceToNextHole: () -> Void

    private var currentHoleIndex: Int? {
        guard let hole else { return nil }
        return allHoles.firstIndex(where: { $0.id == hole.id })
    }

    private var solvedHoleIndices: Set<Int> {
        var result: Set<Int> = []
        for (idx, item) in allHoles.enumerated() where studio.solvedHoleIds.contains(item.id) {
            result.insert(idx)
        }
        return result
    }

    var body: some View {
        if let hole {
            let prepared = preparedHole ?? PreparedTypedHoleBuilder.build(
                hole: hole,
                palette: palette,
                fontScale: fontScale
            )
            let selectedCandidateId = studio.selectedCandidateByHole[hole.id]
            let selectedPreparedCandidate = selectedCandidateId.flatMap { prepared.candidatesById[$0] }

            ZStack {
                StudioCanvasBackdrop()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if !allHoles.isEmpty {
                            typedHoleMasteryTrackBar(hole: hole)
                        }
                        typedHoleHeader(prepared: prepared)
                        typedHoleExpressionPlate(
                            prepared: prepared,
                            selectedCandidate: selectedPreparedCandidate
                        )

                        if isWideCanvas {
                            HStack(alignment: .top, spacing: 26) {
                                VStack(alignment: .leading, spacing: 20) {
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

                                VStack(alignment: .leading, spacing: 20) {
                                    ghcHintDisclosurePanel(prepared: prepared)
                                    unificationDerivationSection(prepared: prepared)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        } else {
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
                            ghcHintDisclosurePanel(prepared: prepared)
                            unificationDerivationSection(prepared: prepared)
                        }
                    }
                    .frame(maxWidth: EditorialMetrics.breakoutMaxWidth, alignment: .leading)
                    .padding(.horizontal, isWideCanvas ? 32 : 18)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.size.width >= 760
            } action: { wide in
                if isWideCanvas != wide {
                    isWideCanvas = wide
                }
            }
        } else {
            ContentUnavailableView(
                "暂无 Typed Holes 挑战",
                systemImage: "questionmark.square.dashed",
                description: Text("请从左侧目录选择一道类型推导题。")
            )
        }
    }

    private func typedHoleMasteryTrackBar(hole: TypedHoleChallenge) -> some View {
        let solvedSet = solvedHoleIndices
        let total = allHoles.count
        let activeIdx = currentHoleIndex
        let isCurrentSolved = studio.solvedHoleIds.contains(hole.id)

        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text("推导掌握进度")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)

                    if let activeIdx {
                        Text("· 第 \(String(format: "%02d", activeIdx + 1)) / \(String(format: "%02d", total)) 题")
                            .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                            .contentTransition(.numericText())
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                value: activeIdx
                            )
                    }
                }

                Spacer(minLength: 8)

                if isCurrentSolved {
                    EditorialBadge(
                        "已统一 \(solvedSet.count)/\(total)",
                        tone: .verified,
                        systemImage: "checkmark.seal.fill"
                    )
                    .transition(.scale(scale: 0.90).combined(with: .opacity))
                } else {
                    HStack(spacing: 6) {
                        Text("\(solvedSet.count)/\(total)")
                            .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                            .contentTransition(.numericText())
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                value: solvedSet.count
                            )
                        EditorialBadge("+25 XP", tone: .accent, systemImage: "sparkles")
                    }
                }
            }

            EditorialSegmentedProgressTrack(
                total: total,
                completedIndices: solvedSet,
                activeIndex: activeIdx,
                compact: false
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
    }

    private func typedHoleHeader(prepared: PreparedTypedHole) -> some View {
        let hole = prepared.hole
        return VStack(alignment: .leading, spacing: 10) {
            TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                EditorialBadge(hole.conceptTag, tone: .accent, systemImage: "questionmark.square.dashed")
                EditorialBadge("_ :: \(hole.inferredHoleType)", tone: .neutral)
                if studio.solvedHoleIds.contains(hole.id) {
                    EditorialBadge("已验证", tone: .verified, systemImage: "checkmark.circle.fill")
                }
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
            guard let candidate else { return palette.vermilion }
            return candidate.isValid ? palette.jade : palette.vermilion
        }()
        let holeFillTint: Color = {
            guard let candidate else { return palette.vermilionTint }
            return candidate.isValid ? palette.jadeTint : palette.vermilionTint
        }()
        let statusTitle: String = {
            guard let candidate else { return "类型空洞推导式" }
            return candidate.isValid ? "类型统一成功" : "类型不匹配"
        }()
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"
        let exprFont = EditorialFonts.scaledCode(19.5, scale: fontScale)
        let exprBoldFont = EditorialFonts.scaledCode(19.5, weight: .bold, scale: fontScale)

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
                        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                            _ = studio.selectedCandidateByHole.removeValue(forKey: hole.id)
                        }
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

            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .center, spacing: 0) {
                    if !hole.exprBefore.isEmpty {
                        Text(prepared.highlightedExprBefore)
                            .font(exprFont)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Text(holeText)
                        .font(exprBoldFont)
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
                        .contentTransition(.opacity)
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: holeText
                        )

                    if !hole.exprAfter.isEmpty {
                        Text(prepared.highlightedExprAfter)
                            .font(exprFont)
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
                    candidate != nil ? holeAccent.opacity(0.45) : palette.hairline,
                    lineWidth: candidate != nil ? 1.25 : 0.5
                )
        )
        .draggable(filledExpression)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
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
                                    candidate.isValid ? "类型匹配" : "再试试",
                                    tone: candidate.isValid ? .verified : .fault
                                )
                                .transition(.scale(scale: 0.88).combined(with: .opacity))
                            } else {
                                Text("验证")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(palette.accentTint, in: Capsule())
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
                    .accessibilityValue(isChosen ? (candidate.isValid ? "已验证通过" : "类型不匹配") : "未检验")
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
        let tint = candidate.isValid ? palette.jadeTint : palette.vermilionTint
        let allSolved = !allHoles.isEmpty && studio.solvedHoleIds.count >= allHoles.count

        return HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accent)
                .frame(width: 3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: candidate.isValid ? "checkmark.seal.fill" : "lightbulb.max.fill")
                        .font(EditorialFonts.scaled(16.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(accent)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce.byLayer, value: candidate.isValid)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)

                    Text(candidate.isValid ? "Hindley-Milner 类型统一成功" : "类型尚未统一 · 对照线索再试一次")
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(accent)

                    Spacer(minLength: 8)

                    if candidate.isValid {
                        EditorialBadge("+25 XP", tone: .verified, systemImage: "sparkles")
                    }
                }

                // Calm Brilliant Socratic Guiding Cue shown BEFORE GHC 9.10 error on wrong candidate
                if !candidate.isValid {
                    HStack(alignment: .top, spacing: 0) {
                        Rectangle()
                            .fill(palette.accent)
                            .frame(width: 2.5)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("苏格拉底引导")
                                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)

                            EditorialInlineText(
                                "先比对空洞所需的目标签名 `_ :: \(hole.inferredHoleType)`，再观察 `\(candidate.code)` 的参数个数与容器构造子是否匹配。",
                                font: EditorialFonts.scaledCaption(fontScale),
                                color: palette.ink,
                                codePointSize: 12.5,
                                lineSpacing: 4 * fontScale.scaleMultiplier
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(palette.folio.opacity(palette.isDark ? 0.72 : 0.90))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if candidate.isValid, let evalResult = candidate.evalResult, !evalResult.isEmpty {
                    HStack(spacing: 8) {
                        Text("求值结果")
                            .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.jade)
                        Text(evalResult)
                            .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .textSelection(.enabled)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if !candidate.isValid, let ghcError = candidate.ghcError, !ghcError.isEmpty {
                    Text(ghcError)
                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                        .foregroundStyle(palette.vermilion)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(3.5 * fontScale.scaleMultiplier)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                                Text(allSolved ? "全部 \(allHoles.count) 题已统一 · 重温下一题" : "下一道空洞")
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
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(tint)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
    }

    private func ghcHintDisclosurePanel(prepared: PreparedTypedHole) -> some View {
        let holeId = prepared.hole.id
        let isRevealedBinding = Binding<Bool>(
            get: { studio.showGhcHintByHole[holeId] ?? true },
            set: { studio.showGhcHintByHole[holeId] = $0 }
        )

        return EditorialFluidDisclosure(
            isExpanded: isRevealedBinding,
            showChevron: true,
            chevronTint: palette.mutedInk,
            headerPadding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            contentSpacing: 0,
            showDividerWhenExpanded: true,
            accessibilityExpandLabel: "展开 GHC 编译器提示",
            accessibilityCollapseLabel: "收起 GHC 编译器提示"
        ) {
            HStack(spacing: 8) {
                Image(systemName: "terminal")
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.codeAccent)
                    .accessibilityHidden(true)

                Text("GHC 9.10 编译器空洞诊断")
                    .font(
                        EditorialFonts.scaledCode(
                            12.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
            }
        } content: {
            Text(prepared.diagnosticText)
                .font(EditorialFonts.scaledCodeCaption(fontScale))
                .foregroundStyle(palette.codeInk)
                .multilineTextAlignment(.leading)
                .textSelection(.enabled)
                .lineSpacing(4 * fontScale.scaleMultiplier)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeWell)
        }
        .background(palette.codeHeader)
        .clipShape(RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.plateCornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    private func unificationDerivationSection(prepared: PreparedTypedHole) -> some View {
        let hole = prepared.hole
        let total = prepared.unificationSteps.count
        let revealedCount = min(studio.revealedStepsCountByHole[hole.id] ?? total, total)
        let badgeDiameter = max(24, ceil(24 * fontScale.scaleMultiplier))

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(
                title: "逐步类型统一推导（\(revealedCount)/\(total)）",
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

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(prepared.unificationSteps.prefix(revealedCount).enumerated()), id: \.element.id) { idx, item in
                    let step = item.step
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 4) {
                            Text("\(step.step)")
                                .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.accentForeground)
                                .frame(width: badgeDiameter, height: badgeDiameter)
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
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .center, spacing: 8) {
                                    EditorialBadge(step.source, tone: .accent)
                                    Text(item.highlightedConstraint)
                                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                        .fixedSize(horizontal: true, vertical: false)
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    EditorialBadge(step.source, tone: .accent)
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
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(4 * fontScale.scaleMultiplier)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.folio, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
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
                let baseLabelWidth: CGFloat = hasExtendedDescendants ? 58 : 36
                let lineageLabelWidth: CGFloat = ceil(baseLabelWidth * fontScale.scaleMultiplier)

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
                                                .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                                .foregroundStyle(clusterColor)
                                        }

                                        Text("·")
                                            .foregroundStyle(palette.mutedInk)
                                            .accessibilityHidden(true)

                                        Text(node.module)
                                            .font(EditorialFonts.scaledCodeCaption(fontScale))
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
                                        .font(EditorialFonts.scaledCode(28, weight: .bold, scale: fontScale))
                                        .foregroundStyle(palette.ink)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)

                                    Text(node.kindShort)
                                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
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
                                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                                        .foregroundStyle(palette.mutedInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                EditorialInlineText(
                                    node.intuition,
                                    font: EditorialFonts.scaledBody(fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 14,
                                    lineSpacing: 5 * fontScale.scaleMultiplier
                                )
                                .fixedSize(horizontal: false, vertical: true)
                            }

                            // 2. Interactive Wrapping Lineage Matrix (Tapping glides the live graph behind the sheet)
                            if !orderedAncestors.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
                                VStack(alignment: .leading, spacing: 10) {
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

                                        Text("轻点联动上方图谱")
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

                            // 3. Minimal Complete Definition & Core Class Definition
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
                                                .font(EditorialFonts.scaledCardTitle(fontScale))
                                                .foregroundStyle(palette.accent)

                                            HStack(spacing: 0) {
                                                Rectangle()
                                                    .fill(palette.accent.opacity(palette.isDark ? 0.65 : 0.50))
                                                    .frame(width: 2.5)
                                                    .accessibilityHidden(true)

                                                Text(HaskellSyntaxHighlighter.highlight(law.equation, onDarkWell: palette.isDark))
                                                    .font(EditorialFonts.scaledCodeInline(fontScale))
                                                    .lineSpacing(4 * fontScale.scaleMultiplier)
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
                                                font: EditorialFonts.scaledCaption(fontScale),
                                                color: palette.secondaryInk,
                                                codePointSize: 13,
                                                lineSpacing: 4.5 * fontScale.scaleMultiplier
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
                                                .font(EditorialFonts.scaledCode(14, weight: .semibold, scale: fontScale))
                                                .foregroundStyle(palette.ink)
                                                .fixedSize(horizontal: false, vertical: true)

                                            EditorialInlineText(
                                                inst.behavior,
                                                font: EditorialFonts.scaledCaption(fontScale),
                                                color: palette.secondaryInk,
                                                codePointSize: 13,
                                                lineSpacing: 4.5 * fontScale.scaleMultiplier
                                            )
                                            .fixedSize(horizontal: false, vertical: true)

                                            if let example = inst.example, !example.isEmpty {
                                                Text(HaskellSyntaxHighlighter.highlight(example, onDarkWell: palette.isDark))
                                                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                                                    .lineSpacing(4 * fontScale.scaleMultiplier)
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

                Text(HaskellSyntaxHighlighter.highlight(code, onDarkWell: palette.isDark))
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

// MARK: - Infinite World-Space Architectural Drafting Dot Grid (Apple Freeform / Figma Grade)

/// Lightweight single-Canvas infinite world-space drafting dot grid aligned 1:1 with the
/// `.topLeading` graph camera transform (`screen = world * scale + offset`).
/// Conforms to `Animatable` so the dot grid glides in sub-pixel lockstep during momentum deceleration,
/// `focusNode`, `fitToScreen`, and `+`/`-` zoom transitions. Zero concentric circles or rings.
private struct TypeclassDraftingGridCanvas: View, Animatable {
    var scale: CGFloat
    var offsetX: CGFloat
    var offsetY: CGFloat
    let palette: EditorialPalette

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(scale, AnimatablePair(offsetX, offsetY)) }
        set {
            scale = newValue.first
            offsetX = newValue.second.first
            offsetY = newValue.second.second
        }
    }

    private static let minorWorldStep: CGFloat = 32.0
    private static let majorMultiplier: Int = 4

    var body: some View {
        Canvas { context, size in
            guard size.width > 1, size.height > 1, scale > 0.05 else { return }

            let screenMinor = Self.minorWorldStep * scale
            let majorWorldStep = Self.minorWorldStep * CGFloat(Self.majorMultiplier)

            // Smoothly fade minor dots when zoomed far out so the grid never aliases or pops
            let minorFade = Double(min(max((screenMinor - 11.0) / 9.0, 0.0), 1.0))

            let baseMinorAlpha: Double = palette.isHighContrast
                ? (palette.isDark ? 0.22 : 0.18)
                : (palette.isDark ? 0.13 : 0.105)
            let baseMajorAlpha: Double = palette.isHighContrast
                ? (palette.isDark ? 0.34 : 0.28)
                : (palette.isDark ? 0.22 : 0.18)

            let minorRadius: CGFloat = 0.9
            let majorRadius: CGFloat = 1.35

            if minorFade > 0.01 {
                let startCol = Int(floor((-offsetX / scale) / Self.minorWorldStep)) - 1
                let endCol = Int(ceil(((size.width - offsetX) / scale) / Self.minorWorldStep)) + 1
                let startRow = Int(floor((-offsetY / scale) / Self.minorWorldStep)) - 1
                let endRow = Int(ceil(((size.height - offsetY) / scale) / Self.minorWorldStep)) + 1

                var minorPath = Path()
                var majorPath = Path()
                let minorDiameter = minorRadius * 2
                let majorDiameter = majorRadius * 2

                for col in startCol...endCol {
                    let sx = CGFloat(col) * screenMinor + offsetX
                    guard sx >= -4 && sx <= size.width + 4 else { continue }
                    let isMajorCol = col.isMultiple(of: Self.majorMultiplier)

                    for row in startRow...endRow {
                        let sy = CGFloat(row) * screenMinor + offsetY
                        guard sy >= -4 && sy <= size.height + 4 else { continue }

                        if isMajorCol && row.isMultiple(of: Self.majorMultiplier) {
                            majorPath.addEllipse(in: CGRect(
                                x: sx - majorRadius,
                                y: sy - majorRadius,
                                width: majorDiameter,
                                height: majorDiameter
                            ))
                        } else {
                            minorPath.addEllipse(in: CGRect(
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
                let startCol = Int(floor((-offsetX / scale) / majorWorldStep)) - 1
                let endCol = Int(ceil(((size.width - offsetX) / scale) / majorWorldStep)) + 1
                let startRow = Int(floor((-offsetY / scale) / majorWorldStep)) - 1
                let endRow = Int(ceil(((size.height - offsetY) / scale) / majorWorldStep)) + 1

                var majorPath = Path()
                let majorDiameter = majorRadius * 2

                for col in startCol...endCol {
                    let sx = CGFloat(col) * screenMajor + offsetX
                    guard sx >= -4 && sx <= size.width + 4 else { continue }
                    for row in startRow...endRow {
                        let sy = CGFloat(row) * screenMajor + offsetY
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
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Isolated 120fps Apple Freeform / Maps-Grade Graph Stage (`TypeclassGraphStageView`)

private struct TypeclassGraphStageView: View {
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
    let isStageActive: Bool
    let cameraHUD: TypeclassCameraHUDState
    @Binding var cameraRequest: GraphCameraRequest?
    let onTapNode: (String) -> Void

    // Single source of truth for world -> viewport `.topLeading` transform:
    //   viewportPoint = worldPoint * scale + offset
    @State private var scale: CGFloat = 0.85
    @State private var offset: CGSize = .zero
    @State private var lastViewportSize: CGSize = .zero
    @State private var hasFittedInitial: Bool = false
    @State private var userHasManuallyTransformed: Bool = false

    // Active continuous gesture tracking (plain @State — ZERO @GestureState snap-back glitches!)
    @State private var isDragging: Bool = false
    @State private var dragStartOffset: CGSize = .zero
    @State private var dragStartTranslation: CGSize = .zero
    @State private var currentDragTranslation: CGSize = .zero

    @State private var isPinching: Bool = false
    @State private var pinchStartScale: CGFloat = 1.0
    @State private var pinchStartOffset: CGSize = .zero
    @State private var pinchStartDragTranslation: CGSize = .zero
    @State private var accumulatedPinchPan: CGSize = .zero
    @State private var currentPinchMagnification: CGFloat = 1.0
    @State private var currentPinchAnchorUnit: UnitPoint = .center

    // Suppresses stray node Button fire right as finger lifts from a pan started on top of a node card
    @State private var lastGestureEndTimestamp: TimeInterval = 0

    private let minZoomLimit: CGFloat = 0.35
    private let maxZoomLimit: CGFloat = 2.25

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
        let pct = Int((targetScale * 100).rounded())
        if cameraHUD.zoomPercent != pct {
            cameraHUD.zoomPercent = pct
        }
    }

    var body: some View {
        GeometryReader { geo in
            let viewport = geo.size
            let minZ = minZoom(for: viewport)
            // Frame 0 uses computed dock-aware fit immediately so there is ZERO initial jump
            let effectiveScale = hasFittedInitial ? scale : computeFitScale(for: viewport)
            let effectiveOffset = hasFittedInitial ? offset : fitOffset(for: viewport, scale: effectiveScale)

            let dragGesture = DragGesture(minimumDistance: 5, coordinateSpace: .local)
                .onChanged { value in
                    ensureInitialized(for: viewport)
                    userHasManuallyTransformed = true
                    currentDragTranslation = value.translation

                    if !isDragging {
                        isDragging = true
                        dragStartOffset = offset
                        dragStartTranslation = .zero
                        if isPinching {
                            pinchStartDragTranslation = value.translation
                        }
                    }

                    setImmediate {
                        if isPinching {
                            applyPinchTransform(
                                magnification: currentPinchMagnification,
                                startAnchor: currentPinchAnchorUnit,
                                viewport: viewport,
                                minZ: minZ
                            )
                        } else {
                            let dx = value.translation.width - dragStartTranslation.width
                            let dy = value.translation.height - dragStartTranslation.height
                            let candidate = CGSize(
                                width: dragStartOffset.width + dx,
                                height: dragStartOffset.height + dy
                            )
                            offset = rubberBandedOffset(candidate, scale: scale, viewport: viewport)
                        }
                    }
                }
                .onEnded { value in
                    lastGestureEndTimestamp = CACurrentMediaTime()
                    let wasPinching = isPinching
                    isDragging = false

                    if wasPinching {
                        let panDx = value.translation.width - pinchStartDragTranslation.width
                        let panDy = value.translation.height - pinchStartDragTranslation.height
                        accumulatedPinchPan = CGSize(
                            width: accumulatedPinchPan.width + panDx,
                            height: accumulatedPinchPan.height + panDy
                        )
                        pinchStartDragTranslation = .zero
                        currentDragTranslation = .zero
                        dragStartTranslation = .zero
                        return
                    }

                    let dx = value.translation.width - dragStartTranslation.width
                    let dy = value.translation.height - dragStartTranslation.height
                    let releaseRaw = CGSize(
                        width: dragStartOffset.width + dx,
                        height: dragStartOffset.height + dy
                    )
                    let releaseOffset = rubberBandedOffset(releaseRaw, scale: scale, viewport: viewport)
                    currentDragTranslation = .zero
                    dragStartTranslation = .zero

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
                    userHasManuallyTransformed = true
                    currentPinchMagnification = value.magnification
                    currentPinchAnchorUnit = value.startAnchor

                    if !isPinching {
                        isPinching = true
                        pinchStartScale = scale
                        pinchStartOffset = offset
                        accumulatedPinchPan = .zero
                        pinchStartDragTranslation = isDragging ? currentDragTranslation : .zero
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
                    lastGestureEndTimestamp = CACurrentMediaTime()
                    let baseScale = pinchStartScale
                    let baseOffset = pinchStartOffset
                    let finalScale = min(max(baseScale * value.magnification, minZ), maxZoomLimit)
                    let scaleRatio = finalScale / max(baseScale, 0.001)
                    let anchor = CGPoint(
                        x: value.startAnchor.x * viewport.width,
                        y: value.startAnchor.y * viewport.height
                    )
                    let activePanDx = isDragging ? (currentDragTranslation.width - pinchStartDragTranslation.width) : 0
                    let activePanDy = isDragging ? (currentDragTranslation.height - pinchStartDragTranslation.height) : 0
                    let totalPanX = accumulatedPinchPan.width + activePanDx
                    let totalPanY = accumulatedPinchPan.height + activePanDy

                    let rawEndOffset = CGSize(
                        width: anchor.x - (anchor.x - baseOffset.width) * scaleRatio + totalPanX,
                        height: anchor.y - (anchor.y - baseOffset.height) * scaleRatio + totalPanY
                    )
                    let settledOffset = clampedOffset(rawEndOffset, scale: finalScale, viewport: viewport)

                    isPinching = false
                    currentPinchMagnification = 1.0
                    accumulatedPinchPan = .zero
                    pinchStartDragTranslation = .zero

                    if isDragging {
                        // One finger stayed down after pinch: seamlessly re-anchor drag with ZERO jump
                        setImmediate {
                            scale = finalScale
                            offset = rawEndOffset
                            dragStartOffset = rawEndOffset
                            dragStartTranslation = currentDragTranslation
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
                // Layer 0: Clean matte tactile architectural canvas (ZERO circular rings / bullseyes)
                StudioCanvasBackdrop()
                    .frame(width: viewport.width, height: viewport.height)

                // Layer 1: World-space infinite architectural drafting dot grid (Animatable 1:1 lockstep with graph)
                TypeclassDraftingGridCanvas(
                    scale: effectiveScale,
                    offsetX: effectiveOffset.width,
                    offsetY: effectiveOffset.height,
                    palette: palette
                )
                .frame(width: viewport.width, height: viewport.height)

                // Layer 2: Background double-tap target behind nodes (fits panorama cleanly)
                Color.clear
                    .frame(width: viewport.width, height: viewport.height)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        guard !isDragging, !isPinching,
                              (CACurrentMediaTime() - lastGestureEndTimestamp) > 0.14 else {
                            return
                        }
                        userHasManuallyTransformed = false
                        fitToViewport(viewport, animated: true)
                    }

                // Layer 3: Single composited graph world — scaleEffect(.topLeading) FIRST, offset SECOND
                ZStack(alignment: .topLeading) {
                    TypeclassGraphEdgesCanvas(
                        layout: layout,
                        selectedNodeId: selectedNodeId,
                        ancestors: ancestors,
                        descendants: descendants,
                        companions: companions,
                        showConceptualEdges: showConceptualEdges,
                        showMutedLabels: effectiveScale >= 0.90,
                        palette: palette
                    )
                    .equatable()
                    .frame(width: layout.canvasSize.width, height: layout.canvasSize.height)
                    .allowsHitTesting(false)

                    ForEach(layout.nodes) { item in
                        let role = nodeRole(for: item.node.id)
                        TypeclassGraphNodeCard(
                            item: item,
                            role: role,
                            hasSelection: selectedNodeId != nil,
                            fontScale: fontScale,
                            palette: palette,
                            reduceMotion: reduceMotion,
                            onTap: {
                                handleNodeCardTap(item.node.id)
                            }
                        )
                        .equatable()
                        .position(item.center)
                    }
                }
                .frame(width: layout.canvasSize.width, height: layout.canvasSize.height, alignment: .topLeading)
                .scaleEffect(effectiveScale, anchor: .topLeading)
                .offset(x: effectiveOffset.width, y: effectiveOffset.height)
            }
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(dragGesture)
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
                    fitToViewport(newSize, animated: isStageActive)
                } else if oldSize.width > 40 && oldSize.height > 40 {
                    // Keep the world point at viewport center anchored across sidebar/split resizes
                    let oldCenterWorldX = (oldSize.width * 0.5 - offset.width) / max(scale, 0.001)
                    let oldCenterWorldY = (oldSize.height * 0.5 - offset.height) / max(scale, 0.001)
                    let preserved = CGSize(
                        width: newSize.width * 0.5 - oldCenterWorldX * scale,
                        height: newSize.height * 0.5 - oldCenterWorldY * scale
                    )
                    offset = clampedOffset(preserved, scale: scale, viewport: newSize)
                }
            }
            .onChange(of: cameraRequest) { _, request in
                guard let request else { return }
                handleCameraRequest(request, viewport: viewport)
                cameraRequest = nil
            }
        }
    }

    private func applyPinchTransform(
        magnification: CGFloat,
        startAnchor: UnitPoint,
        viewport: CGSize,
        minZ: CGFloat
    ) {
        let baseScale = pinchStartScale
        let baseOffset = pinchStartOffset
        let clampedScale = min(max(baseScale * magnification, minZ), maxZoomLimit)
        let scaleRatio = clampedScale / max(baseScale, 0.001)
        let anchor = CGPoint(
            x: startAnchor.x * viewport.width,
            y: startAnchor.y * viewport.height
        )
        let activePanDx = isDragging ? (currentDragTranslation.width - pinchStartDragTranslation.width) : 0
        let activePanDy = isDragging ? (currentDragTranslation.height - pinchStartDragTranslation.height) : 0
        let adjustedOffset = CGSize(
            width: anchor.x - (anchor.x - baseOffset.width) * scaleRatio + accumulatedPinchPan.width + activePanDx,
            height: anchor.y - (anchor.y - baseOffset.height) * scaleRatio + accumulatedPinchPan.height + activePanDy
        )
        scale = clampedScale
        offset = adjustedOffset
        updateZoomHUD(for: clampedScale)
    }

    private func handleNodeCardTap(_ nodeId: String) {
        guard !isDragging, !isPinching,
              (CACurrentMediaTime() - lastGestureEndTimestamp) > 0.14 else {
            return
        }
        onTapNode(nodeId)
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
            userHasManuallyTransformed = false
            fitToViewport(viewport, animated: true)

        case .zoomBy(let delta):
            userHasManuallyTransformed = true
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
            userHasManuallyTransformed = true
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

// MARK: - Single-Pass Architectural Canvas for Cluster Zones, Edges & Luminous Lineage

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

            // Architectural drafting zone plate letting the world-space dot grid breathe delicately underneath
            let veilOpacity: Double = palette.isDark
                ? (isActiveCluster ? 0.56 : 0.40)
                : (isActiveCluster ? 0.72 : 0.56)
            let strokeOpacity: Double = palette.isHighContrast
                ? 0.52
                : (isActiveCluster ? (palette.isDark ? 0.44 : 0.32) : (palette.isDark ? 0.20 : 0.16))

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

            // Soft luminous under-beam (pure Canvas stroke — zero blur cost)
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

// MARK: - Lightweight Matte Sculptural Graph Node Pill (Zero Shadows, Zero Blurs, Zero Glare)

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
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onTap: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item.id == rhs.item.id
            && lhs.item.rect == rhs.item.rect
            && lhs.role == rhs.role
            && lhs.hasSelection == rhs.hasSelection
            && lhs.fontScale == rhs.fontScale
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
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
            return palette.elevatedSurface.opacity(isRecessed ? (palette.isDark ? 0.78 : 0.96) : 1.0)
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

    private var nodeTitleSize: CGFloat {
        switch fontScale {
        case .compact: return 13.0
        case .standard: return 14.0
        case .large: return 15.0
        }
    }

    private var nodeKindSize: CGFloat {
        switch fontScale {
        case .compact: return 9.5
        case .standard: return 10.0
        case .large: return 11.0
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
                            .font(.system(size: nodeTitleSize, weight: role == .selected ? .bold : .semibold, design: .monospaced))
                            .foregroundStyle(titleColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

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
                        .font(.system(size: nodeKindSize, weight: .regular, design: .monospaced))
                        .foregroundStyle(subtitleColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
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
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        role == .selected
                            ? (palette.isDark ? Color.white.opacity(0.28) : clusterAccent)
                            : borderColor,
                        lineWidth: role == .selected ? 1.75 : (isHighlighted ? 1.25 : 0.75)
                    )
            )
            .overlay {
                if role == .selected {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(clusterAccent.opacity(palette.isDark ? 0.44 : 0.32), lineWidth: 2.25)
                        .padding(-4.5)
                        .transition(.opacity)
                }
            }
            .scaleEffect(reduceMotion ? 1.0 : (role == .selected ? 1.045 : 1.0))
            .opacity(isRecessed ? (palette.isDark ? 0.78 : 0.94) : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: role
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(ConstellationTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.86))
        .hoverEffect(.lift)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.node.id)，种类 \(item.node.kind)")
        .accessibilityHint("轻点选中并高亮超类与子类关系链，双击打开定律与定义详情")
        .accessibilityAddTraits(role == .selected ? [.isButton, .isSelected] : [.isButton])
    }
}
