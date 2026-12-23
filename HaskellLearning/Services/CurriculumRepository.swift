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
    public private(set) var isCoreSecondaryLoaded: Bool = false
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
    @ObservationIgnored private var curatedHackageByExactSymbol: [String: HackageSignature] = [:]
    @ObservationIgnored private var curatedHackageByExactSymbolBucket: [String: [HackageSignature]] = [:]
    @ObservationIgnored private var curatedHackageByLowerSymbol: [String: HackageSignature] = [:]
    @ObservationIgnored private var indexSignatureByExactSymbol: [String: HackageIndexSignature] = [:]
    @ObservationIgnored private var indexSignaturesByExactSymbolBucket: [String: [HackageIndexSignature]] = [:]
    @ObservationIgnored private var indexSignatureByLowerSymbol: [String: HackageIndexSignature] = [:]
    @ObservationIgnored private var typeclassNodesByLowerId: [String: TypeclassNode] = [:]
    @ObservationIgnored private var relatedChaptersByHackageId: [String: [Chapter]] = [:]
    @ObservationIgnored private var relatedChaptersByHackageToken: [String: [Chapter]] = [:]
    @ObservationIgnored private var relatedTypeclassesByToken: [String: [TypeclassNode]] = [:]
    @ObservationIgnored private var fpPatternsById: [String: FPPatternItem] = [:]
    @ObservationIgnored private var animationsById: [String: AnimationManifestItem] = [:]
    @ObservationIgnored private var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var conceptAnimationsByReductionId: [String: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var preparedTypedHolesByCacheKey: [String: [PreparedTypedHole]] = [:]
    @ObservationIgnored private var preparedTypedHolesMapByCacheKey: [String: [String: PreparedTypedHole]] = [:]
    @ObservationIgnored private var inFlightTypedHolePrewarmKeys: Set<String> = []
    @ObservationIgnored private var coreLoadTask: Task<Void, Never>?
    @ObservationIgnored private var coreSecondaryLoadTask: Task<Void, Never>?
    @ObservationIgnored private var preferredPrewarmFontScale: ReaderFontScale?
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

    // MARK: - Async Parallel Two-Phase Cold-Launch Loading

    public func loadCoreDatasetsIfNeeded() async {
        if isCoreLoaded {
            startCoreSecondaryLoadIfNeeded()
            return
        }
        if let existingTask = coreLoadTask {
            await existingTask.value
            return
        }

        isLoadingCore = true
        let targetBundle = self.bundle

        let task = Task { @MainActor [weak self] in
            defer {
                self?.isLoadingCore = false
                self?.coreLoadTask = nil
            }

            // Phase 1: Decode Reader-critical JSONs in parallel (`async let` across cores with `.mappedIfSafe`).
            // `chapters.json` (571 KB) is the sole wall-clock critical path; `chapter_knowledge`, `animations_manifest`,
            // `reduction_scenarios` (needed by Ch.01 inline embeds), and `hackage_signatures` (needed by Ch.01 refs)
            // complete concurrently behind `chapters.json` with 0ms added latency so Reader's first snapshot is 100% complete.
            let loaded = await Task.detached(priority: .userInitiated) { () async -> PrimaryCoreLoadPayload in
                await Self.buildPrimaryCorePayload(in: targetBundle)
            }.value

            guard let self else { return }
            self.applyPrimaryCorePayload(loaded)

            // Immediately launch Phase 2 (`typeclass_graph` + `fp_patterns`) concurrently in the background
            // while Reader paints Ch.01 immediately.
            self.startCoreSecondaryLoadIfNeeded()
        }

        coreLoadTask = task
        await task.value
    }

    private nonisolated static func buildPrimaryCorePayload(in targetBundle: Bundle) async -> PrimaryCoreLoadPayload {
        async let chaptersRes = Self.decodeResourceResult("chapters", as: [Chapter].self, in: targetBundle)
        async let knowledgeRes = Self.decodeResourceResult("chapter_knowledge", as: [ChapterKnowledge].self, in: targetBundle)
        async let animationsRes = Self.decodeResourceResult("animations_manifest", as: [AnimationManifestItem].self, in: targetBundle)
        async let reductionsRes = Self.decodeResourceResult("reduction_scenarios", as: [ReductionScenario].self, in: targetBundle)
        async let hackageRes = Self.decodeResourceResult("hackage_signatures", as: [HackageSignature].self, in: targetBundle)

        let (cRes, kRes, aRes, rRes, hRes) = await (chaptersRes, knowledgeRes, animationsRes, reductionsRes, hackageRes)
        let warnings = [cRes.warning, kRes.warning, aRes.warning, rRes.warning, hRes.warning].compactMap { $0 }

        let chapters = (cRes.value ?? []).sorted { $0.id < $1.id }
        let knowledge = kRes.value ?? []
        let animationsManifest = aRes.value ?? []
        let reductions = rRes.value ?? []
        let hackageSignatures = hRes.value ?? []

        let chaptersById = Dictionary(uniqueKeysWithValues: chapters.map { ($0.id, $0) })
        let knowledgeByChapterId = Dictionary(uniqueKeysWithValues: knowledge.map { ($0.chapterId, $0) })
        let reductionsById = Dictionary(uniqueKeysWithValues: reductions.map { ($0.id, $0) })
        let hackageSignaturesById = Dictionary(uniqueKeysWithValues: hackageSignatures.map { ($0.id, $0) })
        let animationsById = Dictionary(uniqueKeysWithValues: animationsManifest.map { ($0.id, $0) })

        let chapterStageGroups = Self.buildChapterStageGroups(from: chapters)
        let hackageCuratedCategories = Self.buildHackageCuratedCategories(from: hackageSignatures)
        let indexedCuratedSignatures = PreindexedHackageSearch.buildCuratedEntries(from: hackageSignatures)

        // Precompute O(1) reverse cross-link lookup from Hackage ID & symbol tokens -> Chapters
        let (relatedById, relatedByToken) = Self.buildHackageReverseChapterMaps(
            chapters: chapters,
            hackageSignaturesById: hackageSignaturesById
        )
        let (curatedByExactSymbol, curatedByExactBucket, curatedByLowerSymbol) = Self.buildCuratedSymbolLookupMaps(
            signatures: hackageSignatures
        )
        let animationMaps = Self.buildAnimationIndexMaps(from: animationsManifest)

        return PrimaryCoreLoadPayload(
            chapters: chapters,
            chapterKnowledge: knowledge,
            reductionScenarios: reductions,
            hackageSignatures: hackageSignatures,
            animationsManifest: animationsManifest,
            chapterStageGroups: chapterStageGroups,
            hackageCuratedCategories: hackageCuratedCategories,
            lottieAnimations: animationsManifest.filter { $0.isLottie && !$0.isMastheadOrChromeAsset },
            videoAnimations: animationsManifest.filter { $0.isVideo },
            chaptersById: chaptersById,
            knowledgeByChapterId: knowledgeByChapterId,
            reductionsById: reductionsById,
            hackageSignaturesById: hackageSignaturesById,
            curatedHackageByExactSymbol: curatedByExactSymbol,
            curatedHackageByExactSymbolBucket: curatedByExactBucket,
            curatedHackageByLowerSymbol: curatedByLowerSymbol,
            relatedChaptersByHackageId: relatedById,
            relatedChaptersByHackageToken: relatedByToken,
            indexedCuratedSignatures: indexedCuratedSignatures,
            animationsById: animationsById,
            animationsByChapterId: animationMaps.byChapter,
            conceptAnimationsByChapterId: animationMaps.conceptByChapter,
            conceptAnimationsByReductionId: animationMaps.conceptByReduction,
            warnings: warnings
        )
    }

    private nonisolated static func buildChapterStageGroups(from chapters: [Chapter]) -> [ChapterStageGroup] {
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
        return stageOrder.map { stage in
            ChapterStageGroup(
                stage: stage,
                stageLabel: stageLabels[stage] ?? stage,
                chapters: stageBuckets[stage] ?? []
            )
        }
    }

    private nonisolated static func buildHackageCuratedCategories(from signatures: [HackageSignature]) -> [String] {
        let preferredOrder = ["function", "typeclass", "foldable", "monad", "containers", "text", "concurrency"]
        let existingCats = Set(signatures.map { $0.category })
        let orderedCats = preferredOrder.filter { existingCats.contains($0) }
        let remainingCats = existingCats.subtracting(orderedCats).sorted()
        return orderedCats + remainingCats
    }

    private nonisolated static func buildAnimationIndexMaps(
        from animationsManifest: [AnimationManifestItem]
    ) -> (
        byChapter: [Int: [AnimationManifestItem]],
        conceptByChapter: [Int: [AnimationManifestItem]],
        conceptByReduction: [String: [AnimationManifestItem]]
    ) {
        var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
        var animationsSeenByChapter: [Int: Set<String>] = [:]
        var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
        var conceptSeenByChapter: [Int: Set<String>] = [:]
        var conceptAnimationsByReductionId: [String: [AnimationManifestItem]] = [:]
        var conceptSeenByReduction: [String: Set<String>] = [:]

        for anim in animationsManifest {
            for chId in anim.effectiveChapterIds {
                if animationsSeenByChapter[chId, default: []].insert(anim.id).inserted {
                    animationsByChapterId[chId, default: []].append(anim)
                }
                if !anim.isMastheadOrChromeAsset,
                   conceptSeenByChapter[chId, default: []].insert(anim.id).inserted {
                    conceptAnimationsByChapterId[chId, default: []].append(anim)
                }
            }
            if !anim.isMastheadOrChromeAsset, let reductionIds = anim.relatedReductionIds {
                for rawReductionId in reductionIds {
                    let key = rawReductionId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    guard !key.isEmpty else { continue }
                    if conceptSeenByReduction[key, default: []].insert(anim.id).inserted {
                        conceptAnimationsByReductionId[key, default: []].append(anim)
                    }
                }
            }
        }
        for (chId, items) in conceptAnimationsByChapterId {
            conceptAnimationsByChapterId[chId] = items.sorted { lhs, rhs in
                if lhs.isVideo != rhs.isVideo { return lhs.isVideo }
                return false
            }
        }
        for (redId, items) in conceptAnimationsByReductionId {
            conceptAnimationsByReductionId[redId] = items.sorted { lhs, rhs in
                if lhs.isVideo != rhs.isVideo { return lhs.isVideo }
                return false
            }
        }
        return (animationsByChapterId, conceptAnimationsByChapterId, conceptAnimationsByReductionId)
    }

    private func applyPrimaryCorePayload(_ loaded: PrimaryCoreLoadPayload) {
        self.chapters = loaded.chapters
        self.chapterKnowledge = loaded.chapterKnowledge
        self.reductionScenarios = loaded.reductionScenarios
        self.hackageSignatures = loaded.hackageSignatures
        self.animationsManifest = loaded.animationsManifest

        self.chapterStageGroups = loaded.chapterStageGroups
        self.hackageCuratedCategories = loaded.hackageCuratedCategories
        self.lottieAnimations = loaded.lottieAnimations
        self.videoAnimations = loaded.videoAnimations

        self.chaptersById = loaded.chaptersById
        self.knowledgeByChapterId = loaded.knowledgeByChapterId
        self.reductionsById = loaded.reductionsById
        self.hackageSignaturesById = loaded.hackageSignaturesById
        self.curatedHackageByExactSymbol = loaded.curatedHackageByExactSymbol
        self.curatedHackageByExactSymbolBucket = loaded.curatedHackageByExactSymbolBucket
        self.curatedHackageByLowerSymbol = loaded.curatedHackageByLowerSymbol
        self.relatedChaptersByHackageId = loaded.relatedChaptersByHackageId
        self.relatedChaptersByHackageToken = loaded.relatedChaptersByHackageToken
        self.hackageSearchBox.updateCurated(loaded.indexedCuratedSignatures)
        self.animationsById = loaded.animationsById
        self.animationsByChapterId = loaded.animationsByChapterId
        self.conceptAnimationsByChapterId = loaded.conceptAnimationsByChapterId
        self.conceptAnimationsByReductionId = loaded.conceptAnimationsByReductionId

        if !loaded.warnings.isEmpty {
            self.loadWarnings.append(contentsOf: loaded.warnings)
        }
        self.isCoreLoaded = true
    }

    /// Awaits completion of Phase 2 core datasets (`typeclass_graph.json` and `fp_patterns.json`),
    /// which decode concurrently right after Reader readiness is published.
    public func ensureCoreSecondaryLoaded() async {
        if !isCoreLoaded {
            await loadCoreDatasetsIfNeeded()
        }
        if isCoreSecondaryLoaded { return }
        startCoreSecondaryLoadIfNeeded()
        if let task = coreSecondaryLoadTask {
            await task.value
        }
    }

    private func startCoreSecondaryLoadIfNeeded() {
        guard !isCoreSecondaryLoaded, coreSecondaryLoadTask == nil else { return }
        let targetBundle = self.bundle

        coreSecondaryLoadTask = Task(priority: .userInitiated) { @MainActor [weak self] in
            defer { self?.coreSecondaryLoadTask = nil }

            let loaded = await Task.detached(priority: .userInitiated) { () async -> SecondaryCoreLoadPayload in
                await Self.buildSecondaryCorePayload(in: targetBundle)
            }.value

            guard let self else { return }
            self.applySecondaryCorePayload(loaded)

            // Schedule targeted post-launch off-main-thread warm-up now that secondary datasets are live.
            self.prewarmFirstLaunchCaches(activeFontScale: self.preferredPrewarmFontScale)
        }
    }

    private nonisolated static func buildSecondaryCorePayload(in targetBundle: Bundle) async -> SecondaryCoreLoadPayload {
        async let typeclassRes = Self.decodeResourceResult("typeclass_graph", as: TypeclassGraphDataset.self, in: targetBundle)
        async let patternsRes = Self.decodeResourceResult("fp_patterns", as: [FPPatternItem].self, in: targetBundle)

        let (tcRes, fpRes) = await (typeclassRes, patternsRes)
        let warnings = [tcRes.warning, fpRes.warning].compactMap { $0 }

        let typeclassGraph = tcRes.value ?? .empty
        let fpPatterns = fpRes.value ?? []

        let typeclassNodesById = Dictionary(uniqueKeysWithValues: typeclassGraph.nodes.map { ($0.id, $0) })
        let typeclassNodesByLowerId = Dictionary(uniqueKeysWithValues: typeclassGraph.nodes.map { ($0.id.lowercased(), $0) })
        let typeclassClustersById = Dictionary(uniqueKeysWithValues: typeclassGraph.clusters.map { ($0.id, $0) })
        let fpPatternsById = Dictionary(uniqueKeysWithValues: fpPatterns.map { ($0.id, $0) })

        let relations = Self.buildTypeclassRelationIndices(graph: typeclassGraph, nodesById: typeclassNodesById)
        let typedHolesById = Dictionary(uniqueKeysWithValues: typeclassGraph.typedHoles.map { ($0.id, $0) })
        var typedHolesByRelatedTypeclass: [String: [TypedHoleChallenge]] = [:]
        for hole in typeclassGraph.typedHoles {
            if let related = hole.relatedTypeclass {
                typedHolesByRelatedTypeclass[related, default: []].append(hole)
            }
        }

        let (typeclassLayoutsByFilter, warmAllLayout) = Self.collectWarmTypeclassLayouts(for: typeclassGraph)

        var seenPatternCats: Set<String> = []
        var fpPatternCategories: [String] = []
        for item in fpPatterns where seenPatternCats.insert(item.category).inserted {
            fpPatternCategories.append(item.category)
        }

        let relatedTypeclassesByToken = Self.buildHackageReverseTypeclassMap(nodes: typeclassGraph.nodes)

        return SecondaryCoreLoadPayload(
            typeclassGraph: typeclassGraph,
            fpPatterns: fpPatterns,
            fpPatternCategories: fpPatternCategories,
            typeclassNodesById: typeclassNodesById,
            typeclassNodesByLowerId: typeclassNodesByLowerId,
            typeclassClustersById: typeclassClustersById,
            typeclassAncestorsById: relations.ancestors,
            typeclassDescendantsById: relations.descendants,
            typeclassOrderedAncestorsById: relations.orderedAncestors,
            typeclassCompanionsById: relations.companions,
            typeclassClusterNodeCounts: relations.clusterCounts,
            typedHolesById: typedHolesById,
            typedHolesByRelatedTypeclass: typedHolesByRelatedTypeclass,
            typeclassLayoutsByFilter: typeclassLayoutsByFilter,
            precomputedTypeclassLayout: warmAllLayout ?? .empty,
            relatedTypeclassesByToken: relatedTypeclassesByToken,
            fpPatternsById: fpPatternsById,
            warnings: warnings
        )
    }

    private nonisolated static func buildTypeclassRelationIndices(
        graph: TypeclassGraphDataset,
        nodesById: [String: TypeclassNode]
    ) -> (
        ancestors: [String: Set<String>],
        descendants: [String: Set<String>],
        orderedAncestors: [String: [String]],
        companions: [String: Set<String>],
        clusterCounts: [String: Int]
    ) {
        // Precompute transitive ancestors, descendants, ordered ancestors, companions & cluster counts ONCE.
        var ancestorsById: [String: Set<String>] = [:]
        ancestorsById.reserveCapacity(graph.nodes.count)
        var descendantsById: [String: Set<String>] = [:]
        descendantsById.reserveCapacity(graph.nodes.count)
        var orderedAncestorsById: [String: [String]] = [:]
        orderedAncestorsById.reserveCapacity(graph.nodes.count)
        var companionsById: [String: Set<String>] = [:]
        companionsById.reserveCapacity(graph.nodes.count)
        var clusterNodeCounts: [String: Int] = [:]
        let orderedNodeIds = graph.nodes.map(\.id)

        for node in graph.nodes {
            clusterNodeCounts[node.cluster, default: 0] += 1
            companionsById[node.id] = Set(node.companions ?? [])

            var anc: Set<String> = []
            var queue = node.superclasses
            while let cur = queue.popLast() {
                if anc.insert(cur).inserted, let target = nodesById[cur] {
                    queue.append(contentsOf: target.superclasses)
                }
            }
            ancestorsById[node.id] = anc
            orderedAncestorsById[node.id] = anc.isEmpty ? [] : orderedNodeIds.filter { anc.contains($0) }

            var desc: Set<String> = []
            var dQueue = node.subclasses
            while let cur = dQueue.popLast() {
                if desc.insert(cur).inserted, let target = nodesById[cur] {
                    dQueue.append(contentsOf: target.subclasses)
                }
            }
            descendantsById[node.id] = desc
        }

        return (ancestorsById, descendantsById, orderedAncestorsById, companionsById, clusterNodeCounts)
    }

    private nonisolated static func collectWarmTypeclassLayouts(
        for graph: TypeclassGraphDataset
    ) -> (byFilter: [String: PrecomputedTypeclassLayout], allLayout: PrecomputedTypeclassLayout?) {
        var layoutsByFilter: [String: PrecomputedTypeclassLayout] = [:]
        let nodeCount = graph.nodes.count
        let edgeCount = graph.edges.count
        let warmAllLayout = TypeclassLayoutCache.shared.cachedLayout(
            forClusterFilter: "ALL",
            nodeCount: nodeCount,
            edgeCount: edgeCount
        )
        if let warmAllLayout {
            layoutsByFilter["ALL"] = warmAllLayout
        }
        for cluster in graph.clusters {
            if let warmCluster = TypeclassLayoutCache.shared.cachedLayout(
                forClusterFilter: cluster.id,
                nodeCount: nodeCount,
                edgeCount: edgeCount
            ) {
                layoutsByFilter[cluster.id] = warmCluster
            }
        }
        return (layoutsByFilter, warmAllLayout)
    }

    private func applySecondaryCorePayload(_ loaded: SecondaryCoreLoadPayload) {
        self.typeclassGraph = loaded.typeclassGraph
        self.fpPatterns = loaded.fpPatterns
        self.fpPatternCategories = loaded.fpPatternCategories
        self.precomputedTypeclassLayout = loaded.precomputedTypeclassLayout

        self.typeclassNodesById = loaded.typeclassNodesById
        self.typeclassNodesByLowerId = loaded.typeclassNodesByLowerId
        self.typeclassClustersById = loaded.typeclassClustersById
        self.typeclassAncestorsById = loaded.typeclassAncestorsById
        self.typeclassDescendantsById = loaded.typeclassDescendantsById
        self.typeclassOrderedAncestorsById = loaded.typeclassOrderedAncestorsById
        self.typeclassCompanionsById = loaded.typeclassCompanionsById
        self.typeclassClusterNodeCounts = loaded.typeclassClusterNodeCounts
        self.typedHolesById = loaded.typedHolesById
        self.typedHolesByRelatedTypeclass = loaded.typedHolesByRelatedTypeclass
        self.typeclassLayoutsByFilter = loaded.typeclassLayoutsByFilter
        self.relatedTypeclassesByToken = loaded.relatedTypeclassesByToken
        self.fpPatternsById = loaded.fpPatternsById

        if !loaded.warnings.isEmpty {
            self.loadWarnings.append(contentsOf: loaded.warnings)
        }
        self.isCoreSecondaryLoaded = true
    }

    /// Idempotent low-priority post-launch warm-up for heavy caches (`TypeclassLayoutCache` `"ALL"`
    /// & cluster layouts, active-fontScale Typed Holes syntax highlighting, and deferred 2.7 MB
    /// `hackage_index.json` + 13,336-entry `PreindexedHackageSearch`). Runs strictly off-main-thread
    /// at `.utility` QoS after calm settle delays so Ch.01 first-second scroll stays 120fps uncontested.
    public func prewarmFirstLaunchCaches(activeFontScale: ReaderFontScale? = nil) {
        if let activeFontScale {
            preferredPrewarmFontScale = activeFontScale
        }
        guard isCoreLoaded, isCoreSecondaryLoaded, !didScheduleFirstLaunchPrewarm else { return }
        didScheduleFirstLaunchPrewarm = true

        let resolvedFontScale = activeFontScale
            ?? preferredPrewarmFontScale
            ?? UserDefaults.standard.string(forKey: "haskell.readerFontScale").map(ReaderFontScale.fromStored)
            ?? .standard

        scheduleBackgroundTypeclassPrewarm(activeFontScale: resolvedFontScale)
        scheduleBackgroundHackagePrewarm()
    }

    private func scheduleBackgroundTypeclassPrewarm(activeFontScale: ReaderFontScale) {
        backgroundTypeclassPrewarmTask?.cancel()
        let dataset = self.typeclassGraph
        guard !dataset.nodes.isEmpty else { return }

        backgroundTypeclassPrewarmTask = Task(priority: .utility) { [weak self] in
            // Calm settle pause so Ch.01's initial launch frame gets 100% uncontested CPU & MainActor.
            try? await Task.sleep(nanoseconds: 160_000_000)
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

            // 4. Targeted Prewarm: build PreparedTypedHole ONLY for the user's active `fontScale`
            // (other font scales warm lazily on demand if the learner switches font scale).
            guard !Task.isCancelled, let self else { return }
            let key = Self.typedHoleCacheKey(isHighContrast: false, fontScale: activeFontScale)
            guard self.preparedTypedHolesByCacheKey[key] == nil else { return }

            let holes = dataset.typedHoles
            let built = await Task.detached(priority: .utility) {
                PreparedTypedHoleBuilder.buildAll(
                    holes: holes,
                    palette: .light,
                    fontScale: activeFontScale
                )
            }.value
            guard !Task.isCancelled else { return }

            self.preparedTypedHolesByCacheKey[key] = built
            self.preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
            self.preparedTypedHolesRevision &+= 1
        }
    }

    private func scheduleBackgroundHackagePrewarm() {
        guard !isHackageIndexLoaded, hackageIndexLoadTask == nil else { return }
        backgroundHackagePrewarmTask?.cancel()
        backgroundHackagePrewarmTask = Task(priority: .utility) { [weak self] in
            // Calm 0.9s settle pause after Frame-0 so Ch.01 first paint is uncontested while
            // ensuring full-index symbol taps resolve cleanly almost immediately after launch.
            try? await Task.sleep(nanoseconds: 900_000_000)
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
                let (indexByExactSymbol, indexByExactBucket, indexByLowerSymbol) = Self.buildIndexSymbolLookupMaps(
                    signatures: decoded.signatures
                )

                return HackageIndexLoadPayload(
                    dataset: decoded,
                    indexedSignatures: indexedSigs,
                    indexedPackages: indexedPkgs,
                    indexSignatureByExactSymbol: indexByExactSymbol,
                    indexSignaturesByExactSymbolBucket: indexByExactBucket,
                    indexSignatureByLowerSymbol: indexByLowerSymbol,
                    warnings: localWarnings
                )
            }.value

            guard let self else { return }
            self.hackageIndex = payload.dataset
            self.indexSignatureByExactSymbol = payload.indexSignatureByExactSymbol
            self.indexSignaturesByExactSymbolBucket = payload.indexSignaturesByExactSymbolBucket
            self.indexSignatureByLowerSymbol = payload.indexSignatureByLowerSymbol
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

    /// Instant O(N) search over the 62 curated `HackageSignature` items with true Hoogle
    /// α-equivalence, argument-order-independent (`flip`) matching, and substructure ranking.
    public nonisolated func searchCuratedSignatures(
        query: String,
        category: String = "ALL"
    ) -> [HackageSignature] {
        searchCuratedSignaturesWithTiers(query: query, category: category).items
    }

    /// Tier-aware curated search returning both ranked `HackageSignature` items and a map of
    /// non-`.standard` `HoogleMatchTier` badges (`α-等价` / `参数重排`) keyed by signature ID.
    public nonisolated func searchCuratedSignaturesWithTiers(
        query: String,
        category: String = "ALL"
    ) -> (items: [HackageSignature], matchTiersById: [String: HoogleMatchTier]) {
        let index = hackageSearchBox.snapshot()
        return index.searchCuratedSignaturesWithTiers(query: query, category: category)
    }

    /// Off-main-thread, cancellation-friendly search over all 13,336 `HackageIndexSignature` entries
    /// using `PreindexedHackageSearch` + `HoogleTypeCanonicalizer`.
    public nonisolated func searchIndexSignaturesAsync(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 60
    ) async -> (items: [HackageIndexSignature], totalCount: Int) {
        let result = await searchIndexSignaturesWithTiersAsync(
            query: query,
            package: package,
            kind: kind,
            limit: limit
        )
        return (result.items, result.totalCount)
    }

    /// Tier-aware off-main-thread Hoogle search over all 13,336 `HackageIndexSignature` entries
    /// returning ranked items, non-`.standard` `HoogleMatchTier` map by ID, and total match count.
    public nonisolated func searchIndexSignaturesWithTiersAsync(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 60
    ) async -> (items: [HackageIndexSignature], matchTiersById: [String: HoogleMatchTier], totalCount: Int) {
        guard !Task.isCancelled else { return ([], [:], 0) }
        let index = hackageSearchBox.snapshot()
        guard !index.indexSignatures.isEmpty else { return ([], [:], 0) }

        return await Task.detached(priority: .userInitiated) {
            index.searchIndexSignaturesWithTiers(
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

    /// Cached O(1) reverse cross-link lookup from a curated/index Hackage signature or package
    /// back to related Reader chapters.
    public func relatedChapters(forHackageId id: String, name: String) -> [Chapter] {
        if let direct = relatedChaptersByHackageId[id], !direct.isEmpty {
            return direct
        }

        let normalized = Self.normalizeReverseLookupKey(name)
        if !normalized.isEmpty, let byName = relatedChaptersByHackageToken[normalized], !byName.isEmpty {
            return byName
        }

        let tokens = Self.extractReverseLookupTokens(from: name)
        guard !tokens.isEmpty else { return [] }

        var seenIds: Set<Int> = []
        var matches: [Chapter] = []
        for token in tokens {
            guard let candidates = relatedChaptersByHackageToken[token] else { continue }
            for chapter in candidates where seenIds.insert(chapter.id).inserted {
                matches.append(chapter)
            }
        }
        matches.sort { $0.id < $1.id }
        return matches.count > 6 ? Array(matches.prefix(6)) : matches
    }

    /// Cached O(1) reverse cross-link lookup from a Hackage symbol, signature, or package name
    /// back to related Typeclass Graph nodes.
    public func relatedTypeclasses(forHackageQuery name: String) -> [TypeclassNode] {
        let normalized = Self.normalizeReverseLookupKey(name)
        if !normalized.isEmpty, let direct = relatedTypeclassesByToken[normalized], !direct.isEmpty {
            return direct
        }

        let tokens = Self.extractReverseLookupTokens(from: name)
        guard !tokens.isEmpty else { return [] }

        var seenIds: Set<String> = []
        var matched: [TypeclassNode] = []
        for token in tokens {
            guard let nodes = relatedTypeclassesByToken[token] else { continue }
            for node in nodes where seenIds.insert(node.id).inserted {
                matched.append(node)
                if matched.count >= 4 {
                    return matched
                }
            }
        }
        return matched
    }

    /// Returns the highest-priority exact-symbol full-index signature (Prelude > base > core > other).
    public func bestExactIndexSignature(for token: String) -> HackageIndexSignature? {
        if let direct = indexSignatureByExactSymbol[token] {
            return direct
        }
        let stripped = Self.stripOuterParens(token)
        if stripped != token, let byBare = indexSignatureByExactSymbol[stripped] {
            return byBare
        }
        return nil
    }

    private enum QualifiedTapLookupOutcome {
        case found(ReaderSymbolInspectionResult)
        case blocked
        case fallback
    }

    /// O(1) Tap-to-Inspect lookup across curated `hackageSignatures`, `typeclassGraph.nodes`,
    /// and loaded `hackageIndex.signatures` (supporting operators with/without parens, backtick infix,
    /// and module-disambiguated qualified names such as `M.fromList`, `T.toUpper`, `TIO.readFile`, `Gen.list`).
    @MainActor
    public func lookupSymbolForTap(_ rawToken: String) -> ReaderSymbolInspectionResult? {
        let trimmed = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // If user taps a symbol during the brief cold-launch prewarm window, trigger index loading immediately.
        if !isHackageIndexLoaded {
            Task { [weak self] in
                await self?.loadHackageIndexIfNeeded()
            }
        }

        // 0. Disambiguate qualified tokens (`M.fromList`, `Map.fromList`, `T.toUpper`, `TIO.readFile`, `Gen.list`, etc.)
        // against the exact-symbol index bucket and curated module metadata BEFORE bare symbol fallback.
        if let (qualifier, bare) = Self.splitQualifiedTapToken(trimmed) {
            switch lookupQualifiedSymbolForTap(qualifier: qualifier, bare: bare) {
            case .found(let result):
                return result
            case .blocked:
                return nil
            case .fallback:
                break
            }
        }

        let candidates = Self.normalizeTapTokenCandidates(trimmed)
        guard !candidates.isEmpty else { return nil }

        if let exact = lookupExactSymbolForTap(candidates: candidates) {
            return exact
        }
        return lookupCaseInsensitiveSymbolForTap(candidates: candidates)
    }

    private func primaryTypeclassIdForTap(token: String) -> String? {
        if let exact = typeclassNodesById[token] {
            return exact.id
        }
        let lower = token.lowercased()
        if let exactLower = typeclassNodesByLowerId[lower],
           Self.sharesLeadingCaseClass(token, exactLower.id) {
            return exactLower.id
        }
        // Avoid falsely binding `Data.Char.ord` to `Ord` typeclass while preserving methods like `show`, `==`, `compare`.
        if let related = relatedTypeclassesByToken[Self.normalizeReverseLookupKey(token)]?.first {
            if related.id.lowercased() == lower && !Self.sharesLeadingCaseClass(token, related.id) {
                let isDeclaredMethod = related.minimalDefinition.contains(token)
                    || related.coreSignature.contains("\(token) ::")
                if !isDeclaredMethod {
                    return nil
                }
            }
            return related.id
        }
        return nil
    }

    private nonisolated static func qualifiedModuleRank(_ moduleName: String, prefixes: [String]) -> Int? {
        for (idx, prefix) in prefixes.enumerated() {
            if moduleName == prefix {
                return idx * 2
            }
            if moduleName.hasPrefix(prefix + ".") {
                return idx * 2 + 1
            }
        }
        return nil
    }

    private nonisolated static func curatedModuleMatches(_ curatedModule: String, prefixes: [String]) -> Bool {
        for prefix in prefixes {
            if curatedModule == prefix
                || curatedModule.hasPrefix(prefix + " ")
                || curatedModule.hasPrefix(prefix + ".")
                || curatedModule.hasPrefix(prefix + "/")
                || curatedModule.contains(prefix) {
                return true
            }
        }
        return false
    }

    private func makeIndexInspectionResult(
        sig: HackageIndexSignature,
        curatedId: String?,
        typeclassId: String?
    ) -> ReaderSymbolInspectionResult {
        let doc = sig.docSummary?.trimmingCharacters(in: .whitespacesAndNewlines)
        let summary = (doc?.isEmpty == false) ? doc! : "\(sig.packageName) · \(sig.moduleName)"
        let signature = sig.typeSignature.isEmpty ? "\(sig.kind) \(sig.symbolName)" : sig.typeSignature
        return ReaderSymbolInspectionResult(
            symbol: sig.symbolName,
            moduleName: sig.moduleName,
            signature: signature,
            summary: summary,
            hackageCuratedId: curatedId,
            typeclassId: typeclassId,
            hackageIndexSignature: sig
        )
    }

    private func lookupQualifiedSymbolForTap(qualifier: String, bare: String) -> QualifiedTapLookupOutcome {
        let mappedPrefixes = Self.qualifiedModulePrefixMap[qualifier]
        let targetPrefixes = mappedPrefixes ?? [qualifier]
        let bareStripped = Self.stripOuterParens(bare)
        let lookupKeys = bareStripped == bare ? [bare] : [bare, bareStripped]

        var bestQualifiedIndexSig: HackageIndexSignature? = nil
        var bestMatchRank = Int.max
        for key in lookupKeys {
            if let bucket = indexSignaturesByExactSymbolBucket[key] {
                for sig in bucket {
                    if let rank = Self.qualifiedModuleRank(sig.moduleName, prefixes: targetPrefixes), rank < bestMatchRank {
                        bestMatchRank = rank
                        bestQualifiedIndexSig = sig
                        if rank == 0 { break }
                    }
                }
            }
            if bestMatchRank == 0 { break }
        }

        var matchingCurated: HackageSignature? = nil
        for key in lookupKeys {
            if let curatedBucket = curatedHackageByExactSymbolBucket[key],
               let hit = curatedBucket.first(where: { Self.curatedModuleMatches($0.module, prefixes: targetPrefixes) }) {
                matchingCurated = hit
                break
            }
        }

        if let sig = bestQualifiedIndexSig {
            let tcId: String? = {
                guard let candidateId = primaryTypeclassIdForTap(token: bare),
                      let tcNode = typeclassNodesById[candidateId],
                      tcNode.module.contains(sig.moduleName) || sig.moduleName == "Prelude" else {
                    return nil
                }
                return candidateId
            }()
            return .found(
                makeIndexInspectionResult(sig: sig, curatedId: matchingCurated?.id, typeclassId: tcId)
            )
        }

        if let curated = matchingCurated {
            let tcId = primaryTypeclassIdForTap(token: bare) ?? primaryTypeclassIdForTap(token: curated.name)
            return .found(
                ReaderSymbolInspectionResult(
                    symbol: bare,
                    moduleName: curated.module,
                    signature: curated.signature,
                    summary: curated.summary,
                    hackageCuratedId: curated.id,
                    typeclassId: tcId,
                    hackageIndexSignature: nil
                )
            )
        }

        // If qualifier is a known module alias (e.g. M/T/TIO/Gen/Range) and the full index is already loaded
        // without a matching symbol in that module, do NOT fall back to an unrelated module's bare symbol.
        if mappedPrefixes != nil && isHackageIndexLoaded {
            return .blocked
        }
        return .fallback
    }

    private func lookupExactSymbolForTap(candidates: [String]) -> ReaderSymbolInspectionResult? {
        // 1. Exact Typeclass match (e.g. Functor, Monad, Show, Eq, Ord, Foldable)
        // Always attaches `bestExactIndexSignature(for:)` so Show/Eq/Ord/Foldable get direct Hackage jump!
        for token in candidates {
            if let node = typeclassNodesById[token] {
                let curated = curatedHackageByExactSymbol[token]
                let indexSig = bestExactIndexSignature(for: token)
                let signatureText = node.coreSignature.trimmingCharacters(in: .whitespacesAndNewlines)
                return ReaderSymbolInspectionResult(
                    symbol: node.id,
                    moduleName: node.module,
                    signature: signatureText.isEmpty ? node.minimalDefinition : signatureText,
                    summary: node.intuition,
                    hackageCuratedId: curated?.id,
                    typeclassId: node.id,
                    hackageIndexSignature: indexSig
                )
            }
        }

        // 2. Exact curated Hackage match (e.g. map, fmap, <$>, >>=, foldr, foldl', pure, <*>, ., $)
        for token in candidates {
            if let sig = curatedHackageByExactSymbol[token] {
                let tcId = primaryTypeclassIdForTap(token: token) ?? primaryTypeclassIdForTap(token: sig.name)
                let indexSig = bestExactIndexSignature(for: token)
                return ReaderSymbolInspectionResult(
                    symbol: token,
                    moduleName: sig.module,
                    signature: sig.signature,
                    summary: sig.summary,
                    hackageCuratedId: sig.id,
                    typeclassId: tcId,
                    hackageIndexSignature: indexSig
                )
            }
        }

        // 3. Exact loaded Hackage full-index match (13,336 symbols, Prelude/base prioritized).
        // Never attach case-mismatched curated IDs (e.g. `Maybe` must NEVER wire to curated `maybe`).
        for token in candidates {
            if let sig = bestExactIndexSignature(for: token) {
                let tcId = primaryTypeclassIdForTap(token: token)
                return makeIndexInspectionResult(sig: sig, curatedId: nil, typeclassId: tcId)
            }
        }

        return nil
    }

    private func lookupCaseInsensitiveSymbolForTap(candidates: [String]) -> ReaderSymbolInspectionResult? {
        // 4. Same-case-class case-insensitive fallback ONLY (upper↔upper or lower↔lower).
        // Eliminates bogus local-var cards (`bs→BS`, `rs→RS`, `d1→D1`, `num→Num`).
        for token in candidates {
            let lower = token.lowercased()
            if let sig = curatedHackageByLowerSymbol[lower],
               Self.sharesLeadingCaseClass(token, sig.name) {
                let tcId = primaryTypeclassIdForTap(token: token) ?? primaryTypeclassIdForTap(token: sig.name)
                return ReaderSymbolInspectionResult(
                    symbol: token,
                    moduleName: sig.module,
                    signature: sig.signature,
                    summary: sig.summary,
                    hackageCuratedId: sig.id,
                    typeclassId: tcId,
                    hackageIndexSignature: bestExactIndexSignature(for: token)
                )
            }
            if let node = typeclassNodesByLowerId[lower],
               Self.sharesLeadingCaseClass(token, node.id) {
                let signatureText = node.coreSignature.trimmingCharacters(in: .whitespacesAndNewlines)
                return ReaderSymbolInspectionResult(
                    symbol: node.id,
                    moduleName: node.module,
                    signature: signatureText.isEmpty ? node.minimalDefinition : signatureText,
                    summary: node.intuition,
                    hackageCuratedId: curatedHackageByExactSymbol[node.id]?.id,
                    typeclassId: node.id,
                    hackageIndexSignature: bestExactIndexSignature(for: node.id)
                )
            }
            if let sig = indexSignatureByLowerSymbol[lower],
               Self.sharesLeadingCaseClass(token, Self.stripOuterParens(sig.symbolName)) {
                let tcId = primaryTypeclassIdForTap(token: token)
                return makeIndexInspectionResult(sig: sig, curatedId: nil, typeclassId: tcId)
            }
        }
        return nil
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
    /// Reads explicit `relatedReductionIds` from `animations_manifest.json` FIRST, falling back
    /// cleanly to keyword matching only when no explicit manifest entry claims `scenarioId`.
    public func conceptAnimations(forReductionScenarioId scenarioId: String) -> [AnimationManifestItem] {
        let lower = scenarioId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let explicit = conceptAnimationsByReductionId[lower], !explicit.isEmpty {
            return explicit
        }

        let ids: [String]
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
        let result = decodeResourceResult(resourceName, as: type, in: bundle)
        if let warning = result.warning {
            warnings.append(warning)
        }
        return result.value
    }

    private nonisolated static func decodeResourceResult<T: Decodable>(
        _ resourceName: String,
        as type: T.Type,
        in bundle: Bundle
    ) -> (value: T?, warning: String?) {
        guard let url = locateJSON(named: resourceName, in: bundle) else {
            return (nil, "Missing bundled dataset: \(resourceName).json")
        }

        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            return (try JSONDecoder().decode(T.self, from: data), nil)
        } catch {
            return (nil, "Failed to decode \(resourceName).json: \(error.localizedDescription)")
        }
    }

    // MARK: - Reverse Cross-Link Precomputation Helpers

    private nonisolated static func normalizeReverseLookupKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.count >= 2, trimmed.first == "(", trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty, !inner.contains(" ") {
                return inner
            }
        }
        return trimmed
    }

    private nonisolated static func extractReverseLookupTokens(from raw: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "(),/[]{}&;\""))
        var tokens: [String] = []
        var seen: Set<String> = []
        for piece in raw.lowercased().components(separatedBy: separators) {
            let cleaned = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { continue }
            if seen.insert(cleaned).inserted {
                tokens.append(cleaned)
            }
        }
        return tokens
    }

    private nonisolated static let qualifiedModulePrefixMap: [String: [String]] = [
        "M": ["Data.Map.Strict", "Data.Map", "Data.Map.Lazy"],
        "Map": ["Data.Map.Strict", "Data.Map", "Data.Map.Lazy"],
        "IM": ["Data.IntMap.Strict", "Data.IntMap", "Data.IntMap.Lazy"],
        "IntMap": ["Data.IntMap.Strict", "Data.IntMap", "Data.IntMap.Lazy"],
        "S": ["Data.Set"],
        "Set": ["Data.Set"],
        "IS": ["Data.IntSet"],
        "IntSet": ["Data.IntSet"],
        "Seq": ["Data.Sequence"],
        "T": ["Data.Text"],
        "TL": ["Data.Text.Lazy"],
        "TIO": ["Data.Text.IO"],
        "TLIO": ["Data.Text.Lazy.IO"],
        "TE": ["Data.Text.Encoding"],
        "BS": ["Data.ByteString"],
        "B": ["Data.ByteString"],
        "BL": ["Data.ByteString.Lazy"],
        "BSC": ["Data.ByteString.Char8"],
        "V": ["Data.Vector"],
        "VU": ["Data.Vector.Unboxed"],
        "VS": ["Data.Vector.Storable"],
        "L": ["Data.List"],
        "List": ["Data.List"],
        "NE": ["Data.List.NonEmpty"],
        "NonEmpty": ["Data.List.NonEmpty"],
        "C": ["Data.Char"],
        "Char": ["Data.Char"],
        "F": ["Data.Foldable"],
        "Foldable": ["Data.Foldable"],
        "Gen": ["Hedgehog.Gen"],
        "Range": ["Hedgehog.Range"],
        "QC": ["Test.QuickCheck"],
        "A": ["Data.Aeson"],
        "Aeson": ["Data.Aeson"],
        "STM": ["Control.Concurrent.STM"],
        "Async": ["Control.Concurrent.Async"],
    ]

    private nonisolated static func stripOuterParens(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2 && trimmed.first == "(" && trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty && !inner.contains(" ") {
                return inner
            }
        }
        return trimmed
    }

    private nonisolated static func sharesLeadingCaseClass(_ lhs: String, _ rhs: String) -> Bool {
        guard let lChar = lhs.first, let rChar = rhs.first else { return false }
        let lIsLetter = lChar.isLetter
        let rIsLetter = rChar.isLetter
        if !lIsLetter && !rIsLetter { return true }
        guard lIsLetter && rIsLetter else { return false }
        return lChar.isUppercase == rChar.isUppercase
    }

    private nonisolated static func splitQualifiedTapToken(_ raw: String) -> (qualifier: String, bare: String)? {
        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if working.count >= 2 && working.first == "`" && working.last == "`" {
            working = String(working.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        working = stripOuterParens(working)
        guard working.count > 2,
              let first = working.first,
              first.isUppercase,
              let dotIdx = working.lastIndex(of: "."),
              dotIdx > working.startIndex,
              dotIdx < working.index(before: working.endIndex) else {
            return nil
        }
        let qualifier = String(working[..<dotIdx])
        let bare = String(working[working.index(after: dotIdx)...])
        guard !qualifier.isEmpty, !bare.isEmpty else { return nil }
        return (qualifier, bare)
    }

    private nonisolated static func normalizeTapTokenCandidates(_ raw: String) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        func push(_ token: String) {
            let clean = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            if seen.insert(clean).inserted {
                result.append(clean)
            }
        }

        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        push(working)

        if working.count >= 2 && working.first == "`" && working.last == "`" {
            working = String(working.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            push(working)
        }
        let stripped = stripOuterParens(working)
        if stripped != working {
            push(stripped)
            working = stripped
        }
        // Handle qualified names like `Map.lookup` or `Data.Text.pack` (while keeping `.` operator intact)
        if working.count > 1, let dotIdx = working.lastIndex(of: "."), dotIdx < working.index(before: working.endIndex) {
            let suffix = String(working[working.index(after: dotIdx)...])
            if !suffix.isEmpty {
                push(suffix)
            }
        }
        return result
    }

    private nonisolated static func buildCuratedSymbolLookupMaps(
        signatures: [HackageSignature]
    ) -> (
        exact: [String: HackageSignature],
        exactBucket: [String: [HackageSignature]],
        lower: [String: HackageSignature]
    ) {
        var exact: [String: HackageSignature] = [:]
        var exactBucket: [String: [HackageSignature]] = [:]
        var exactBucketSeen: [String: Set<String>] = [:]
        var lower: [String: HackageSignature] = [:]
        exact.reserveCapacity(signatures.count * 2)
        exactBucket.reserveCapacity(signatures.count * 2)
        lower.reserveCapacity(signatures.count * 2)

        func register(_ token: String, sig: HackageSignature, overwrite: Bool = false) {
            let clean = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            if overwrite || exact[clean] == nil {
                exact[clean] = sig
            }
            if exactBucketSeen[clean, default: []].insert(sig.id).inserted {
                exactBucket[clean, default: []].append(sig)
            }
            let lc = clean.lowercased()
            if overwrite || lower[lc] == nil {
                lower[lc] = sig
            }
        }

        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "(),/"))
        for sig in signatures {
            let trimmedName = sig.name.trimmingCharacters(in: .whitespacesAndNewlines)
            register(trimmedName, sig: sig, overwrite: true)
            let stripped = stripOuterParens(trimmedName)
            if stripped != trimmedName {
                register(stripped, sig: sig, overwrite: true)
            }
            for piece in trimmedName.components(separatedBy: separators) {
                let clean = piece.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { continue }
                register(clean, sig: sig)
            }
        }

        return (exact, exactBucket, lower)
    }

    private nonisolated static func indexSymbolPriority(_ sig: HackageIndexSignature) -> Int {
        var score = 0
        if sig.packageName == "base" {
            score += 100
        } else if sig.packageName == "containers" || sig.packageName == "text" || sig.packageName == "mtl"
                    || sig.packageName == "transformers" || sig.packageName == "stm" || sig.packageName == "bytestring"
                    || sig.packageName == "vector" {
            score += 45
        }
        if sig.moduleName == "Prelude" {
            score += 60
        } else if sig.moduleName == "Data.List" || sig.moduleName == "Data.Maybe" || sig.moduleName == "Data.Either"
                    || sig.moduleName == "Control.Monad" || sig.moduleName == "Data.Foldable"
                    || sig.moduleName == "Data.Traversable" || sig.moduleName == "Control.Applicative" {
            score += 35
        }
        if sig.kind == "function" {
            score += 12
        } else if sig.kind == "class" || sig.kind == "typeclass" {
            score += 10
        }
        if !sig.typeSignature.isEmpty {
            score += 6
        }
        if let doc = sig.docSummary, !doc.isEmpty {
            score += 4
        }
        return score
    }

    private nonisolated static func buildIndexSymbolLookupMaps(
        signatures: [HackageIndexSignature]
    ) -> (
        exact: [String: HackageIndexSignature],
        exactBucket: [String: [HackageIndexSignature]],
        lower: [String: HackageIndexSignature]
    ) {
        var exact: [String: HackageIndexSignature] = [:]
        var exactScores: [String: Int] = [:]
        var exactBucketScored: [String: [(sig: HackageIndexSignature, score: Int)]] = [:]
        var lower: [String: HackageIndexSignature] = [:]
        var lowerScores: [String: Int] = [:]

        exact.reserveCapacity(min(signatures.count, 8192))
        exactBucketScored.reserveCapacity(min(signatures.count, 8192))
        lower.reserveCapacity(min(signatures.count, 8192))

        for sig in signatures {
            let name = sig.symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let priority = indexSymbolPriority(sig)

            var keys: [String] = [name]
            let stripped = stripOuterParens(name)
            if stripped != name {
                keys.append(stripped)
            }

            for key in keys {
                exactBucketScored[key, default: []].append((sig, priority))

                if let prev = exactScores[key] {
                    if priority > prev {
                        exact[key] = sig
                        exactScores[key] = priority
                    }
                } else {
                    exact[key] = sig
                    exactScores[key] = priority
                }

                let lc = key.lowercased()
                if let prev = lowerScores[lc] {
                    if priority > prev {
                        lower[lc] = sig
                        lowerScores[lc] = priority
                    }
                } else {
                    lower[lc] = sig
                    lowerScores[lc] = priority
                }
            }
        }

        var exactBucket: [String: [HackageIndexSignature]] = [:]
        exactBucket.reserveCapacity(exactBucketScored.count)
        for (key, list) in exactBucketScored {
            if list.count <= 1 {
                exactBucket[key] = list.map(\.sig)
            } else {
                exactBucket[key] = list
                    .sorted { lhs, rhs in
                        if lhs.score != rhs.score { return lhs.score > rhs.score }
                        return lhs.sig.moduleName.count < rhs.sig.moduleName.count
                    }
                    .map(\.sig)
            }
        }

        return (exact, exactBucket, lower)
    }

    private nonisolated static func buildHackageReverseChapterMaps(
        chapters: [Chapter],
        hackageSignaturesById: [String: HackageSignature]
    ) -> (byId: [String: [Chapter]], byToken: [String: [Chapter]]) {
        var byId: [String: [Chapter]] = [:]
        var byIdSeen: [String: Set<Int>] = [:]
        var byToken: [String: [Chapter]] = [:]
        var byTokenSeen: [String: Set<Int>] = [:]

        func appendChapter(_ chapter: Chapter, forToken token: String) {
            guard !token.isEmpty else { return }
            if byTokenSeen[token, default: []].insert(chapter.id).inserted {
                byToken[token, default: []].append(chapter)
            }
        }

        for chapter in chapters {
            for refId in chapter.hackageRefs {
                if byIdSeen[refId, default: []].insert(chapter.id).inserted {
                    byId[refId, default: []].append(chapter)
                }
                if let sig = hackageSignaturesById[refId] {
                    appendChapter(chapter, forToken: normalizeReverseLookupKey(sig.name))
                    for token in extractReverseLookupTokens(from: sig.name) where token.count >= 2 || token == "." || token == "$" {
                        appendChapter(chapter, forToken: token)
                    }
                }
            }
        }

        return (byId, byToken)
    }

    private nonisolated static func buildHackageReverseTypeclassMap(
        nodes: [TypeclassNode]
    ) -> [String: [TypeclassNode]] {
        let stopWords: Set<String> = [
            "class", "where", "minimal", "type", "data", "newtype", "forall", "constraint",
            "default", "deriving", "instance", "infix", "infixl", "infixr",
            "a", "b", "c", "d", "e", "f", "g", "k", "m", "p", "q", "r", "s", "t", "w", "x", "y", "z",
            "int", "bool", "char", "string", "maybe", "either", "io", "ordering",
            "->", "=>", "::", "|", "#", "-", "--", "{-#", "#-}", "."
        ]

        let nodesById = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        var map: [String: [TypeclassNode]] = [:]
        var seenPerToken: [String: Set<String>] = [:]

        func register(_ token: String, node: TypeclassNode) {
            let key = normalizeReverseLookupKey(token)
            guard !key.isEmpty, !stopWords.contains(key) else { return }
            if seenPerToken[key, default: []].insert(node.id).inserted {
                map[key, default: []].append(node)
            }
        }

        for node in nodes {
            register(node.id, node: node)

            // Parse symbols from `minimalDefinition` (e.g. `{-# MINIMAL pure, ((<*>) | liftA2) #-}`)
            for token in extractReverseLookupTokens(from: node.minimalDefinition) {
                register(token, node: node)
            }

            // Parse declared method names from lines containing `::` in `coreSignature`
            for line in node.coreSignature.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("class "), !trimmed.hasPrefix("--"),
                      let range = trimmed.range(of: "::") else { continue }
                let lhs = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                for token in extractReverseLookupTokens(from: lhs) {
                    register(token, node: node)
                }
            }
        }

        // High-signal package & combinator aliases so curated/index Hackage items cross-link cleanly
        let aliases: [(String, String)] = [
            ("join", "Monad"),
            ("liftm", "Monad"),
            ("filterm", "Monad"),
            ("foldm", "Monad"),
            ("<=<", "Monad"),
            (">=>", "Monad"),
            ("return", "Monad"),
            (">>", "Monad"),
            ("<$>", "Functor"),
            ("foldl", "Foldable"),
            ("foldl'", "Foldable"),
            ("foldr1", "Foldable"),
            ("foldl1", "Foldable"),
            ("reader", "MonadReader"),
            ("runreader", "MonadReader"),
            ("asks", "MonadReader"),
            ("state", "MonadState"),
            ("runstate", "MonadState"),
            ("modify", "MonadState"),
            ("modify'", "MonadState"),
            ("writer", "MonadWriter"),
            ("runwriter", "MonadWriter"),
            ("exceptt", "MonadError"),
            ("profunctors", "Profunctor"),
            ("bifunctors", "Bifunctor"),
            ("contravariant", "Contravariant"),
        ]
        for (token, nodeId) in aliases {
            if let node = nodesById[nodeId] {
                register(token, node: node)
            }
        }

        return map
    }
}

