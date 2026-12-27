import CoreGraphics
import Foundation
import XCTest
@testable import HaskellLearning

@MainActor
final class CurriculumAndParsersTests: XCTestCase {
    private static var sharedRepo: CurriculumRepository?

    private func loadedRepository() async -> CurriculumRepository {
        if let existing = Self.sharedRepo {
            return existing
        }
        let repo = CurriculumRepository(bundle: .main, autoLoad: false)
        await repo.loadCoreDatasetsIfNeeded()
        await repo.ensureCoreSecondaryLoaded()
        await repo.loadHackageIndexIfNeeded()
        Self.sharedRepo = repo
        return repo
    }

    // MARK: - 1. Full Bundled Dataset Decoding & Contract Counts

    func testAllBundledDatasetsDecodeWithZeroWarningsAndExactCounts() async throws {
        let repo = await loadedRepository()

        XCTAssertTrue(repo.isCoreLoaded)
        XCTAssertTrue(repo.isCoreSecondaryLoaded)
        XCTAssertTrue(repo.isHackageIndexLoaded)
        XCTAssertTrue(repo.loadWarnings.isEmpty, "Unexpected load warnings: \(repo.loadWarnings)")

        XCTAssertEqual(repo.chapters.count, 20)
        XCTAssertEqual(repo.chapters.map(\.id), Array(1...20))
        XCTAssertEqual(repo.chapterKnowledge.count, 20)
        for chapter in repo.chapters {
            XCTAssertEqual(chapter.quizzes.count, 3, "Chapter \(chapter.id) must have exactly 3 quizzes")
            XCTAssertEqual(chapter.exercises.count, 3, "Chapter \(chapter.id) must have exactly 3 exercises")
        }
        XCTAssertEqual(repo.chapters.reduce(0) { $0 + $1.quizzes.count }, 60)
        XCTAssertEqual(repo.chapters.reduce(0) { $0 + $1.exercises.count }, 60)

        XCTAssertEqual(repo.reductionScenarios.count, 21)
        let totalVariants = repo.reductionScenarios.reduce(0) { $0 + $1.variants.count }
        let totalSteps = repo.reductionScenarios.reduce(0) { sum, s in
            sum + s.variants.reduce(0) { $0 + $1.steps.count }
        }
        XCTAssertEqual(totalVariants, 42)
        XCTAssertEqual(totalSteps, 234)
        XCTAssertEqual(repo.typeclassGraph.nodes.count, 28)
        XCTAssertEqual(repo.typeclassGraph.edges.count, 34)
        XCTAssertEqual(repo.typeclassGraph.clusters.count, 5)
        XCTAssertEqual(repo.typeclassGraph.typedHoles.count, 20)
        for hole in repo.typeclassGraph.typedHoles {
            XCTAssertNotNil(hole.difficulty, "Typed hole \(hole.id) must declare difficulty")
            XCTAssertNotNil(hole.relatedChapterId, "Typed hole \(hole.id) must declare relatedChapterId")
        }
        XCTAssertEqual(repo.hackageSignatures.count, 62)
        XCTAssertEqual(repo.fpPatterns.count, 21)
        XCTAssertNotNil(repo.fpPatterns.first(where: { $0.id == "ghc-type-errors-diagnosis" }))
        let ch11 = try XCTUnwrap(repo.chapter(id: 11))
        XCTAssertTrue(ch11.sections.contains(where: { $0.id == "ch11-traversable" }))
        XCTAssertEqual(repo.chapter(id: 15)?.relatedReduction, "monad-transformer-lift")
        XCTAssertEqual(repo.chapter(id: 17)?.relatedReduction, "stm-retry-orelse")
        XCTAssertEqual(repo.chapter(id: 18)?.relatedReduction, "optics-lens-van-laarhoven")
        let reductionChapterById = Dictionary(uniqueKeysWithValues: repo.reductionScenarios.map { ($0.id, $0.relatedChapterId) })
        for knowledge in repo.chapterKnowledge {
            for rid in knowledge.relatedReductionIds {
                if let targetChapter = reductionChapterById[rid] {
                    XCTAssertLessThanOrEqual(
                        targetChapter,
                        knowledge.chapterId,
                        "Forward reduction link \(rid) (Ch.\(targetChapter)) found in Ch.\(knowledge.chapterId)"
                    )
                }
            }
        }
        XCTAssertEqual(repo.animationsManifest.count, 16)
        let videoAssets = repo.animationsManifest.filter(\.isVideo)
        let lottieAssets = repo.animationsManifest.filter(\.isLottie)
        XCTAssertEqual(videoAssets.count, 9)
        XCTAssertEqual(lottieAssets.count, 7)
        XCTAssertEqual(
            Set(videoAssets.compactMap(\.relatedChapterId)),
            Set([6, 11, 14, 15, 16, 17, 18, 19, 20])
        )
        for video in videoAssets {
            XCTAssertNotNil(
                repo.mediaURL(forResource: video.resourceName, withExtension: "mp4"),
                "Missing bundled HD MP4 for \(video.resourceName)"
            )
        }

        // Verify Wave 32 scenarios classify cleanly & link to their HD MP4 concept media
        let wave32ReductionPairs: [(id: String, category: ReductionScenarioCategory, typeclass: String, videoId: String)] = [
            ("monad-transformer-lift", .monadic, "MonadTrans", "video-monad-transformer-stack"),
            ("stm-retry-orelse", .monadic, "Alternative", "video-stm-transaction-retry"),
            ("optics-lens-van-laarhoven", .structure, "Functor", "video-gadts-optics-focus"),
        ]
        for expected in wave32ReductionPairs {
            let scenario = try XCTUnwrap(repo.reductionScenario(id: expected.id), "Missing scenario \(expected.id)")
            XCTAssertEqual(ReductionScenarioClassifier.category(for: scenario.id), expected.category)
            XCTAssertEqual(ReductionScenarioClassifier.suggestedTypeclass(for: scenario.id), expected.typeclass)
            XCTAssertNotNil(repo.typeclassNode(id: expected.typeclass), "Suggested typeclass \(expected.typeclass) missing in graph")
            XCTAssertFalse(ReductionScenarioClassifier.compactSubtitle(for: scenario).isEmpty)
            let linkedMediaIds = repo.conceptAnimations(forReductionScenarioId: scenario.id).map(\.id)
            XCTAssertTrue(
                linkedMediaIds.contains(expected.videoId),
                "Expected \(expected.videoId) linked to \(expected.id), got \(linkedMediaIds)"
            )
        }

        XCTAssertEqual(repo.hackageIndex.signatures.count, 13_336)
        XCTAssertEqual(repo.hackageIndex.packages.count, 1_500)

        // Verify flashcards.json also decodes cleanly with 64 cards
        let flashcardsURL = try XCTUnwrap(
            Bundle.main.url(forResource: "flashcards", withExtension: "json", subdirectory: "Data")
        )
        let flashcards = try DailyCardStore.loadCards(from: flashcardsURL)
        XCTAssertEqual(flashcards.count, 64)
    }

