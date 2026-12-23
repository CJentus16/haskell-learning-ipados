import Observation
import SwiftUI
import UIKit

// MARK: - Cross-Column Typeclass Studio State (Scoped to Typeclass Module)

@MainActor
@Observable
final class TypeclassStudioCoordinator {
    static let shared = TypeclassStudioCoordinator()

    // Graph filter & camera focus coordination between Sidebar and Detail
    var selectedClusterFilter: String = "ALL"
    var focusRequestToken: Int = 0
    var focusRequestNodeId: String? = nil
    var focusRequestForceCenter: Bool = false

    /// Direct imperative focus channel registered by the mounted `TypeclassGraphStageHost`.
    /// Bypasses `focusRequestToken` observation churn on the 99% common path where the graph
    /// is already mounted and the tapped node lives inside the active cluster filter.
    @ObservationIgnored var directFocusHandler: ((_ nodeId: String, _ forceCenter: Bool) -> Void)? = nil
    @ObservationIgnored var directFocusOwnerId: UUID? = nil

    #if DEBUG
    @ObservationIgnored var debugRunPanZoomSweep: ((_ completion: @escaping @MainActor () -> Void) -> Void)? = nil
    @ObservationIgnored weak var debugTypedHolesScrollView: UIScrollView? = nil
    #endif

    // Typed Holes ephemeral UI session state (candidate selections & solved state persist in `AppStateStore`)
    var revealedStepsCountByHole: [String: Int] = [:]
    var showGhcHintByHole: [String: Bool] = [:]
    var wrongShakeTriggerByKey: [String: Int] = [:]

    private init() {}

    func registerDirectFocusHandler(
        ownerId: UUID,
        handler: @escaping (_ nodeId: String, _ forceCenter: Bool) -> Void
    ) {
        directFocusOwnerId = ownerId
        directFocusHandler = handler
    }

    func unregisterDirectFocusHandler(ownerId: UUID) {
        if directFocusOwnerId == ownerId {
            directFocusOwnerId = nil
            directFocusHandler = nil
        }
    }

    func requestFocus(
        on nodeId: String,
        in repository: CurriculumRepository,
        forceCenter: Bool = false
    ) {
        let needsFilterReset: Bool = {
            guard selectedClusterFilter != "ALL",
                  let node = repository.typeclassNode(id: nodeId) else {
                return false
            }
            return node.cluster != selectedClusterFilter
        }()

        if needsFilterReset {
            focusRequestNodeId = nodeId
            focusRequestForceCenter = forceCenter
            focusRequestToken += 1
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                selectedClusterFilter = "ALL"
            }
            return
        }

        if let directFocusHandler {
            directFocusHandler(nodeId, forceCenter)
        } else {
            focusRequestNodeId = nodeId
            focusRequestForceCenter = forceCenter
            focusRequestToken += 1
        }
    }
}

// MARK: - O(1) Precomputed Sidebar Adjacency & Per-Row Isolated Selection Store

enum TypeclassRowRelation: Int, Equatable {
    case none = 0
    case ancestor = 1
    case descendant = 2
    case companion = 3

    var label: String? {
        switch self {
        case .none: return nil
        case .ancestor: return "超类"
        case .descendant: return "子类"
        case .companion: return "关联"
        }
    }
}

/// Narrowly-scoped per-row observable state so tapping a Typeclass node in the sidebar
/// ONLY invalidates the handful of rows whose `(isSelected, relation)` actually changed,
/// leaving unrelated rows at strictly 0 SwiftUI body evaluations.
@MainActor
@Observable
final class TypeclassSidebarRowState {
    var isSelected: Bool
    var relation: TypeclassRowRelation
    /// Retains the most recent non-empty lineage label (`超类` / `子类` / `关联`) so the pill
    /// never flashes a placeholder label while smoothly scaling/fading out.
    var lastRelationLabel: String
    /// One-shot selection pulse counter incremented only on animated user selection / re-focus.
    var selectionPulseToken: Int

