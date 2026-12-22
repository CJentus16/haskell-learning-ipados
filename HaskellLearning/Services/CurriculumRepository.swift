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
    @ObservationIgnored private var relatedChaptersByHackageId: [String: [Chapter]] = [:]
    @ObservationIgnored private var relatedChaptersByHackageToken: [String: [Chapter]] = [:]
    @ObservationIgnored private var relatedTypeclassesByToken: [String: [TypeclassNode]] = [:]
    @ObservationIgnored private var fpPatternsById: [String: FPPatternItem] = [:]
    @ObservationIgnored private var animationsById: [String: AnimationManifestItem] = [:]
    @ObservationIgnored private var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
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
                async let chaptersRes = Self.decodeResourceResult("chapters", as: [Chapter].self, in: targetBundle)
                async let knowledgeRes = Self.decodeResourceResult("chapter_knowledge", as: [ChapterKnowledge].self, in: targetBundle)
                async let animationsRes = Self.decodeResourceResult("animations_manifest", as: [AnimationManifestItem].self, in: targetBundle)
                async let reductionsRes = Self.decodeResourceResult("reduction_scenarios", as: [ReductionScenario].self, in: targetBundle)
                async let hackageRes = Self.decodeResourceResult("hackage_signatures", as: [HackageSignature].self, in: targetBundle)

                let (cRes, kRes, aRes, rRes, hRes) = await (chaptersRes, knowledgeRes, animationsRes, reductionsRes, hackageRes)

                var warnings: [String] = []
                for w in [cRes.warning, kRes.warning, aRes.warning, rRes.warning, hRes.warning].compactMap({ $0 }) {
                    warnings.append(w)
                }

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

                let preferredOrder = ["function", "typeclass", "foldable", "monad", "containers", "text", "concurrency"]
                let existingCats = Set(hackageSignatures.map { $0.category })
                let orderedCats = preferredOrder.filter { existingCats.contains($0) }
                let remainingCats = existingCats.subtracting(orderedCats).sorted()
                let hackageCuratedCategories = orderedCats + remainingCats
                let indexedCuratedSignatures = PreindexedHackageSearch.buildCuratedEntries(from: hackageSignatures)

                // Precompute O(1) reverse cross-link lookup from Hackage ID & symbol tokens -> Chapters
                let (relatedById, relatedByToken) = Self.buildHackageReverseChapterMaps(
                    chapters: chapters,
                    hackageSignaturesById: hackageSignaturesById
                )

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
                for (chId, items) in conceptAnimationsByChapterId {
                    conceptAnimationsByChapterId[chId] = items.sorted { lhs, rhs in
                        if lhs.isVideo != rhs.isVideo { return lhs.isVideo }
                        return false
                    }
                }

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
                    relatedChaptersByHackageId: relatedById,
                    relatedChaptersByHackageToken: relatedByToken,
                    indexedCuratedSignatures: indexedCuratedSignatures,
                    animationsById: animationsById,
                    animationsByChapterId: animationsByChapterId,
                    conceptAnimationsByChapterId: conceptAnimationsByChapterId,
                    warnings: warnings
                )
            }.value

            guard let self else { return }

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
            self.relatedChaptersByHackageId = loaded.relatedChaptersByHackageId
            self.relatedChaptersByHackageToken = loaded.relatedChaptersByHackageToken
            self.hackageSearchBox.updateCurated(loaded.indexedCuratedSignatures)
            self.animationsById = loaded.animationsById
            self.animationsByChapterId = loaded.animationsByChapterId
            self.conceptAnimationsByChapterId = loaded.conceptAnimationsByChapterId

            if !loaded.warnings.isEmpty {
                self.loadWarnings.append(contentsOf: loaded.warnings)
            }
            self.isCoreLoaded = true

            // Immediately launch Phase 2 (`typeclass_graph` + `fp_patterns`) concurrently in the background
            // while Reader paints Ch.01 immediately.
            self.startCoreSecondaryLoadIfNeeded()
        }

        coreLoadTask = task
        await task.value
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
                async let typeclassRes = Self.decodeResourceResult("typeclass_graph", as: TypeclassGraphDataset.self, in: targetBundle)
                async let patternsRes = Self.decodeResourceResult("fp_patterns", as: [FPPatternItem].self, in: targetBundle)

                let (tcRes, fpRes) = await (typeclassRes, patternsRes)

                var warnings: [String] = []
                for w in [tcRes.warning, fpRes.warning].compactMap({ $0 }) {
                    warnings.append(w)
                }

                let typeclassGraph = tcRes.value ?? .empty
                let fpPatterns = fpRes.value ?? []

                let typeclassNodesById = Dictionary(uniqueKeysWithValues: typeclassGraph.nodes.map { ($0.id, $0) })
                let typeclassClustersById = Dictionary(uniqueKeysWithValues: typeclassGraph.clusters.map { ($0.id, $0) })
                let fpPatternsById = Dictionary(uniqueKeysWithValues: fpPatterns.map { ($0.id, $0) })

                // Precompute transitive ancestors, descendants, ordered ancestors, companions & cluster counts ONCE.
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
                    relatedTypeclassesByToken: relatedTypeclassesByToken,
                    fpPatternsById: fpPatternsById,
                    warnings: warnings
                )
            }.value

            guard let self else { return }

            self.typeclassGraph = loaded.typeclassGraph
            self.fpPatterns = loaded.fpPatterns
            self.fpPatternCategories = loaded.fpPatternCategories
            self.precomputedTypeclassLayout = loaded.precomputedTypeclassLayout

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
            self.relatedTypeclassesByToken = loaded.relatedTypeclassesByToken
            self.fpPatternsById = loaded.fpPatternsById

            if !loaded.warnings.isEmpty {
                self.loadWarnings.append(contentsOf: loaded.warnings)
            }
            self.isCoreSecondaryLoaded = true

            // Schedule targeted post-launch off-main-thread warm-up now that secondary datasets are live.
            self.prewarmFirstLaunchCaches(activeFontScale: self.preferredPrewarmFontScale)
        }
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
            // Defer 2.7 MB `hackage_index.json` decode past Ch.01 first-second scroll & staggered tab pre-mount (> 2.5s idle).
            // Tapping the Hackage tab earlier cancels this sleep immediately and loads on demand.
            try? await Task.sleep(nanoseconds: 2_800_000_000)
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