// MARK: - Private Payloads

private struct HackageIndexLoadPayload: Sendable {
    let dataset: HackageIndexDataset
    let indexedSignatures: [PreindexedHackageSearch.IndexSignatureEntry]
    let indexedPackages: [PreindexedHackageSearch.IndexPackageEntry]
    let indexSignatureByExactSymbol: [String: HackageIndexSignature]
    let indexSignaturesByExactSymbolBucket: [String: [HackageIndexSignature]]
    let indexSignatureByLowerSymbol: [String: HackageIndexSignature]
    let warnings: [String]
}

private struct PrimaryCoreLoadPayload: Sendable {
    let chapters: [Chapter]
    let chapterKnowledge: [ChapterKnowledge]
    let reductionScenarios: [ReductionScenario]
    let hackageSignatures: [HackageSignature]
    let animationsManifest: [AnimationManifestItem]
    let chapterStageGroups: [ChapterStageGroup]
    let hackageCuratedCategories: [String]
    let lottieAnimations: [AnimationManifestItem]
    let videoAnimations: [AnimationManifestItem]
    let chaptersById: [Int: Chapter]
    let knowledgeByChapterId: [Int: ChapterKnowledge]
    let reductionsById: [String: ReductionScenario]
    let hackageSignaturesById: [String: HackageSignature]
    let curatedHackageByExactSymbol: [String: HackageSignature]
    let curatedHackageByExactSymbolBucket: [String: [HackageSignature]]
    let curatedHackageByLowerSymbol: [String: HackageSignature]
    let relatedChaptersByHackageId: [String: [Chapter]]
    let relatedChaptersByHackageToken: [String: [Chapter]]
    let indexedCuratedSignatures: [PreindexedHackageSearch.CuratedEntry]
    let animationsById: [String: AnimationManifestItem]
    let animationsByChapterId: [Int: [AnimationManifestItem]]
    let conceptAnimationsByChapterId: [Int: [AnimationManifestItem]]
    let conceptAnimationsByReductionId: [String: [AnimationManifestItem]]
    let warnings: [String]
}

private struct SecondaryCoreLoadPayload: Sendable {
    let typeclassGraph: TypeclassGraphDataset
    let fpPatterns: [FPPatternItem]
    let fpPatternCategories: [String]
    let typeclassNodesById: [String: TypeclassNode]
    let typeclassNodesByLowerId: [String: TypeclassNode]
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
    let relatedTypeclassesByToken: [String: [TypeclassNode]]
    let fpPatternsById: [String: FPPatternItem]
    let warnings: [String]
}