    init(
        isSelected: Bool = false,
        relation: TypeclassRowRelation = .none,
        selectionPulseToken: Int = 0
    ) {
        self.isSelected = isSelected
        self.relation = relation
        self.lastRelationLabel = relation.label ?? "超类"
        self.selectionPulseToken = selectionPulseToken
    }
}

/// Narrowly-scoped per-row observable state for Typed Holes sidebar rows:
/// tapping Hole B while Hole A was selected invalidates ONLY 2 rows out of 20 (90% reduction).
@MainActor
@Observable
final class TypedHoleSidebarRowState {
    var isSelected: Bool
    var isSolved: Bool
    /// One-shot selection halo counter incremented only on animated user selection.
    var selectionPulseToken: Int

    init(isSelected: Bool = false, isSolved: Bool = false, selectionPulseToken: Int = 0) {
        self.isSelected = isSelected
        self.isSolved = isSolved
        self.selectionPulseToken = selectionPulseToken
    }
}

/// Non-observable sidebar selection coordinator backed by O(1) precomputed static adjacency tables.
/// Never triggers `TypeclassSidebarView.body` invalidation; pushes minimal delta updates strictly
/// to the individual affected `TypeclassSidebarRowState` / `TypedHoleSidebarRowState` leaf boxes.
@MainActor
final class TypeclassSidebarSelectionStore {
    struct AdjacencySets {
        let ancestors: Set<String>
        let descendants: Set<String>
        let companions: Set<String>
    }

    private var cachedNodeCount: Int = -1
    private var cachedEdgeCount: Int = -1
    private var adjacencyById: [String: AdjacencySets] = [:]

    private var graphRowStates: [String: TypeclassSidebarRowState] = [:]
    private var holeRowStates: [String: TypedHoleSidebarRowState] = [:]

    private var currentSelectedNodeId: String? = nil
    private var activeAffectedNodeIds: Set<String> = []

    private var currentSelectedHoleId: String? = nil
    private var currentSolvedHoleIds: Set<String> = []

    func prepareAdjacencyIfNeeded(
        dataset: TypeclassGraphDataset,
        repository: CurriculumRepository
    ) {
        guard cachedNodeCount != dataset.nodes.count || cachedEdgeCount != dataset.edges.count else {
            return
        }
        cachedNodeCount = dataset.nodes.count
        cachedEdgeCount = dataset.edges.count
        currentSelectedNodeId = nil
        activeAffectedNodeIds.removeAll(keepingCapacity: true)

        var table: [String: AdjacencySets] = [:]
        table.reserveCapacity(dataset.nodes.count)
        for node in dataset.nodes {
            table[node.id] = AdjacencySets(
                ancestors: repository.typeclassAncestors(for: node.id),
                descendants: repository.typeclassDescendants(for: node.id),
                companions: repository.typeclassCompanions(for: node.id)
            )
            if graphRowStates[node.id] == nil {
                graphRowStates[node.id] = TypeclassSidebarRowState()
            }
        }
        adjacencyById = table

        for hole in dataset.typedHoles where holeRowStates[hole.id] == nil {
            holeRowStates[hole.id] = TypedHoleSidebarRowState()
        }
    }

    func graphRowState(for nodeId: String) -> TypeclassSidebarRowState {
        if let existing = graphRowStates[nodeId] {
            return existing
        }
        let isSelected = (currentSelectedNodeId == nodeId)
        let relation = computeRelation(for: nodeId, relativeTo: currentSelectedNodeId)
        let created = TypeclassSidebarRowState(isSelected: isSelected, relation: relation)
        graphRowStates[nodeId] = created
        return created
    }

    func holeRowState(for holeId: String) -> TypedHoleSidebarRowState {
        if let existing = holeRowStates[holeId] {
            return existing
        }
        let created = TypedHoleSidebarRowState(
            isSelected: currentSelectedHoleId == holeId,
            isSolved: currentSolvedHoleIds.contains(holeId)
        )
        holeRowStates[holeId] = created
        return created
    }

