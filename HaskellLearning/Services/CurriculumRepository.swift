import Foundation
import Observation

// MARK: - Curriculum Repository

@MainActor
@Observable
public final class CurriculumRepository {
    // Core eagerly loaded datasets
    public private(set) var chapters: [Chapter] = []
    public private(set) var chapterKnowledge: [ChapterKnowledge] = []
    public private(set) var reductionScenarios: [ReductionScenario] = []
    public private(set) var typeclassGraph: TypeclassGraphDataset = .empty
    public private(set) var hackageSignatures: [HackageSignature] = []
    public private(set) var h99Dataset: H99Dataset = .empty
    public private(set) var fpPatterns: [FPPatternItem] = []
    public private(set) var flashcards: [FlashcardItem] = []
    public private(set) var animationsManifest: [AnimationManifestItem] = []

    // Lazily loaded large index (~2.8 MB)
    public private(set) var hackageIndex: HackageIndexDataset = .empty

    // Loading status
    public private(set) var isCoreLoaded: Bool = false
    public private(set) var isLoadingCore: Bool = false
    public private(set) var isHackageIndexLoaded: Bool = false
    public private(set) var isLoadingHackageIndex: Bool = false
    public private(set) var loadWarnings: [String] = []

    // Fast O(1) lookup caches rebuilt once after core load
    private var chaptersById: [Int: Chapter] = [:]
    private var knowledgeByChapterId: [Int: ChapterKnowledge] = [:]
    private var reductionsById: [String: ReductionScenario] = [:]
    private var typeclassNodesById: [String: TypeclassNode] = [:]
    private var hackageSignaturesById: [String: HackageSignature] = [:]
    private var h99ProblemsById: [String: H99Problem] = [:]
    private var animationsById: [String: AnimationManifestItem] = [:]

    private let bundle: Bundle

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

            let chapters: [Chapter] = Self.decodeResource(
                "chapters",
                as: [Chapter].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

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

            let h99Dataset: H99Dataset = Self.decodeResource(
                "h99_problems",
                as: H99Dataset.self,
                in: targetBundle,
                warnings: &warnings
            ) ?? .empty

            let fpPatterns: [FPPatternItem] = Self.decodeResource(
                "fp_patterns",
                as: [FPPatternItem].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

            let flashcards: [FlashcardItem] = Self.decodeResource(
                "flashcards",
                as: [FlashcardItem].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

            let animationsManifest: [AnimationManifestItem] = Self.decodeResource(
                "animations_manifest",
                as: [AnimationManifestItem].self,
                in: targetBundle,
                warnings: &warnings
            ) ?? []

            return CoreLoadPayload(
                chapters: chapters.sorted { $0.id < $1.id },
                chapterKnowledge: knowledge,
                reductionScenarios: reductions,
                typeclassGraph: typeclassGraph,
                hackageSignatures: hackageSignatures,
                h99Dataset: h99Dataset,
                fpPatterns: fpPatterns,
                flashcards: flashcards,
                animationsManifest: animationsManifest,
                warnings: warnings
            )
        }.value

        self.chapters = loaded.chapters
        self.chapterKnowledge = loaded.chapterKnowledge
        self.reductionScenarios = loaded.reductionScenarios
        self.typeclassGraph = loaded.typeclassGraph
        self.hackageSignatures = loaded.hackageSignatures
        self.h99Dataset = loaded.h99Dataset
        self.fpPatterns = loaded.fpPatterns
        self.flashcards = loaded.flashcards
        self.animationsManifest = loaded.animationsManifest
        self.loadWarnings = loaded.warnings

        rebuildLookupIndexes()
        self.isCoreLoaded = true
    }

    public func loadHackageIndexIfNeeded() async {
        guard !isHackageIndexLoaded, !isLoadingHackageIndex else { return }
        isLoadingHackageIndex = true
        defer { isLoadingHackageIndex = false }

        let targetBundle = self.bundle

        let (dataset, warnings) = await Task.detached(priority: .utility) { () -> (HackageIndexDataset, [String]) in
            var localWarnings: [String] = []
            let decoded = Self.decodeResource(
                "hackage_index",
                as: HackageIndexDataset.self,
                in: targetBundle,
                warnings: &localWarnings
            ) ?? .empty
            return (decoded, localWarnings)
        }.value

        self.hackageIndex = dataset
        if !warnings.isEmpty {
            self.loadWarnings.append(contentsOf: warnings)
        }
        self.isHackageIndexLoaded = true
    }

    // MARK: - Indexed Queries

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

    public func hackageSignature(id: String) -> HackageSignature? {
        hackageSignaturesById[id]
    }

    public func hackageSignatures(for ids: [String]) -> [HackageSignature] {
        ids.compactMap { hackageSignaturesById[$0] }
    }

    public func h99Problem(id: String) -> H99Problem? {
        h99ProblemsById[id]
    }

    public func animation(id: String) -> AnimationManifestItem? {
        animationsById[id]
    }

    public func animations(forChapter chapterId: Int) -> [AnimationManifestItem] {
        animationsManifest.filter { $0.relatedChapterId == chapterId }
    }

    public func flashcards(forChapter chapterId: Int) -> [FlashcardItem] {
        flashcards.filter { $0.chapterId == chapterId }
    }

    public func mediaURL(for resourceName: String, withExtension ext: String = "mp4") -> URL? {
        let stripped = resourceName.hasSuffix(".\(ext)")
            ? String(resourceName.dropLast(ext.count + 1))
            : resourceName

        return bundle.url(forResource: stripped, withExtension: ext, subdirectory: "Media")
            ?? bundle.url(forResource: stripped, withExtension: ext, subdirectory: "Resources/Media")
            ?? bundle.url(forResource: stripped, withExtension: ext)
    }

    // MARK: - Private Helpers

    private func rebuildLookupIndexes() {
        chaptersById = Dictionary(uniqueKeysWithValues: chapters.map { ($0.id, $0) })
        knowledgeByChapterId = Dictionary(uniqueKeysWithValues: chapterKnowledge.map { ($0.chapterId, $0) })
        reductionsById = Dictionary(uniqueKeysWithValues: reductionScenarios.map { ($0.id, $0) })
        typeclassNodesById = Dictionary(uniqueKeysWithValues: typeclassGraph.nodes.map { ($0.id, $0) })
        hackageSignaturesById = Dictionary(uniqueKeysWithValues: hackageSignatures.map { ($0.id, $0) })
        h99ProblemsById = Dictionary(uniqueKeysWithValues: h99Dataset.problems.map { ($0.id, $0) })
        animationsById = Dictionary(uniqueKeysWithValues: animationsManifest.map { ($0.id, $0) })
    }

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

private struct CoreLoadPayload: Sendable {
    let chapters: [Chapter]
    let chapterKnowledge: [ChapterKnowledge]
    let reductionScenarios: [ReductionScenario]
    let typeclassGraph: TypeclassGraphDataset
    let hackageSignatures: [HackageSignature]
    let h99Dataset: H99Dataset
    let fpPatterns: [FPPatternItem]
    let flashcards: [FlashcardItem]
    let animationsManifest: [AnimationManifestItem]
    let warnings: [String]
}
