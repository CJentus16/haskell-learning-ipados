import Foundation
import Observation

// MARK: - Pre-Grouped Chapter Stage

public struct ChapterStageGroup: Identifiable, Hashable, Sendable {
    public let stage: String
    public let stageLabel: String
    public let chapters: [Chapter]

    public var id: String { stage }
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

    // Fast O(1) lookup caches rebuilt off-main-thread
    @ObservationIgnored private var chaptersById: [Int: Chapter] = [:]
    @ObservationIgnored private var knowledgeByChapterId: [Int: ChapterKnowledge] = [:]
    @ObservationIgnored private var reductionsById: [String: ReductionScenario] = [:]
    @ObservationIgnored private var typeclassNodesById: [String: TypeclassNode] = [:]
    @ObservationIgnored private var typeclassClustersById: [String: TypeclassCluster] = [:]
    @ObservationIgnored private var typeclassAncestorsById: [String: Set<String>] = [:]
    @ObservationIgnored private var typeclassDescendantsById: [String: Set<String>] = [:]
    @ObservationIgnored private var typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout] = [:]
    @ObservationIgnored private var hackageSignaturesById: [String: HackageSignature] = [:]
    @ObservationIgnored private var fpPatternsById: [String: FPPatternItem] = [:]
    @ObservationIgnored private var animationsById: [String: AnimationManifestItem] = [:]
    @ObservationIgnored private var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var preparedTypedHolesByCacheKey: [String: [PreparedTypedHole]] = [:]
    @ObservationIgnored private var preparedTypedHolesMapByCacheKey: [String: [String: PreparedTypedHole]] = [:]

    // Background-built lowercased search indexes for large Hackage catalog
    @ObservationIgnored private var indexedHackageSignatures: [IndexedHackageSignature] = []
    @ObservationIgnored private var indexedHackagePackages: [IndexedHackagePackage] = []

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

            // Precompute transitive ancestors & descendants for every typeclass node
            var ancestorsById: [String: Set<String>] = [:]
            var descendantsById: [String: Set<String>] = [:]
            for node in typeclassGraph.nodes {
                var anc: Set<String> = []
                var queue = node.superclasses
                while let cur = queue.popLast() {
                    if anc.insert(cur).inserted, let target = typeclassNodesById[cur] {
                        queue.append(contentsOf: target.superclasses)
                    }
                }
                ancestorsById[node.id] = anc

                var desc: Set<String> = []
                var dQueue = node.subclasses
                while let cur = dQueue.popLast() {
                    if desc.insert(cur).inserted, let target = typeclassNodesById[cur] {
                        dQueue.append(contentsOf: target.subclasses)
                    }
                }
                descendantsById[node.id] = desc
            }

            // Precompute Sugiyama DAG layouts for ALL and every individual cluster ONCE off-main-thread
            var typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout] = [:]
            let fullLayout = TypeclassLayoutEngine.compute(dataset: typeclassGraph, clusterFilter: "ALL")
            typeclassLayoutsByFilter["ALL"] = fullLayout
            for cluster in typeclassGraph.clusters {
                typeclassLayoutsByFilter[cluster.id] = TypeclassLayoutEngine.compute(
                    dataset: typeclassGraph,
                    clusterFilter: cluster.id
                )
            }

            // Curated Hackage categories
            let preferredOrder = ["function", "typeclass", "foldable", "monad", "containers", "text", "concurrency"]
            let existingCats = Set(hackageSignatures.map { $0.category })
            let orderedCats = preferredOrder.filter { existingCats.contains($0) }
            let remainingCats = existingCats.subtracting(orderedCats).sorted()
            let hackageCuratedCategories = orderedCats + remainingCats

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

            // Pre-warm ALL Typed Holes syntax highlighting & inline markdown ONCE off-main-thread
            // across Compact/Standard/Large using Light/Dark theme-invariant dynamic AttributedStrings.
            // Toggling 柔白 ↔ 墨夜 requires ZERO cache eviction and ZERO re-prewarming!
            var preparedTypedHolesByCacheKey: [String: [PreparedTypedHole]] = [:]
            var preparedTypedHolesMapByCacheKey: [String: [String: PreparedTypedHole]] = [:]
            for scale in ReaderFontScale.allCases {
                let key = Self.typedHoleCacheKey(isHighContrast: false, fontScale: scale)
                let built = PreparedTypedHoleBuilder.buildAll(
                    holes: typeclassGraph.typedHoles,
                    palette: .light,
                    fontScale: scale
                )
                preparedTypedHolesByCacheKey[key] = built
                preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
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
                typeclassLayoutsByFilter: typeclassLayoutsByFilter,
                precomputedTypeclassLayout: fullLayout,
                hackageSignaturesById: hackageSignaturesById,
                fpPatternsById: fpPatternsById,
                animationsById: animationsById,
                animationsByChapterId: animationsByChapterId,
                conceptAnimationsByChapterId: conceptAnimationsByChapterId,
                preparedTypedHolesByCacheKey: preparedTypedHolesByCacheKey,
                preparedTypedHolesMapByCacheKey: preparedTypedHolesMapByCacheKey,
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
        self.typeclassLayoutsByFilter = loaded.typeclassLayoutsByFilter
        self.hackageSignaturesById = loaded.hackageSignaturesById
        self.fpPatternsById = loaded.fpPatternsById
        self.animationsById = loaded.animationsById
        self.animationsByChapterId = loaded.animationsByChapterId
        self.conceptAnimationsByChapterId = loaded.conceptAnimationsByChapterId
        self.preparedTypedHolesByCacheKey = loaded.preparedTypedHolesByCacheKey
        self.preparedTypedHolesMapByCacheKey = loaded.preparedTypedHolesMapByCacheKey

        self.loadWarnings = loaded.warnings
        self.isCoreLoaded = true
    }

    public func loadHackageIndexIfNeeded() async {
        guard !isHackageIndexLoaded, !isLoadingHackageIndex else { return }
        isLoadingHackageIndex = true
        defer { isLoadingHackageIndex = false }

        let targetBundle = self.bundle

        let payload = await Task.detached(priority: .utility) { () -> HackageIndexLoadPayload in
            var localWarnings: [String] = []
            let decoded = Self.decodeResource(
                "hackage_index",
                as: HackageIndexDataset.self,
                in: targetBundle,
                warnings: &localWarnings
            ) ?? .empty

            let indexedSigs = decoded.signatures.map { sig in
                IndexedHackageSignature(
                    item: sig,
                    kindLower: sig.kind.lowercased(),
                    searchText: "\(sig.symbolName) \(sig.typeSignature) \(sig.moduleName) \(sig.packageName) \(sig.docSummary ?? "")".lowercased()
                )
            }
            let indexedPkgs = decoded.packages.map { pkg in
                IndexedHackagePackage(
                    item: pkg,
                    categoryLower: pkg.category.lowercased(),
                    searchText: "\(pkg.name) \(pkg.synopsis) \(pkg.category)".lowercased()
                )
            }

            return HackageIndexLoadPayload(
                dataset: decoded,
                indexedSignatures: indexedSigs,
                indexedPackages: indexedPkgs,
                warnings: localWarnings
            )
        }.value

        self.hackageIndex = payload.dataset
        self.indexedHackageSignatures = payload.indexedSignatures
        self.indexedHackagePackages = payload.indexedPackages
        if !payload.warnings.isEmpty {
            self.loadWarnings.append(contentsOf: payload.warnings)
        }
        self.isHackageIndexLoaded = true
    }

    // MARK: - Fast Off-Main-Thread Hackage Search

    public func searchHackageSignatures(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 100
    ) async -> (matches: [HackageIndexSignature], totalCount: Int) {
        let entries = indexedHackageSignatures
        guard !entries.isEmpty else { return ([], 0) }
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedKind = kind == "ALL" ? "ALL" : kind.lowercased()

        return await Task.detached(priority: .userInitiated) {
            var results: [HackageIndexSignature] = []
            results.reserveCapacity(min(limit, 128))
            var total = 0

            for entry in entries {
                if package != "ALL" && entry.item.packageName != package { continue }
                if normalizedKind != "ALL" && entry.kindLower != normalizedKind { continue }
                if !normalizedQuery.isEmpty && !entry.searchText.contains(normalizedQuery) { continue }
                total += 1
                if results.count < limit {
                    results.append(entry.item)
                }
            }
            return (results, total)
        }.value
    }

    public func searchHackagePackages(
        query: String,
        category: String = "ALL",
        limit: Int = 100
    ) async -> (matches: [HackageIndexPackage], totalCount: Int) {
        let entries = indexedHackagePackages
        guard !entries.isEmpty else { return ([], 0) }
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedCategory = category == "ALL" ? "ALL" : category.lowercased()

        return await Task.detached(priority: .userInitiated) {
            var results: [HackageIndexPackage] = []
            results.reserveCapacity(min(limit, 128))
            var total = 0

            for entry in entries {
                if normalizedCategory != "ALL" && !entry.categoryLower.contains(normalizedCategory) { continue }
                if !normalizedQuery.isEmpty && !entry.searchText.contains(normalizedQuery) { continue }
                total += 1
                if results.count < limit {
                    results.append(entry.item)
                }
            }
            return (results, total)
        }.value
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

    /// O(1) lookup for precomputed Typeclass DAG geometry (0ms tab switch & cluster filter switch).
    public func precomputedTypeclassLayout(forClusterFilter filter: String) -> PrecomputedTypeclassLayout {
        if let hit = typeclassLayoutsByFilter[filter] {
            return hit
        }
        return filter == "ALL" ? precomputedTypeclassLayout : TypeclassLayoutEngine.compute(dataset: typeclassGraph, clusterFilter: filter)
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
        fontScale: ReaderFontScale
    ) async {
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        guard preparedTypedHolesByCacheKey[key] == nil else { return }
        let holes = typeclassGraph.typedHoles
        guard !holes.isEmpty else { return }

        let palette = EditorialPalette.forTheme(.light, highContrast: isHighContrast)
        let built = await Task.detached(priority: .userInitiated) {
            PreparedTypedHoleBuilder.buildAll(holes: holes, palette: palette, fontScale: fontScale)
        }.value

        preparedTypedHolesByCacheKey[key] = built
        preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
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

// MARK: - Private Payloads

private struct IndexedHackageSignature: Sendable {
    let item: HackageIndexSignature
    let kindLower: String
    let searchText: String
}

private struct IndexedHackagePackage: Sendable {
    let item: HackageIndexPackage
    let categoryLower: String
    let searchText: String
}

private struct HackageIndexLoadPayload: Sendable {
    let dataset: HackageIndexDataset
    let indexedSignatures: [IndexedHackageSignature]
    let indexedPackages: [IndexedHackagePackage]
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
    let typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout]
    let precomputedTypeclassLayout: PrecomputedTypeclassLayout
    let hackageSignaturesById: [String: HackageSignature]
    let fpPatternsById: [String: FPPatternItem]
    let animationsById: [String: AnimationManifestItem]
    let animationsByChapterId: [Int: [AnimationManifestItem]]
    let conceptAnimationsByChapterId: [Int: [AnimationManifestItem]]
    let preparedTypedHolesByCacheKey: [String: [PreparedTypedHole]]
    let preparedTypedHolesMapByCacheKey: [String: [String: PreparedTypedHole]]
    let warnings: [String]
}