    private func computeRelation(for nodeId: String, relativeTo selectedId: String?) -> TypeclassRowRelation {
        guard let selectedId, nodeId != selectedId, let sets = adjacencyById[selectedId] else {
            return .none
        }
        if sets.ancestors.contains(nodeId) { return .ancestor }
        if sets.descendants.contains(nodeId) { return .descendant }
        if sets.companions.contains(nodeId) { return .companion }
        return .none
    }

    private func performRowUpdate(animated: Bool, _ updates: () -> Void) {
        var transaction = Transaction()
        if animated {
            transaction.disablesAnimations = false
            transaction.animation = TypeclassSidebarMotion.selectionSpring
        } else {
            transaction.disablesAnimations = true
        }
        withTransaction(transaction, updates)
    }

    func syncGraphSelection(
        to newSelectedId: String?,
        animated: Bool = false,
        pulseIfAlreadySelected: Bool = false
    ) {
        if newSelectedId == currentSelectedNodeId && !(newSelectedId != nil && activeAffectedNodeIds.isEmpty) {
            if pulseIfAlreadySelected, animated, let id = newSelectedId, let box = graphRowStates[id] {
                box.selectionPulseToken &+= 1
            }
            return
        }

        var nextAffected: Set<String> = []
        if let newSelectedId {
            nextAffected.insert(newSelectedId)
            if let sets = adjacencyById[newSelectedId] {
                nextAffected.formUnion(sets.ancestors)
                nextAffected.formUnion(sets.descendants)
                nextAffected.formUnion(sets.companions)
            }
        }

        let deltaIds = activeAffectedNodeIds.union(nextAffected)
        performRowUpdate(animated: animated) {
            for id in deltaIds {
                guard let box = graphRowStates[id] else { continue }
                let wasSelected = box.isSelected
                let nextSelected = (id == newSelectedId)
                let nextRelation = computeRelation(for: id, relativeTo: newSelectedId)
                if let label = nextRelation.label, box.lastRelationLabel != label {
                    box.lastRelationLabel = label
                }
                if box.isSelected != nextSelected {
                    box.isSelected = nextSelected
                }
                if box.relation != nextRelation {
                    box.relation = nextRelation
                }
                if animated && nextSelected && !wasSelected {
                    box.selectionPulseToken &+= 1
                }
            }
        }

        currentSelectedNodeId = newSelectedId
        activeAffectedNodeIds = nextAffected
    }

    func syncHoleSelection(
        to newSelectedId: String?,
        solvedIds: Set<String>,
        animated: Bool = false
    ) {
        let selectionChanged = (newSelectedId != currentSelectedHoleId)
        let solvedDelta = currentSolvedHoleIds.symmetricDifference(solvedIds)
        guard selectionChanged || !solvedDelta.isEmpty else { return }

        performRowUpdate(animated: animated) {
            if selectionChanged {
                if let oldId = currentSelectedHoleId, let oldBox = holeRowStates[oldId], oldBox.isSelected {
                    oldBox.isSelected = false
                }
                if let newId = newSelectedId, let newBox = holeRowStates[newId] {
                    if !newBox.isSelected {
                        newBox.isSelected = true
                    }
                    if animated {
                        newBox.selectionPulseToken &+= 1
                    }
                }
            }
            for changedHoleId in solvedDelta {
                if let box = holeRowStates[changedHoleId] {
                    let solvedNow = solvedIds.contains(changedHoleId)
                    if box.isSolved != solvedNow {
                        box.isSolved = solvedNow
                    }
                }
            }
        }

        currentSelectedHoleId = newSelectedId
        currentSolvedHoleIds = solvedIds
    }
}

/// Narrowly-scoped observable telemetry so live 120fps pinch zoom percentages update ONLY the
/// single `TypeclassZoomPercentReadout` leaf text without re-evaluating `TypeclassDetailView`.
@MainActor
@Observable
final class TypeclassCameraHUDState {
    var zoomPercent: Int = 100
}

