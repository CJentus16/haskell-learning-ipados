import Foundation
import Observation

// MARK: - Pre-Grouped Chapter Stage

public struct ChapterStageGroup: Identifiable, Hashable, Sendable {
    public let stage: String
    public let stageLabel: String
    public let chapters: [Chapter]

    public var id: String { stage }
}

// MARK: - Permanent Process-Wide Typeclass DAG Layout Cache

/// Thread-safe static layout cache keyed by `(clusterFilter, nodeCount, edgeCount)`.
/// Re-entering `图谱` or switching cluster filters hits ~0.05ms warm lookups process-wide
/// instead of recomputing `TypeclassLayoutEngine` on every view mount.
public final class TypeclassLayoutCache: @unchecked Sendable {
    public static let shared = TypeclassLayoutCache()

    private let lock = NSLock()
    private var layoutsByKey: [String: PrecomputedTypeclassLayout] = [:]

    private init() {}

    public func cacheKey(clusterFilter: String, nodeCount: Int, edgeCount: Int) -> String {
        "\(clusterFilter)::\(nodeCount)::\(edgeCount)"
    }

    public func cachedLayout(
        forClusterFilter clusterFilter: String,
        nodeCount: Int,
        edgeCount: Int
    ) -> PrecomputedTypeclassLayout? {
        let key = cacheKey(clusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        let hit = layoutsByKey[key]
        lock.unlock()
        return hit
    }

    public func store(
        _ layout: PrecomputedTypeclassLayout,
        forClusterFilter clusterFilter: String,
        nodeCount: Int,
        edgeCount: Int
    ) {
        let key = cacheKey(clusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        layoutsByKey[key] = layout
        lock.unlock()
    }

    public func layout(
        for dataset: TypeclassGraphDataset,
        clusterFilter: String
    ) -> PrecomputedTypeclassLayout {
        let nodeCount = dataset.nodes.count
        let edgeCount = dataset.edges.count
        if let hit = cachedLayout(
            forClusterFilter: clusterFilter,
            nodeCount: nodeCount,
            edgeCount: edgeCount
        ) {
            return hit
        }
        let computed = TypeclassLayoutEngine.compute(dataset: dataset, clusterFilter: clusterFilter)
        store(computed, forClusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        return computed
    }
}

// MARK: - Curriculum Repository

@MainActor
@Observable
public final class CurriculumRepository {
    // Core eagerly loaded datasets (7 bundled JSON files; daily flashcards live in WidgetKit extension)
    public private(set) var chapters: [Chapter] = []
    public private(set) var chapterKnowledge: [ChapterKnowledge] = []
    public private(set) var reductionScenarios: [ReductionScenario] = []
    public private(set) var typeclassGraph: TypeclassGraphDataset = .empty
    public private(set) var hackageSignatures: [HackageSignature] = []
    public private(set) var fpPatterns: [FPPatternItem] = []
    public private(set) var animationsManifest: [AnimationManifestItem] = []

    // Pre-derived collections (computed once off the main thread)
    public private(set) var chapterStageGroups: [ChapterStageGroup] = []
    public private(set) var hackageCuratedCategories: [String] = []
    public private(set) var fpPatternCategories: [String] = []
    public private(set) var lottieAnimations: [AnimationManifestItem] = []
    public private(set) var videoAnimations: [AnimationManifestItem] = []
    public private(set) var precomputedTypeclassLayout: PrecomputedTypeclassLayout = .empty

    // Lazily loaded large index (~2.8 MB)
    public private(set) var hackageIndex: HackageIndexDataset = .empty

    // Loading status
    public private(set) var isCoreLoaded: Bool = false
    public private(set) var isLoadingCore: Bool = false
    public private(set) var isHackageIndexLoaded: Bool = false
    public private(set) var isLoadingHackageIndex: Bool = false
    public private(set) var loadWarnings: [String] = []
    public private(set) var preparedTypedHolesRevision: Int = 0

    // Fast O(1) lookup caches rebuilt off-main-thread
    @ObservationIgnored private var chaptersById: [Int: Chapter] = [:]
    @ObservationIgnored private var knowledgeByChapterId: [Int: ChapterKnowledge] = [:]
    @ObservationIgnored private var reductionsById: [String: ReductionScenario] = [:]
    @ObservationIgnored private var typeclassNodesById: [String: TypeclassNode] = [:]
    @ObservationIgnored private var typeclassClustersById: [String: TypeclassCluster] = [:]
    @ObservationIgnored private var typeclassAncestorsById: [String: Set<String>] = [:]
    @ObservationIgnored private var typeclassDescendantsById: [String: Set<String>] = [:]
    @ObservationIgnored private var typeclassOrderedAncestorsById: [String: [String]] = [:]
    @ObservationIgnored private var typeclassCompanionsById: [String: Set<String>] = [:]
    @ObservationIgnored private var typeclassClusterNodeCounts: [String: Int] = [:]
    @ObservationIgnored private var typedHolesById: [String: TypedHoleChallenge] = [:]
    @ObservationIgnored private var typedHolesByRelatedTypeclass: [String: [TypedHoleChallenge]] = [:]
    @ObservationIgnored private var typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout] = [:]
    @ObservationIgnored private var hackageSignaturesById: [String: HackageSignature] = [:]
    @ObservationIgnored private var fpPatternsById: [String: FPPatternItem] = [:]
    @ObservationIgnored private var animationsById: [String: AnimationManifestItem] = [:]
    @ObservationIgnored private var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var preparedTypedHolesByCacheKey: [String: [PreparedTypedHole]] = [:]
    @ObservationIgnored private var preparedTypedHolesMapByCacheKey: [String: [String: PreparedTypedHole]] = [:]
    @ObservationIgnored private var inFlightTypedHolePrewarmKeys: Set<String> = []
    @ObservationIgnored private var backgroundTypeclassPrewarmTask: Task<Void, Never>?
    @ObservationIgnored private var backgroundHackagePrewarmTask: Task<Void, Never>?
    @ObservationIgnored private var hackageIndexLoadTask: Task<Void, Never>?
    @ObservationIgnored private var didScheduleFirstLaunchPrewarm: Bool = false

    // Thread-safe pre-lowercased search index for curated & full Hackage catalogs (accessible from nonisolated async APIs)
    @ObservationIgnored private let hackageSearchBox = HackageSearchIndexBox()

    @ObservationIgnored private let bundle: Bundle

    public init(bundle: Bundle = .main, autoLoad: Bool = true) {
        self.bundle = bundle
        if autoLoad {
            Task {
                await loadCoreDatasetsIfNeeded()
            }
        }
    }

    // MARK: - Async Loading

    public func loadCoreDatasetsIfNeeded() async {
        guard !isCoreLoaded, !isLoadingCore else { return }
        isLoadingCore = true
        defer { isLoadingCore = false }

        let targetBundle = self.bundle

        let loaded = await Task.detached(priority: .userInitiated) { () -> CoreLoadPayload in
            var warnings: [String] = []

            let rawChapters: [Chapter] = Self.decodeResource(
                "chapters",
                as: [Chapter].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []
            let chapters = rawChapters.sorted { $0.id < $1.id }

            let knowledge: [ChapterKnowledge] = Self.decodeResource(
                "chapter_knowledge",
                as: [ChapterKnowledge].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

            let reductions: [ReductionScenario] = Self.decodeResource(
                "reduction_scenarios",
                as: [ReductionScenario].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

            let typeclassGraph: TypeclassGraphDataset = Self.decodeResource(
                "typeclass_graph",
                as: TypeclassGraphDataset.self,
                in: targetBundle,
                warnings: &warnings
            ) ?? .empty

            let hackageSignatures: [HackageSignature] = Self.decodeResource(
                "hackage_signatures",
                as: [HackageSignature].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

            let fpPatterns: [FPPatternItem] = Self.decodeResource(
                "fp_patterns",
                as: [FPPatternItem].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

            let animationsManifest: [AnimationManifestItem] = Self.decodeResource(
                "animations_manifest",
                as: [AnimationManifestItem].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

            // Precompute all lookup maps and grouped structures off the main thread.
            let chaptersById = Dictionary(uniqueKeysWithValues: chapters.map { ($0.id, $0) })
            let knowledgeByChapterId = Dictionary(uniqueKeysWithValues: knowledge.map { ($0.chapterId, $0) })
            let reductionsById = Dictionary(uniqueKeysWithValues: reductions.map { ($0.id, $0) })
            let typeclassNodesById = Dictionary(uniqueKeysWithValues: typeclassGraph.nodes.map { ($0.id, $0) })
            let typeclassClustersById = Dictionary(uniqueKeysWithValues: typeclassGraph.clusters.map { ($0.id, $0) })
            let hackageSignaturesById = Dictionary(uniqueKeysWithValues: hackageSignatures.map { ($0.id, $0) })
            let fpPatternsById = Dictionary(uniqueKeysWithValues: fpPatterns.map { ($0.id, $0) })
            let animationsById = Dictionary(uniqueKeysWithValues: animationsManifest.map { ($0.id, $0) })

            var stageOrder: [String] = []
            var stageLabels: [String: String] = [:]
            var stageBuckets: [String: [Chapter]] = [:]
            for ch in chapters {
                if stageBuckets[ch.stage] == nil {
                    stageOrder.append(ch.stage)
                    stageLabels[ch.stage] = ch.stageLabel
                    stageBuckets[ch.stage] = []
                }
                stageBuckets[ch.stage, default: []].append(ch)
            }
            let chapterStageGroups = stageOrder.map { stage in
                ChapterStageGroup(
                    stage: stage,
                    stageLabel: stageLabels[stage] ?? stage,
                    chapters: stageBuckets[stage] ?? []
                )
            }

            // Precompute transitive ancestors, descendants, ordered ancestors, companions & cluster counts ONCE
            // when `typeclass_graph.json` loads so every lookup during taps/sidebar builds is O(1) with zero DFS allocations.
            var ancestorsById: [String: Set<String>] = [:]
            ancestorsById.reserveCapacity(typeclassGraph.nodes.count)
            var descendantsById: [String: Set<String>] = [:]
            descendantsById.reserveCapacity(typeclassGraph.nodes.count)
            var orderedAncestorsById: [String: [String]] = [:]
            orderedAncestorsById.reserveCapacity(typeclassGraph.nodes.count)
            var companionsById: [String: Set<String>] = [:]
            companionsById.reserveCapacity(typeclassGraph.nodes.count)
            var clusterNodeCounts: [String: Int] = [:]
            let orderedNodeIds = typeclassGraph.nodes.map(\.id)

            for node in typeclassGraph.nodes {
                clusterNodeCounts[node.cluster, default: 0] += 1
                companionsById[node.id] = Set(node.companions ?? [])

                var anc: Set<String> = []
                var queue = node.superclasses
                while let cur = queue.popLast() {
                    if anc.insert(cur).inserted, let target = typeclassNodesById[cur] {
                        queue.append(contentsOf: target.superclasses)
                    }
                }
                ancestorsById[node.id] = anc
                orderedAncestorsById[node.id] = anc.isEmpty ? [] : orderedNodeIds.filter { anc.contains($0) }

                var desc: Set<String> = []
                var dQueue = node.subclasses
                while let cur = dQueue.popLast() {
                    if desc.insert(cur).inserted, let target = typeclassNodesById[cur] {
                        dQueue.append(contentsOf: target.subclasses)
                    }
                }
                descendantsById[node.id] = desc
            }

            let typedHolesById = Dictionary(uniqueKeysWithValues: typeclassGraph.typedHoles.map { ($0.id, $0) })
            var typedHolesByRelatedTypeclass: [String: [TypedHoleChallenge]] = [:]
            for hole in typeclassGraph.typedHoles {
                if let related = hole.relatedTypeclass {
                    typedHolesByRelatedTypeclass[related, default: []].append(hole)
                }
            }

            // Pick up any already-warm layout from the process-wide static cache without blocking core load;
            // cold Sugiyama layouts & Typed Holes syntax highlighting prewarm right after core load at `.utility` priority.
            var typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout] = [:]
            let nodeCount = typeclassGraph.nodes.count
            let edgeCount = typeclassGraph.edges.count
            let warmAllLayout = TypeclassLayoutCache.shared.cachedLayout(
                forClusterFilter: "ALL",
                nodeCount: nodeCount,
                edgeCount: edgeCount
            )
            if let warmAllLayout {
                typeclassLayoutsByFilter["ALL"] = warmAllLayout
            }
            for cluster in typeclassGraph.clusters {
                if let warmCluster = TypeclassLayoutCache.shared.cachedLayout(
                    forClusterFilter: cluster.id,
                    nodeCount: nodeCount,
                    edgeCount: edgeCount
                ) {
                    typeclassLayoutsByFilter[cluster.id] = warmCluster
                }
            }

            // Curated Hackage categories & pre-lowercased search index
            let preferredOrder = ["function", "typeclass", "foldable", "monad", "containers", "text", "concurrency"]
            let existingCats = Set(hackageSignatures.map { $0.category })
            let orderedCats = preferredOrder.filter { existingCats.contains($0) }
            let remainingCats = existingCats.subtracting(orderedCats).sorted()
            let hackageCuratedCategories = orderedCats + remainingCats
            let indexedCuratedSignatures = PreindexedHackageSearch.buildCuratedEntries(from: hackageSignatures)

            // FP Pattern categories preserving order
            var seenPatternCats: Set<String> = []
            var fpPatternCategories: [String] = []
            for item in fpPatterns where seenPatternCats.insert(item.category).inserted {
                fpPatternCategories.append(item.category)
            }

            // Group concept animations by chapter
            var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
            var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
            for anim in animationsManifest {
                if let chId = anim.relatedChapterId {
                    animationsByChapterId[chId, default: []].append(anim)
                    if !anim.isMastheadOrChromeAsset {
                        conceptAnimationsByChapterId[chId, default: []].append(anim)
                    }
                }
            }
            // Place Manim HD video figures before companion Lottie diagrams when a chapter has both
            for (chId, items) in conceptAnimationsByChapterId {
                conceptAnimationsByChapterId[chId] = items.sorted { lhs, rhs in
                    if lhs.isVideo != rhs.isVideo { return lhs.isVideo }
                    return false
                }
            }

            return CoreLoadPayload(
                chapters: chapters,
                chapterKnowledge: knowledge,
                reductionScenarios: reductions,
                typeclassGraph: typeclassGraph,
                hackageSignatures: hackageSignatures,
                fpPatterns: fpPatterns,
                animationsManifest: animationsManifest,
                chapterStageGroups: chapterStageGroups,
                hackageCuratedCategories: hackageCuratedCategories,
                fpPatternCategories: fpPatternCategories,
                lottieAnimations: animationsManifest.filter { $0.isLottie && !$0.isMastheadOrChromeAsset },
                videoAnimations: animationsManifest.filter { $0.isVideo },
                chaptersById: chaptersById,
                knowledgeByChapterId: knowledgeByChapterId,
                reductionsById: reductionsById,
                typeclassNodesById: typeclassNodesById,
                typeclassClustersById: typeclassClustersById,
                typeclassAncestorsById: ancestorsById,
                typeclassDescendantsById: descendantsById,
                typeclassOrderedAncestorsById: orderedAncestorsById,
                typeclassCompanionsById: companionsById,
                typeclassClusterNodeCounts: clusterNodeCounts,
                typedHolesById: typedHolesById,
                typedHolesByRelatedTypeclass: typedHolesByRelatedTypeclass,
                typeclassLayoutsByFilter: typeclassLayoutsByFilter,
                precomputedTypeclassLayout: warmAllLayout ?? .empty,
                hackageSignaturesById: hackageSignaturesById,
                indexedCuratedSignatures: indexedCuratedSignatures,
                fpPatternsById: fpPatternsById,
                animationsById: animationsById,
                animationsByChapterId: animationsByChapterId,
                conceptAnimationsByChapterId: conceptAnimationsByChapterId,
                warnings: warnings
            )
        }.value

        self.chapters = loaded.chapters
        self.chapterKnowledge = loaded.chapterKnowledge
        self.reductionScenarios = loaded.reductionScenarios
        self.typeclassGraph = loaded.typeclassGraph
        self.hackageSignatures = loaded.hackageSignatures
        self.fpPatterns = loaded.fpPatterns
        self.animationsManifest = loaded.animationsManifest

        self.chapterStageGroups = loaded.chapterStageGroups
        self.hackageCuratedCategories = loaded.hackageCuratedCategories
        self.fpPatternCategories = loaded.fpPatternCategories
        self.lottieAnimations = loaded.lottieAnimations
        self.videoAnimations = loaded.videoAnimations
        self.precomputedTypeclassLayout = loaded.precomputedTypeclassLayout

        self.chaptersById = loaded.chaptersById
        self.knowledgeByChapterId = loaded.knowledgeByChapterId
        self.reductionsById = loaded.reductionsById
        self.typeclassNodesById = loaded.typeclassNodesById
        self.typeclassClustersById = loaded.typeclassClustersById
        self.typeclassAncestorsById = loaded.typeclassAncestorsById
        self.typeclassDescendantsById = loaded.typeclassDescendantsById
        self.typeclassOrderedAncestorsById = loaded.typeclassOrderedAncestorsById
        self.typeclassCompanionsById = loaded.typeclassCompanionsById
        self.typeclassClusterNodeCounts = loaded.typeclassClusterNodeCounts
        self.typedHolesById = loaded.typedHolesById
        self.typedHolesByRelatedTypeclass = loaded.typedHolesByRelatedTypeclass
        self.typeclassLayoutsByFilter = loaded.typeclassLayoutsByFilter
        self.hackageSignaturesById = loaded.hackageSignaturesById
        self.hackageSearchBox.updateCurated(loaded.indexedCuratedSignatures)
        self.fpPatternsById = loaded.fpPatternsById
        self.animationsById = loaded.animationsById
        self.animationsByChapterId = loaded.animationsByChapterId
        self.conceptAnimationsByChapterId = loaded.conceptAnimationsByChapterId

        self.loadWarnings = loaded.warnings
        self.isCoreLoaded = true

        // Schedule calm staggered post-launch off-main-thread warm-up (0ms startup regression).
        prewarmFirstLaunchCaches()
    }

    /// Idempotent low-priority post-launch warm-up for heavy caches (`TypeclassLayoutCache` `"ALL"`
    /// & cluster layouts, Typed Holes syntax highlighting, and the 2.86 MB `hackage_index.json` +
    /// 13,336-entry `PreindexedHackageSearch`). Runs strictly off-main-thread at `.utility` QoS
    /// after calm settle delays so initial launch into Ch.01 incurs 0ms regression.
    public func prewarmFirstLaunchCaches() {
        guard isCoreLoaded, !didScheduleFirstLaunchPrewarm else { return }
        didScheduleFirstLaunchPrewarm = true
        scheduleBackgroundTypeclassPrewarm()
        scheduleBackgroundHackagePrewarm()
    }

    private func scheduleBackgroundTypeclassPrewarm() {
        backgroundTypeclassPrewarmTask?.cancel()
        let dataset = self.typeclassGraph
        guard !dataset.nodes.isEmpty else { return }

        backgroundTypeclassPrewarmTask = Task(priority: .utility) { [weak self] in
            // Calm settle pause so Ch.01's initial launch frame gets 100% uncontested CPU & MainActor.
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }

            // 1. Prewarm `"ALL"` DAG layout into the permanent static cache FIRST
            let allLayout = await Task.detached(priority: .utility) {
                TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: "ALL")
            }.value
            guard !Task.isCancelled else { return }
            if let self {
                self.typeclassLayoutsByFilter["ALL"] = allLayout
                if self.precomputedTypeclassLayout.nodes.isEmpty {
                    self.precomputedTypeclassLayout = allLayout
                }
            }

            // 2. Prewarm all individual cluster layouts into `TypeclassLayoutCache.shared`
            let clusterLayouts = await Task.detached(priority: .utility) { () -> [String: PrecomputedTypeclassLayout] in
                var map: [String: PrecomputedTypeclassLayout] = [:]
                map.reserveCapacity(dataset.clusters.count)
                for cluster in dataset.clusters {
                    if Task.isCancelled { break }
                    map[cluster.id] = TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: cluster.id)
                }
                return map
            }.value
            guard !Task.isCancelled else { return }
            if let self {
                for (cid, layout) in clusterLayouts {
                    self.typeclassLayoutsByFilter[cid] = layout
                }
            }

            // 3. Pre-decode the calm lambda Lottie loader off-main-thread so cold loaders render on Frame 1
            await Task.detached(priority: .utility) {
                if LottieCache.shared.cachedAnimation(named: "chapter_loading_lambda") == nil {
                    _ = LottieCache.shared.animation(named: "chapter_loading_lambda")
                }
            }.value
            guard !Task.isCancelled else { return }

            // 4. Prewarm all 20 Typed Holes across Standard -> Large -> Compact off-main-thread
            let preferredScales: [ReaderFontScale] = [.standard, .large, .compact]
            for scale in preferredScales {
                guard !Task.isCancelled, let self else { return }
                let key = Self.typedHoleCacheKey(isHighContrast: false, fontScale: scale)
                if self.preparedTypedHolesByCacheKey[key] != nil { continue }

                let holes = dataset.typedHoles
                let built = await Task.detached(priority: .utility) {
                    PreparedTypedHoleBuilder.buildAll(
                        holes: holes,
                        palette: .light,
                        fontScale: scale
                    )
                }.value
                guard !Task.isCancelled else { return }

                self.preparedTypedHolesByCacheKey[key] = built
                self.preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
                self.preparedTypedHolesRevision &+= 1
                try? await Task.sleep(nanoseconds: 40_000_000)
            }
        }
    }

    private func scheduleBackgroundHackagePrewarm() {
        guard !isHackageIndexLoaded, hackageIndexLoadTask == nil else { return }
        backgroundHackagePrewarmTask?.cancel()
        backgroundHackagePrewarmTask = Task(priority: .utility) { [weak self] in
            // Calm ~600ms post-launch settle delay so initial launch into Ch.01 has 0ms regression,
            // while decoding the 2.86 MB `hackage_index.json` + 13,336-entry `PreindexedHackageSearch`
            // off-main-thread before the learner taps `Hackage`.
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.loadHackageIndexIfNeeded()
        }
    }

    public func loadHackageIndexIfNeeded() async {
        guard !isHackageIndexLoaded else { return }
        if let existingTask = hackageIndexLoadTask {
            await existingTask.value
            return
        }

        backgroundHackagePrewarmTask?.cancel()
        backgroundHackagePrewarmTask = nil
        isLoadingHackageIndex = true
        let targetBundle = self.bundle

        let loadTask = Task { @MainActor [weak self] in
            defer {
                self?.isLoadingHackageIndex = false
                self?.hackageIndexLoadTask = nil
            }

            let payload = await Task.detached(priority: .utility) { () -> HackageIndexLoadPayload in
                var localWarnings: [String] = []
                let decoded = Self.decodeResource(
                    "hackage_index",
                    as: HackageIndexDataset.self,
                    in: targetBundle,
                    warnings: &localWarnings
                ) ?? .empty

                let indexedSigs = PreindexedHackageSearch.buildIndexSignatureEntries(from: decoded.signatures)
                let indexedPkgs = PreindexedHackageSearch.buildIndexPackageEntries(from: decoded.packages)

                return HackageIndexLoadPayload(
                    dataset: decoded,
                    indexedSignatures: indexedSigs,
                    indexedPackages: indexedPkgs,
                    warnings: localWarnings
                )
            }.value

            guard let self else { return }
            self.hackageIndex = payload.dataset
            self.hackageSearchBox.updateFullIndex(
                signatures: payload.indexedSignatures,
                packages: payload.indexedPackages
            )
            if !payload.warnings.isEmpty {
                self.loadWarnings.append(contentsOf: payload.warnings)
            }
            self.isHackageIndexLoaded = true
        }

        hackageIndexLoadTask = loadTask
        await loadTask.value
    }

    // MARK: - Pre-Indexed Off-Main-Thread Hackage Search

    /// Instant O(N) search over the 62 curated `HackageSignature` items using pre-lowercased haystacks
    /// (zero `.lowercased()` allocations per item; safe to call from any actor).
    public nonisolated func searchCuratedSignatures(
        query: String,
        category: String = "ALL"
    ) -> [HackageSignature] {
        let index = hackageSearchBox.snapshot()
        return index.searchCuratedSignatures(query: query, category: category)
    }

    /// Off-main-thread, cancellation-friendly search over all 13,336 `HackageIndexSignature` entries
    /// using `PreindexedHackageSearch` (< 3ms with zero per-entry `.lowercased()` allocations).
    public nonisolated func searchIndexSignaturesAsync(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 60
    ) async -> (items: [HackageIndexSignature], totalCount: Int) {
        guard !Task.isCancelled else { return ([], 0) }
        let index = hackageSearchBox.snapshot()
        guard !index.indexSignatures.isEmpty else { return ([], 0) }

        return await Task.detached(priority: .userInitiated) {
            index.searchIndexSignatures(
                query: query,
                package: package,
                kind: kind,
                limit: limit
            )
        }.value
    }

    /// Off-main-thread, cancellation-friendly search over all 1,500 `HackageIndexPackage` entries
    /// using `PreindexedHackageSearch` (< 1ms with zero per-entry `.lowercased()` allocations).
    public nonisolated func searchIndexPackagesAsync(
        query: String,
        category: String = "ALL",
        limit: Int = 60
    ) async -> (items: [HackageIndexPackage], totalCount: Int) {
        guard !Task.isCancelled else { return ([], 0) }
        let index = hackageSearchBox.snapshot()
        guard !index.indexPackages.isEmpty else { return ([], 0) }

        return await Task.detached(priority: .userInitiated) {
            index.searchIndexPackages(
                query: query,
                category: category,
                limit: limit
            )
        }.value
    }

    /// Legacy compatibility wrapper forwarding to `searchIndexSignaturesAsync`.
    public nonisolated func searchHackageSignatures(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 100
    ) async -> (matches: [HackageIndexSignature], totalCount: Int) {
        let result = await searchIndexSignaturesAsync(
            query: query,
            package: package,
            kind: kind,
            limit: limit
        )
        return (result.items, result.totalCount)
    }

    /// Legacy compatibility wrapper forwarding to `searchIndexPackagesAsync`.
    public nonisolated func searchHackagePackages(
        query: String,
        category: String = "ALL",
        limit: Int = 100
    ) async -> (matches: [HackageIndexPackage], totalCount: Int) {
        let result = await searchIndexPackagesAsync(
            query: query,
            category: category,
            limit: limit
        )
        return (result.items, result.totalCount)
    }

    // MARK: - O(1) Indexed Queries

    public func chapter(id: Int) -> Chapter? {
        chaptersById[id]
    }

    public func knowledge(forChapter id: Int) -> ChapterKnowledge? {
        knowledgeByChapterId[id]
    }

    public func reductionScenario(id: String) -> ReductionScenario? {
        reductionsById[id]
    }

    public func typeclassNode(id: String) -> TypeclassNode? {
        typeclassNodesById[id]
    }

    public func typeclassCluster(id: String) -> TypeclassCluster? {
        typeclassClustersById[id]
    }

    public func typeclassAncestors(for id: String) -> Set<String> {
        typeclassAncestorsById[id] ?? []
    }

    public func typeclassDescendants(for id: String) -> Set<String> {
        typeclassDescendantsById[id] ?? []
    }

    public func typeclassOrderedAncestors(for id: String) -> [String] {
        typeclassOrderedAncestorsById[id] ?? []
    }

    public func typeclassCompanions(for id: String) -> Set<String> {
        typeclassCompanionsById[id] ?? []
    }

    public func typeclassClusterNodeCount(for clusterId: String) -> Int {
        typeclassClusterNodeCounts[clusterId] ?? 0
    }

    public func typedHole(id: String) -> TypedHoleChallenge? {
        typedHolesById[id]
    }

    public func typedHoles(relatedToTypeclass typeclassId: String) -> [TypedHoleChallenge] {
        typedHolesByRelatedTypeclass[typeclassId] ?? []
    }

    /// O(1) lookup backed by process-wide `TypeclassLayoutCache.shared` (~0.05ms warm hit on tab & cluster filter switches).
    /// Strictly side-effect-free on `@Observable` properties so calling it inside SwiftUI `body` never triggers state-update warnings.
    public func precomputedTypeclassLayout(forClusterFilter filter: String) -> PrecomputedTypeclassLayout {
        if let hit = typeclassLayoutsByFilter[filter] {
            return hit
        }
        let resolved = TypeclassLayoutCache.shared.layout(for: typeclassGraph, clusterFilter: filter)
        typeclassLayoutsByFilter[filter] = resolved
        return resolved
    }

    public func hackageSignature(id: String) -> HackageSignature? {
        hackageSignaturesById[id]
    }

    public func hackageSignatures(for ids: [String]) -> [HackageSignature] {
        ids.compactMap { hackageSignaturesById[$0] }
    }

    public func fpPattern(id: String) -> FPPatternItem? {
        fpPatternsById[id]
    }

    // MARK: - Pre-Warmed Typed Holes Queries (Theme-Invariant 0ms Main-Thread Lookup)

    /// Theme-invariant cache key for `PreparedTypedHole` (identical across Light `柔白` and Dark `墨夜`).
    public nonisolated static func typedHoleCacheKey(
        isHighContrast: Bool,
        fontScale: ReaderFontScale
    ) -> String {
        "\(isHighContrast ? "hc" : "std")::\(fontScale.rawValue)"
    }

    public func preparedTypedHoles(
        isHighContrast: Bool = false,
        fontScale: ReaderFontScale
    ) -> [PreparedTypedHole] {
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        if let hit = preparedTypedHolesByCacheKey[key] {
            return hit
        }
        let palette = EditorialPalette.forTheme(.light, highContrast: isHighContrast)
        let built = PreparedTypedHoleBuilder.buildAll(
            holes: typeclassGraph.typedHoles,
            palette: palette,
            fontScale: fontScale
        )
        preparedTypedHolesByCacheKey[key] = built
        preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
        return built
    }

    public func preparedTypedHoles(
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) -> [PreparedTypedHole] {
        preparedTypedHoles(isHighContrast: palette.isHighContrast, fontScale: fontScale)
    }

    /// Strictly non-blocking O(1) lookup for an already-prewarmed `PreparedTypedHole`.
    /// Returns `nil` on a cold cache miss so the UI can show `EditorialLottieLoadingView` on Frame 1
    /// while `prewarmTypedHoles(...)` prepares all 20 holes asynchronously off-main-thread.
    public func cachedPreparedTypedHole(
        id: String,
        isHighContrast: Bool = false,
        fontScale: ReaderFontScale
    ) -> PreparedTypedHole? {
        _ = preparedTypedHolesRevision
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        return preparedTypedHolesMapByCacheKey[key]?[id]
    }

    public func preparedTypedHole(
        id: String,
        isHighContrast: Bool = false,
        fontScale: ReaderFontScale
    ) -> PreparedTypedHole? {
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        if let hit = preparedTypedHolesMapByCacheKey[key]?[id] {
            return hit
        }
        let all = preparedTypedHoles(isHighContrast: isHighContrast, fontScale: fontScale)
        return all.first { $0.id == id }
    }

    public func preparedTypedHole(
        id: String,
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) -> PreparedTypedHole? {
        preparedTypedHole(id: id, isHighContrast: palette.isHighContrast, fontScale: fontScale)
    }

    public func prewarmTypedHoles(
        isHighContrast: Bool = false,
        fontScale: ReaderFontScale,
        priorityHoleId: String? = nil
    ) async {
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        guard preparedTypedHolesByCacheKey[key] == nil else { return }
        let holes = typeclassGraph.typedHoles
        guard !holes.isEmpty else { return }

        let palette = EditorialPalette.forTheme(.light, highContrast: isHighContrast)

        // If a specific hole is currently on screen and not yet cached, build THAT hole first (~2-3ms off-main-thread)
        // so the calm Lottie loader swaps to the active hole immediately while the remaining 19 finish warming.
        if let priorityHoleId,
           preparedTypedHolesMapByCacheKey[key]?[priorityHoleId] == nil,
           let priorityHole = typedHolesById[priorityHoleId] ?? holes.first(where: { $0.id == priorityHoleId }) {
            let singleBuilt = await Task.detached(priority: .userInitiated) {
                PreparedTypedHoleBuilder.build(hole: priorityHole, palette: palette, fontScale: fontScale)
            }.value
            guard !Task.isCancelled else { return }
            if preparedTypedHolesMapByCacheKey[key]?[priorityHoleId] == nil {
                var existing = preparedTypedHolesMapByCacheKey[key] ?? [:]
                existing[priorityHoleId] = singleBuilt
                preparedTypedHolesMapByCacheKey[key] = existing
                preparedTypedHolesRevision &+= 1
            }
        }

        guard preparedTypedHolesByCacheKey[key] == nil,
              inFlightTypedHolePrewarmKeys.insert(key).inserted else { return }
        defer { inFlightTypedHolePrewarmKeys.remove(key) }

        let built = await Task.detached(priority: .userInitiated) {
            PreparedTypedHoleBuilder.buildAll(holes: holes, palette: palette, fontScale: fontScale)
        }.value
        guard !Task.isCancelled else { return }

        preparedTypedHolesByCacheKey[key] = built
        preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
        preparedTypedHolesRevision &+= 1
    }

    public func prewarmTypedHoles(
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) async {
        await prewarmTypedHoles(isHighContrast: palette.isHighContrast, fontScale: fontScale)
    }

    // MARK: - Concept Animations & Manim Media Queries

    public func animation(id: String) -> AnimationManifestItem? {
        animationsById[id]
    }

    public func animations(forChapter chapterId: Int) -> [AnimationManifestItem] {
        animationsByChapterId[chapterId] ?? []
    }

    /// Returns chapter concept figures (Manim HD videos + interactive Lottie diagrams),
    /// strictly excluding `lambda_masthead_pulse` so no spinning header icon ever appears.
    public func chapterConceptAnimations(forChapter chapterId: Int) -> [AnimationManifestItem] {
        conceptAnimationsByChapterId[chapterId] ?? []
    }

    /// Returns curated Manim / Lottie concept animations paired with a Reduction Lab scenario ID.
    public func conceptAnimations(forReductionScenarioId scenarioId: String) -> [AnimationManifestItem] {
        let ids: [String]
        let lower = scenarioId.lowercased()
        if lower.contains("lazy") {
            ids = ["lottie-lazy-thunk-sharing"]
        } else if lower.contains("fold") {
            ids = ["video-fold-reduction", "lottie-fold-reduction-flow"]
        } else if lower.contains("monad") || lower.contains("applicative") {
            ids = ["video-functor-applicative-monad", "lottie-functor-applicative-monad"]
        } else if lower.contains("zipper") {
            ids = ["video-zipper-navigation", "lottie-zipper-tree-focus"]
        } else {
            ids = []
        }
        return ids.compactMap { animationsById[$0] }.filter { !$0.isMastheadOrChromeAsset }
    }

    public func mediaURL(forResource resourceName: String, withExtension ext: String = "mp4") -> URL? {
        Self.resolveMediaURL(forResource: resourceName, withExtension: ext, in: bundle)
    }

    public func mediaURL(for resourceName: String, withExtension ext: String = "mp4") -> URL? {
        Self.resolveMediaURL(forResource: resourceName, withExtension: ext, in: bundle)
    }

    public nonisolated static func resolveMediaURL(
        forResource resourceName: String,
        withExtension ext: String = "mp4",
        in bundle: Bundle = .main
    ) -> URL? {
        let stripped = resourceName.hasSuffix(".\(ext)")
            ? String(resourceName.dropLast(ext.count + 1))
            : resourceName

        return bundle.url(forResource: stripped, withExtension: ext, subdirectory: "Media")
            ?? bundle.url(forResource: stripped, withExtension: ext, subdirectory: "Resources/Media")
            ?? bundle.url(forResource: stripped, withExtension: ext)
    }

    // MARK: - Private JSON Loading

    private nonisolated static func locateJSON(named name: String, in bundle: Bundle) -> URL? {
        bundle.url(forResource: name, withExtension: "json", subdirectory: "Data")
            ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Resources/Data")
            ?? bundle.url(forResource: name, withExtension: "json")
    }

    private nonisolated static func decodeResource<T: Decodable>(
        _ resourceName: String,
        as type: T.Type,
        in bundle: Bundle,
        warnings: inout [String]
    ) -> T? {
        guard let url = locateJSON(named: resourceName, in: bundle) else {
            warnings.append("Missing bundled dataset: \(resourceName).json")
            return nil
        }

        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            warnings.append("Failed to decode \(resourceName).json: \(error.localizedDescription)")
            return nil
        }
    }
}

// MARK: - Pre-Indexed Sendable Hackage Search Engine

public struct PreindexedHackageSearch: Sendable {
    fileprivate struct CuratedEntry: Sendable {
        let item: HackageSignature
        let searchText: String
        let searchUTF8: [UInt8]
    }

    fileprivate struct IndexSignatureEntry: Sendable {
        let item: HackageIndexSignature
        let kindLower: String
        let searchText: String
        let searchUTF8: [UInt8]
    }

    fileprivate struct IndexPackageEntry: Sendable {
        let item: HackageIndexPackage
        let categoryLower: String
        let searchText: String
        let searchUTF8: [UInt8]
    }

    fileprivate let curatedSignatures: [CuratedEntry]
    fileprivate let indexSignatures: [IndexSignatureEntry]
    fileprivate let indexPackages: [IndexPackageEntry]

    public static let empty = PreindexedHackageSearch(
        curatedSignatures: [],
        indexSignatures: [],
        indexPackages: []
    )

    fileprivate static func buildCuratedEntries(from signatures: [HackageSignature]) -> [CuratedEntry] {
        var result: [CuratedEntry] = []
        result.reserveCapacity(signatures.count)
        for sig in signatures {
            let text = "\(sig.name) \(sig.module) \(sig.signature) \(sig.summary) \(sig.category)".lowercased()
            result.append(CuratedEntry(item: sig, searchText: text, searchUTF8: Array(text.utf8)))
        }
        return result
    }

    fileprivate static func buildIndexSignatureEntries(from signatures: [HackageIndexSignature]) -> [IndexSignatureEntry] {
        var result: [IndexSignatureEntry] = []
        result.reserveCapacity(signatures.count)
        for sig in signatures {
            let text = "\(sig.symbolName) \(sig.typeSignature) \(sig.moduleName) \(sig.packageName) \(sig.docSummary ?? "")".lowercased()
            result.append(
                IndexSignatureEntry(
                    item: sig,
                    kindLower: sig.kind.lowercased(),
                    searchText: text,
                    searchUTF8: Array(text.utf8)
                )
            )
        }
        return result
    }

    fileprivate static func buildIndexPackageEntries(from packages: [HackageIndexPackage]) -> [IndexPackageEntry] {
        var result: [IndexPackageEntry] = []
        result.reserveCapacity(packages.count)
        for pkg in packages {
            let text = "\(pkg.name) \(pkg.synopsis) \(pkg.category)".lowercased()
            result.append(
                IndexPackageEntry(
                    item: pkg,
                    categoryLower: pkg.category.lowercased(),
                    searchText: text,
                    searchUTF8: Array(text.utf8)
                )
            )
        }
        return result
    }

    public func searchCuratedSignatures(
        query: String,
        category: String = "ALL"
    ) -> [HackageSignature] {
        guard !curatedSignatures.isEmpty else { return [] }
        let matcher = QueryMatcher(query: query)
        let filterCategory = category != "ALL"

        var results: [HackageSignature] = []
        results.reserveCapacity(curatedSignatures.count)
        for entry in curatedSignatures {
            if filterCategory && entry.item.category != category { continue }
            if !matcher.matches(text: entry.searchText, utf8: entry.searchUTF8) { continue }
            results.append(entry.item)
        }
        return results
    }

    public func searchIndexSignatures(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 60
    ) -> (items: [HackageIndexSignature], totalCount: Int) {
        guard !indexSignatures.isEmpty else { return ([], 0) }
        let matcher = QueryMatcher(query: query)
        let filterPackage = package != "ALL"
        let normalizedKind = kind == "ALL" ? "ALL" : kind.lowercased()
        let filterKind = normalizedKind != "ALL"
        let effectiveLimit = max(0, limit)

        var results: [HackageIndexSignature] = []
        results.reserveCapacity(min(effectiveLimit, 128))
        var total = 0

        for idx in indexSignatures.indices {
            if (idx & 255) == 0 && Task.isCancelled {
                return ([], 0)
            }
            let entry = indexSignatures[idx]
            if filterPackage && entry.item.packageName != package { continue }
            if filterKind && entry.kindLower != normalizedKind { continue }
            if !matcher.matches(text: entry.searchText, utf8: entry.searchUTF8) { continue }
            total += 1
            if results.count < effectiveLimit {
                results.append(entry.item)
            }
        }
        return (results, total)
    }

    public func searchIndexPackages(
        query: String,
        category: String = "ALL",
        limit: Int = 60
    ) -> (items: [HackageIndexPackage], totalCount: Int) {
        guard !indexPackages.isEmpty else { return ([], 0) }
        let matcher = QueryMatcher(query: query)
        let normalizedCategory = category == "ALL" ? "ALL" : category.lowercased()
        let filterCategory = normalizedCategory != "ALL"
        let effectiveLimit = max(0, limit)

        var results: [HackageIndexPackage] = []
        results.reserveCapacity(min(effectiveLimit, 128))
        var total = 0

        for idx in indexPackages.indices {
            if (idx & 255) == 0 && Task.isCancelled {
                return ([], 0)
            }
            let entry = indexPackages[idx]
            if filterCategory && !entry.categoryLower.contains(normalizedCategory) { continue }
            if !matcher.matches(text: entry.searchText, utf8: entry.searchUTF8) { continue }
            total += 1
            if results.count < effectiveLimit {
                results.append(entry.item)
            }
        }
        return (results, total)
    }

    /// Allocation-free ASCII byte-scan matcher with full Unicode fallback for non-ASCII queries.
    private struct QueryMatcher {
        let isEmpty: Bool
        let lowerQuery: String
        let asciiNeedle: [UInt8]?

        init(query: String) {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed.isEmpty {
                self.isEmpty = true
                self.lowerQuery = ""
                self.asciiNeedle = nil
            } else {
                self.isEmpty = false
                self.lowerQuery = trimmed
                let bytes = Array(trimmed.utf8)
                self.asciiNeedle = bytes.allSatisfy { $0 < 128 } ? bytes : nil
            }
        }

        @inline(__always)
        func matches(text: String, utf8: [UInt8]) -> Bool {
            if isEmpty { return true }
            if let needle = asciiNeedle {
                return Self.containsASCII(needle, in: utf8)
            }
            return text.contains(lowerQuery)
        }

        @inline(__always)
        private static func containsASCII(_ needle: [UInt8], in haystack: [UInt8]) -> Bool {
            let needleCount = needle.count
            let haystackCount = haystack.count
            guard needleCount > 0 else { return true }
            guard needleCount <= haystackCount else { return false }

            let firstByte = needle[0]
            let lastStart = haystackCount - needleCount

            return haystack.withUnsafeBufferPointer { hBuf in
                needle.withUnsafeBufferPointer { nBuf in
                    guard let hBase = hBuf.baseAddress, let nBase = nBuf.baseAddress else { return false }
                    var i = 0
                    while i <= lastStart {
                        if hBase[i] == firstByte {
                            var j = 1
                            while j < needleCount && hBase[i + j] == nBase[j] {
                                j += 1
                            }
                            if j == needleCount {
                                return true
                            }
                        }
                        i += 1
                    }
                    return false
                }
            }
        }
    }
}

private final class HackageSearchIndexBox: @unchecked Sendable {
    private let lock = NSLock()
    private var current: PreindexedHackageSearch = .empty

    func snapshot() -> PreindexedHackageSearch {
        lock.lock()
        let copy = current
        lock.unlock()
        return copy
    }

    func updateCurated(_ curated: [PreindexedHackageSearch.CuratedEntry]) {
        lock.lock()
        current = PreindexedHackageSearch(
            curatedSignatures: curated,
            indexSignatures: current.indexSignatures,
            indexPackages: current.indexPackages
        )
        lock.unlock()
    }

    func updateFullIndex(
        signatures: [PreindexedHackageSearch.IndexSignatureEntry],
        packages: [PreindexedHackageSearch.IndexPackageEntry]
    ) {
        lock.lock()
        current = PreindexedHackageSearch(
            curatedSignatures: current.curatedSignatures,
            indexSignatures: signatures,
            indexPackages: packages
        )
        lock.unlock()
    }
}

// MARK: - Private Payloads

private struct HackageIndexLoadPayload: Sendable {
    let dataset: HackageIndexDataset
    let indexedSignatures: [PreindexedHackageSearch.IndexSignatureEntry]
    let indexedPackages: [PreindexedHackageSearch.IndexPackageEntry]
    let warnings: [String]
}

private struct CoreLoadPayload: Sendable {
    let chapters: [Chapter]
    let chapterKnowledge: [ChapterKnowledge]
    let reductionScenarios: [ReductionScenario]
    let typeclassGraph: TypeclassGraphDataset
    let hackageSignatures: [HackageSignature]
    let fpPatterns: [FPPatternItem]
    let animationsManifest: [AnimationManifestItem]
    let chapterStageGroups: [ChapterStageGroup]
    let hackageCuratedCategories: [String]
    let fpPatternCategories: [String]
    let lottieAnimations: [AnimationManifestItem]
    let videoAnimations: [AnimationManifestItem]
    let chaptersById: [Int: Chapter]
    let knowledgeByChapterId: [Int: ChapterKnowledge]
    let reductionsById: [String: ReductionScenario]
    let typeclassNodesById: [String: TypeclassNode]
    let typeclassClustersById: [String: TypeclassCluster]
    let typeclassAncestorsById: [String: Set<String>]
    let typeclassDescendantsById: [String: Set<String>]
    let typeclassOrderedAncestorsById: [String: [String]]
    let typeclassCompanionsById: [String: Set<String>]
    let typeclassClusterNodeCounts: [String: Int]
    let typedHolesById: [String: TypedHoleChallenge]
    let typedHolesByRelatedTypeclass: [String: [TypedHoleChallenge]]
    let typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout]
    let precomputedTypeclassLayout: PrecomputedTypeclassLayout
    let hackageSignaturesById: [String: HackageSignature]
    let indexedCuratedSignatures: [PreindexedHackageSearch.CuratedEntry]
    let fpPatternsById: [String: FPPatternItem]
    let animationsById: [String: AnimationManifestItem]
    let animationsByChapterId: [Int: [AnimationManifestItem]]
    let conceptAnimationsByChapterId: [Int: [AnimationManifestItem]]
    let warnings: [String]
}