    // MARK: - 2. Typeclass DAG Acyclicity & Layout Determinism

    func testTypeclassGraphIsAcyclic28NodeDAG() async {
        let repo = await loadedRepository()
        let graph = repo.typeclassGraph

        let nodeIds = Set(graph.nodes.map(\.id))
        XCTAssertEqual(nodeIds.count, 28)

        // Every edge endpoint must exist and be non-self-looping
        var inDegree: [String: Int] = Dictionary(uniqueKeysWithValues: graph.nodes.map { ($0.id, 0) })
        var adjacency: [String: [String]] = [:]
        for edge in graph.edges {
            XCTAssertTrue(nodeIds.contains(edge.from), "Dangling edge source: \(edge.from)")
            XCTAssertTrue(nodeIds.contains(edge.to), "Dangling edge target: \(edge.to)")
            XCTAssertNotEqual(edge.from, edge.to, "Self-loop on \(edge.from)")
            adjacency[edge.from, default: []].append(edge.to)
            inDegree[edge.to, default: 0] += 1
        }

        // Kahn's algorithm confirms the graph is strictly acyclic
        var queue = inDegree.filter { $0.value == 0 }.map(\.key).sorted()
        var visitedCount = 0
        while !queue.isEmpty {
            let cur = queue.removeFirst()
            visitedCount += 1
            for next in adjacency[cur] ?? [] {
                inDegree[next, default: 0] -= 1
                if inDegree[next] == 0 {
                    queue.append(next)
                }
            }
        }
        XCTAssertEqual(visitedCount, 28, "Typeclass graph contains a cycle (visited \(visitedCount)/28)")

        // Core hierarchy sanity
        let monadAncestors = repo.typeclassAncestors(for: "Monad")
        XCTAssertTrue(monadAncestors.contains("Applicative"))
        XCTAssertTrue(monadAncestors.contains("Functor"))
        XCTAssertTrue(repo.typeclassAncestors(for: "Ord").contains("Eq"))
    }