/// Non-observable cluster-filter switch controller for `TypeclassSidebarView`:
/// yields one main-actor turn so Frame 0 belongs 100% to the 120fps liquid chip glide
/// and O(1) non-animated sidebar swap, while cancelling superseded rapid taps.
@MainActor
final class TypeclassSwitchController {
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
/// Animates ONLY its own outer `.opacity` and optional `.scaleEffect` / `.offset` layers in an isolated
/// transaction so child `List`s, `ScrollView`s, and `Canvas` layers receive ZERO
/// layout-diff animation churn even when `store.typeclassSubmode` mutates inside a non-animated transaction.
struct TypeclassCrossfadeLayer<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isActive: Bool
    let duration: Double
    let inactiveScale: CGFloat
    let inactiveOffsetY: CGFloat
    let useSpringSettle: Bool
    let disableWhenInactive: Bool
    let animateInitialAppear: Bool
    private let content: Content

    @State private var animatedActive: Bool

    init(
        isActive: Bool,
        duration: Double = 0.16,
        inactiveScale: CGFloat = 0.992,
        inactiveOffsetY: CGFloat = 0,
        useSpringSettle: Bool = false,
        disableWhenInactive: Bool = false,
        animateInitialAppear: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.isActive = isActive
        self.duration = duration
        self.inactiveScale = inactiveScale
        self.inactiveOffsetY = inactiveOffsetY
        self.useSpringSettle = useSpringSettle
        self.disableWhenInactive = disableWhenInactive
        self.animateInitialAppear = animateInitialAppear
        self.content = content()
        self._animatedActive = State(initialValue: animateInitialAppear ? false : isActive)
    }

    private var transitionAnimation: Animation {
        useSpringSettle ? TypeclassSidebarMotion.filterSettleSpring : .easeOut(duration: duration)
    }

    var body: some View {
        content
            .scaleEffect(reduceMotion || inactiveScale == 1.0 ? 1.0 : (animatedActive ? 1.0 : inactiveScale))
            .offset(y: reduceMotion || inactiveOffsetY == 0 ? 0 : (animatedActive ? 0 : inactiveOffsetY))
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
                    withAnimation(transitionAnimation) {
                        animatedActive = true
                    }
                }
            }
            .onChange(of: isActive) { _, next in
                guard animatedActive != next else { return }
                if reduceMotion {
                    animatedActive = next
                } else {
                    withAnimation(transitionAnimation) {
                        animatedActive = next
                    }
                }
            }
    }
}

struct IndexedTypeclassSidebarNode: Identifiable {
    let node: TypeclassNode
    let searchText: String

    var id: String { node.id }
}

struct TypeclassSidebarGroup: Identifiable {
    let cluster: TypeclassCluster
    let items: [IndexedTypeclassSidebarNode]

    var id: String { cluster.id }
}

struct IndexedTypedHoleSidebarItem: Identifiable {
    let holeId: String
    let indexText: String
    let displayTitle: String
    let fullTitle: String
    let compactSignature: String
    let searchText: String

    var id: String { holeId }
}

/// Single-identity modal destination so tapping related nodes inside the sheet
/// smoothly morphs monograph content without dismissing & re-presenting the sheet.
enum TypeclassSheetDestination: Identifiable {
    case specimen

    var id: String { "specimen" }
}

/// Architectural cluster short labels for Typeclassopedia sidebar filters.
/// Strictly monochrome — no competing rainbow cluster hues.
enum TypeclassClusterStyle {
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

// MARK: - Calibrated 120fps Sidebar Motion Tokens, Tactile Row Style & One-Shot Pulse Ring

enum TypeclassSidebarMotion {
    /// Crisp pure-GPU press-down / release spring for sidebar rows.
    static let pressSpring: Animation = .spring(response: 0.18, dampingFraction: 0.82)

    /// Fluid per-row selection highlight, leading rail bloom, lineage pill & checkmark spring.
    static let selectionSpring: Animation = .spring(response: 0.28, dampingFraction: 0.84)

    /// Subtle editorial settle spring for cluster filter swaps and sub-tab cross-glides.
    static let filterSettleSpring: Animation = .spring(response: 0.26, dampingFraction: 0.88)
}