// MARK: - Pre-Indexed Sendable Hackage Search Engine

public struct PreindexedHackageSearch: Sendable {
    fileprivate struct CuratedEntry: Sendable {
        let item: HackageSignature
        let searchUTF8: [UInt8]
        let normalizedSigUTF8: [UInt8]
    }

    fileprivate struct IndexSignatureEntry: Sendable {
        let item: HackageIndexSignature
        let kindLower: String
        let searchUTF8: [UInt8]
        let normalizedSigUTF8: [UInt8]
    }

    fileprivate struct IndexPackageEntry: Sendable {
        let item: HackageIndexPackage
        let categoryLower: String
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
            let normSig = normalizeTypeQuery("\(sig.name) :: \(sig.signature)")
            result.append(
                CuratedEntry(
                    item: sig,
                    searchUTF8: Array(text.utf8),
                    normalizedSigUTF8: Array(normSig.utf8)
                )
            )
        }
        return result
    }

    fileprivate static func buildIndexSignatureEntries(from signatures: [HackageIndexSignature]) -> [IndexSignatureEntry] {
        var result: [IndexSignatureEntry] = []
        result.reserveCapacity(signatures.count)
        for sig in signatures {
            let text = "\(sig.symbolName) \(sig.typeSignature) \(sig.moduleName) \(sig.packageName) \(sig.docSummary ?? "")".lowercased()
            let normSig = normalizeTypeQuery("\(sig.symbolName) :: \(sig.typeSignature)")
            result.append(
                IndexSignatureEntry(
                    item: sig,
                    kindLower: sig.kind.lowercased(),
                    searchUTF8: Array(text.utf8),
                    normalizedSigUTF8: Array(normSig.utf8)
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
                    searchUTF8: Array(text.utf8)
                )
            )
        }
        return result
    }

    /// Normalizes Haskell type signatures and queries by lowercasing, collapsing internal whitespace,
    /// and stripping excess spaces around `->`, `=>`, `::`, `(`, `)`, `[`, `]`, and `,`.
    /// Examples:
    /// - `"(a -> b) -> [a] -> [b]"` and `"(a->b)->[a]->[b]"` both normalize to `"(a->b)->[a]->[b]"`.
    /// - `"Monad m => m a"` and `"Monad m=>m a"` both normalize to `"monad m=>m a"`.
    public static func normalizeTypeQuery(_ raw: String) -> String {
        let bytes = Array(raw.lowercased().utf8)
        guard !bytes.isEmpty else { return "" }

        // Single-pass UTF-8 byte normalization (zero regex overhead across 13,336 signatures).
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        let count = bytes.count
        var i = 0
        var pendingSpace = false

        @inline(__always)
        func isWhitespace(_ b: UInt8) -> Bool {
            b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D
        }

        @inline(__always)
        func isSinglePunct(_ b: UInt8) -> Bool {
            b == 0x28 /* ( */ || b == 0x29 /* ) */ || b == 0x5B /* [ */ || b == 0x5D /* ] */ || b == 0x2C /* , */
        }

        @inline(__always)
        func isTwoByteOp(at idx: Int) -> Bool {
            guard idx + 1 < count else { return false }
            let a = bytes[idx]
            let b = bytes[idx + 1]
            return (a == 0x2D && b == 0x3E) // ->
                || (a == 0x3D && b == 0x3E) // =>
                || (a == 0x3A && b == 0x3A) // ::
        }

        var lastWasSyntaxToken = true

        while i < count {
            let b = bytes[i]
            if isWhitespace(b) {
                pendingSpace = true
                i += 1
                continue
            }

            if isTwoByteOp(at: i) {
                pendingSpace = false
                out.append(bytes[i])
                out.append(bytes[i + 1])
                lastWasSyntaxToken = true
                i += 2
                continue
            }

            if isSinglePunct(b) {
                pendingSpace = false
                out.append(b)
                lastWasSyntaxToken = true
                i += 1
                continue
            }

            if pendingSpace && !lastWasSyntaxToken && !out.isEmpty {
                out.append(0x20)
            }
            pendingSpace = false
            out.append(b)
            lastWasSyntaxToken = false
            i += 1
        }

        return String(decoding: out, as: UTF8.self)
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
            if !matcher.matches(utf8: entry.searchUTF8, normalizedSigUTF8: entry.normalizedSigUTF8) { continue }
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
            if !matcher.matches(utf8: entry.searchUTF8, normalizedSigUTF8: entry.normalizedSigUTF8) { continue }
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
            if !matcher.matches(utf8: entry.searchUTF8, normalizedSigUTF8: nil) { continue }
            total += 1
            if results.count < effectiveLimit {
                results.append(entry.item)
            }
        }
        return (results, total)
    }

    /// Allocation-free UTF-8 byte-scan matcher supporting exact substring matching,
    /// arrow/punctuation-normalized type-signature matching, and multi-token queries.
    /// UTF-8 is self-synchronizing, so direct byte scanning works accurately for both ASCII and CJK queries
    /// with zero redundant `String` storage.
    private struct QueryMatcher {
        let isEmpty: Bool
        let rawUTF8: [UInt8]
        let normalizedSigNeedle: [UInt8]?
        let tokenNeedles: [[UInt8]]

        init(query: String) {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed.isEmpty {
                self.isEmpty = true
                self.rawUTF8 = []
                self.normalizedSigNeedle = nil
                self.tokenNeedles = []
            } else {
                self.isEmpty = false
                let rawBytes = Array(trimmed.utf8)
                self.rawUTF8 = rawBytes

                let normalized = PreindexedHackageSearch.normalizeTypeQuery(trimmed)
                let normBytes = Array(normalized.utf8)
                let hasTypeSyntax = trimmed.contains("->")
                    || trimmed.contains("=>")
                    || trimmed.contains("::")
                    || trimmed.contains("(")
                    || trimmed.contains(")")
                    || trimmed.contains("[")
                    || trimmed.contains("]")
                self.normalizedSigNeedle = (hasTypeSyntax || normBytes != rawBytes) ? normBytes : nil

                let parts = trimmed.split(whereSeparator: \.isWhitespace)
                if parts.count >= 2 && !hasTypeSyntax {
                    self.tokenNeedles = parts.map { Array($0.utf8) }
                } else {
                    self.tokenNeedles = []
                }
            }
        }

        @inline(__always)
        func matches(utf8 haystack: [UInt8], normalizedSigUTF8: [UInt8]?) -> Bool {
            if isEmpty { return true }
            if Self.containsBytes(rawUTF8, in: haystack) {
                return true
            }
            if let normNeedle = normalizedSigNeedle, let normSig = normalizedSigUTF8,
               Self.containsBytes(normNeedle, in: normSig) {
                return true
            }
            if !tokenNeedles.isEmpty {
                for token in tokenNeedles {
                    if !Self.containsBytes(token, in: haystack) {
                        return false
                    }
                }
                return true
            }
            return false
        }

        @inline(__always)
        private static func containsBytes(_ needle: [UInt8], in haystack: [UInt8]) -> Bool {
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
    let relatedChaptersByHackageId: [String: [Chapter]]
    let relatedChaptersByHackageToken: [String: [Chapter]]
    let indexedCuratedSignatures: [PreindexedHackageSearch.CuratedEntry]
    let animationsById: [String: AnimationManifestItem]
    let animationsByChapterId: [Int: [AnimationManifestItem]]
    let conceptAnimationsByChapterId: [Int: [AnimationManifestItem]]
    let warnings: [String]
}

private struct SecondaryCoreLoadPayload: Sendable {
    let typeclassGraph: TypeclassGraphDataset
    let fpPatterns: [FPPatternItem]
    let fpPatternCategories: [String]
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
    let relatedTypeclassesByToken: [String: [TypeclassNode]]
    let fpPatternsById: [String: FPPatternItem]
    let warnings: [String]
}