    func testTypeclassLayoutEngineIsDeterministicAndNonOverlapping() async {
        let repo = await loadedRepository()
        let dataset = repo.typeclassGraph

        let filters = ["ALL"] + dataset.clusters.map(\.id)
        for filter in filters {
            let layoutA = TypeclassLayoutEngine.compute(dataset: dataset, clusterFilter: filter)
            let layoutB = TypeclassLayoutEngine.compute(dataset: dataset, clusterFilter: filter)

            XCTAssertEqual(layoutA, layoutB, "Layout equality mismatch for filter \(filter)")
            XCTAssertEqual(layoutA.canvasSize, layoutB.canvasSize)
            XCTAssertEqual(layoutA.nodes.count, layoutB.nodes.count)
            XCTAssertEqual(layoutA.edges.count, layoutB.edges.count)

            if filter == "ALL" {
                XCTAssertEqual(layoutA.nodes.count, 28)
                XCTAssertEqual(layoutA.clusters.count, 5)
            } else {
                XCTAssertGreaterThan(layoutA.nodes.count, 0, "Empty cluster layout for \(filter)")
            }

            // Coordinate-for-coordinate determinism + finite bounds inside canvas
            for (na, nb) in zip(layoutA.nodes, layoutB.nodes) {
                XCTAssertEqual(na.node.id, nb.node.id)
                XCTAssertEqual(na.rect, nb.rect, "Non-deterministic rect for \(na.node.id) in \(filter)")
                XCTAssertGreaterThan(na.rect.width, 0)
                XCTAssertGreaterThan(na.rect.height, 0)
                XCTAssertGreaterThanOrEqual(na.rect.minX, 0)
                XCTAssertGreaterThanOrEqual(na.rect.minY, 0)
                XCTAssertLessThanOrEqual(na.rect.maxX, layoutA.canvasSize.width + 1.0)
                XCTAssertLessThanOrEqual(na.rect.maxY, layoutA.canvasSize.height + 1.0)
            }

            // No two nodes may overlap in the layout
            for i in 0..<layoutA.nodes.count {
                for j in (i + 1)..<layoutA.nodes.count {
                    XCTAssertFalse(
                        layoutA.nodes[i].rect.intersects(layoutA.nodes[j].rect),
                        "Nodes \(layoutA.nodes[i].node.id) and \(layoutA.nodes[j].node.id) overlap in filter \(filter)"
                    )
                }
            }
        }
    }

    // MARK: - 3. Currently Public Pure Parsers (EditorialInlineMarkdown & HaskellSyntaxHighlighter)

    func testEditorialInlineMarkdownPreservesKindsAndStripsDelimiters() {
        // Plain text fast path
        let plain = EditorialInlineMarkdown.attributedString("Referential transparency")
        XCTAssertEqual(String(plain.characters), "Referential transparency")

        // Inline code strips backticks and protects short no-space tokens with Word Joiner (\u{2060})
        let inlineCode = EditorialInlineMarkdown.attributedString("Use `fmap` over `Maybe a`.")
        let inlineStr = String(inlineCode.characters)
        let normalizedInline = inlineStr
            .replacingOccurrences(of: "\u{2060}", with: "")
            .replacingOccurrences(of: "\u{200A}", with: "")
        XCTAssertFalse(inlineStr.contains("`"))
        XCTAssertTrue(inlineStr.contains("\u{2060}"), "Short inline code tokens should include Word Joiner protection")
        XCTAssertTrue(normalizedInline.contains("fmap"))
        XCTAssertTrue(normalizedInline.contains("Maybe a"))

        // Bold strips `**`
        let bold = EditorialInlineMarkdown.attributedString("This is **strictly evaluated**.")
        let boldStr = String(bold.characters)
        XCTAssertFalse(boldStr.contains("**"))
        XCTAssertTrue(boldStr.contains("strictly evaluated"))

        // Single `*` in Haskell kind signatures (`* -> *`) must remain untouched
        let kind = EditorialInlineMarkdown.attributedString("Functor has kind `* -> *` and * stays intact.")
        let kindStr = String(kind.characters)
        XCTAssertTrue(kindStr.contains("* -> *"))
        XCTAssertTrue(kindStr.contains("and * stays intact."))

        // Empty and unbalanced delimiters do not crash
        XCTAssertEqual(String(EditorialInlineMarkdown.attributedString("").characters), "")
        XCTAssertFalse(String(EditorialInlineMarkdown.attributedString("unclosed `code").characters).isEmpty)
        XCTAssertFalse(String(EditorialInlineMarkdown.attributedString("unclosed **bold").characters).isEmpty)
    }

    func testHaskellSyntaxHighlighterTokenizesAndReconstructsLosslessly() {
        let samples: [String] = [
            "map :: (a -> b) -> [a] -> [b]\nmap _ [] = []\nmap f (x:xs) = f x : map f xs",
            "-- Line comment\ndata Maybe a = Nothing | Just a deriving (Eq, Show)",
            "{- Block comment -}\nlet n = 42 :: Int in \"hello\" ++ '!' : []",
            "pure f <*> xs >>= \\x -> return (x + 1)",
        ]

        for source in samples {
            let tokens = HaskellSyntaxHighlighter.tokenize(source)
            XCTAssertFalse(tokens.isEmpty)
            // Lossless text reconstruction invariant
            XCTAssertEqual(tokens.map(\.text).joined(), source, "Tokenizer dropped or altered characters")
        }

        let kwTokens = HaskellSyntaxHighlighter.tokenize("data Maybe a = Nothing | Just a -- ok")
        XCTAssertTrue(kwTokens.contains { $0.kind == .keyword && $0.text == "data" })
        XCTAssertTrue(kwTokens.contains { $0.kind == .typeName && $0.text == "Maybe" })
        XCTAssertTrue(kwTokens.contains { $0.kind == .comment && $0.text.contains("-- ok") })
        XCTAssertTrue(HaskellSyntaxHighlighter.tokenize("").isEmpty)
    }
}
