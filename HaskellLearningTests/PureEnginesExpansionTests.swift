import Foundation
import XCTest
@testable import HaskellLearning

@MainActor
final class PureEnginesExpansionTests: XCTestCase {
    private static var sharedRepo: CurriculumRepository?

    private func loadedRepository() async -> CurriculumRepository {
        if let existing = Self.sharedRepo {
            return existing
        }
        let repo = CurriculumRepository(bundle: .main, autoLoad: false)
        await repo.loadCoreDatasetsIfNeeded()
        await repo.ensureCoreSecondaryLoaded()
        Self.sharedRepo = repo
        return repo
    }

    // MARK: - 1. ExercisePracticeExtractor

    func testExercisePracticeExtractorDeterminismAndChoiceIntegrity() {
        let solution = """
        -- Sum squares of even numbers
        sumEvenSquares :: [Int] -> Int
        sumEvenSquares xs = foldl' (+) 0 (map (^2) (filter even xs))
        """
        let vocab = ["foldr", "foldl'", "map", "filter", "even", "odd", "sum"]

        let p1 = ExercisePracticeExtractor.build(solution: solution, chapterVocabulary: vocab, seedKey: "ch06-ex01")
        let p2 = ExercisePracticeExtractor.build(solution: solution, chapterVocabulary: vocab, seedKey: "ch06-ex01")

        // Exact determinism for identical seedKey
        XCTAssertEqual(p1, p2)
        XCTAssertFalse(p1.lines.isEmpty)
        XCTAssertFalse(p1.expectedTokens.isEmpty)

        // Every expected token appears as a non-distractor choice, and distractors are present
        let answerChoices = p1.choices.filter { !$0.isDistractor }.map(\.text)
        let distractorChoices = p1.choices.filter(\.isDistractor)
        XCTAssertEqual(Set(answerChoices), Set(p1.expectedTokens))
        XCTAssertFalse(distractorChoices.isEmpty)

        // Different seedKey preserves expectedTokens & line layout
        let pOther = ExercisePracticeExtractor.build(solution: solution, chapterVocabulary: vocab, seedKey: "ch06-ex99")
        XCTAssertEqual(pOther.expectedTokens, p1.expectedTokens)
        XCTAssertEqual(pOther.lines, p1.lines)

        // Comment fallback (GHCi `:t` style) and >6 line truncation
        let ghciSolution = ":t filter -- filter :: (a -> Bool) -> [a] -> [a]"
        let ghciPractice = ExercisePracticeExtractor.build(solution: ghciSolution, chapterVocabulary: vocab, seedKey: "ghci")
        XCTAssertFalse(ghciPractice.lines.isEmpty)
        XCTAssertFalse(ghciPractice.expectedTokens.isEmpty)

        let longSolution = (1...12).map { "line\($0) = fmap (+ \($0)) (Just \($0))" }.joined(separator: "\n")
        let longPractice = ExercisePracticeExtractor.build(solution: longSolution, chapterVocabulary: vocab, seedKey: "long")
        XCTAssertLessThanOrEqual(longPractice.lines.count, 6, "Compact practice template must cap at 6 lines")
    }

    func testExercisePracticeExtractorCoversAllBundledChapterExercises() async {
        let repo = await loadedRepository()
        var totalExercises = 0

        for chapter in repo.chapters {
            XCTAssertEqual(chapter.exercises.count, 3, "Chapter \(chapter.id) must provide 3 exercises")
            let vocab = ExercisePracticeExtractor.extractChapterVocabulary(from: chapter)
            for ex in chapter.exercises {
                totalExercises += 1
                let practice = ExercisePracticeExtractor.build(
                    solution: ex.solution,
                    chapterVocabulary: vocab,
                    seedKey: "\(chapter.id)-\(ex.id)"
                )
                XCTAssertFalse(practice.lines.isEmpty, "Empty lines for ch\(chapter.id)/\(ex.id)")
                XCTAssertFalse(practice.expectedTokens.isEmpty, "Zero blanks extracted for ch\(chapter.id)/\(ex.id)")
                XCTAssertGreaterThanOrEqual(
                    practice.choices.count,
                    practice.expectedTokens.count,
                    "Fewer choices than blanks for ch\(chapter.id)/\(ex.id)"
                )
            }
        }
        XCTAssertEqual(totalExercises, 60, "Expected all 60 bundled chapter exercises (3 per chapter across 20 chapters)")
    }

    // MARK: - 2. GeckoTypeSignatureParser (Table-Driven ≥20 Rows)

    func testGeckoTypeSignatureParserTable() {
        struct Row {
            let input: String
            let methodName: String?
            let constraint: String?
            let expectedOrder: Int
            let expectedVars: [String]
            let expectHole: Bool
            let label: String
        }

        let rows: [Row] = [
            Row(input: "Int", methodName: nil, constraint: nil, expectedOrder: 0, expectedVars: [], expectHole: false, label: "concrete nullary"),
            Row(input: "a", methodName: nil, constraint: nil, expectedOrder: 0, expectedVars: ["a"], expectHole: false, label: "type var"),
            Row(input: "_", methodName: nil, constraint: nil, expectedOrder: 0, expectedVars: [], expectHole: true, label: "bare typed hole"),
            Row(input: "[a]", methodName: nil, constraint: nil, expectedOrder: 0, expectedVars: ["a"], expectHole: false, label: "list"),
            Row(input: "(a, b)", methodName: nil, constraint: nil, expectedOrder: 0, expectedVars: ["a", "b"], expectHole: false, label: "2-tuple"),
            Row(input: "(Int, a, Maybe b)", methodName: nil, constraint: nil, expectedOrder: 0, expectedVars: ["a", "b"], expectHole: false, label: "3-tuple with container"),
            Row(input: "a -> b", methodName: nil, constraint: nil, expectedOrder: 1, expectedVars: ["a", "b"], expectHole: false, label: "1st-order function"),
            Row(input: "Int -> Int -> Int", methodName: nil, constraint: nil, expectedOrder: 1, expectedVars: [], expectHole: false, label: "curried 1st-order"),
            Row(input: "fmap :: Functor f => (a -> b) -> f a -> f b", methodName: "fmap", constraint: "Functor f", expectedOrder: 2, expectedVars: ["a", "b"], expectHole: false, label: "fmap 2nd-order"),
            Row(input: "(<*>) :: Applicative f => f (a -> b) -> f a -> f b", methodName: "(<*>)", constraint: "Applicative f", expectedOrder: 2, expectedVars: ["a", "b"], expectHole: false, label: "ap wrapped function"),
            Row(input: "(>>=) :: Monad m => m a -> (a -> m b) -> m b", methodName: "(>>=)", constraint: "Monad m", expectedOrder: 2, expectedVars: ["a", "b"], expectHole: false, label: "bind 2nd-order"),
            Row(input: "((a -> b) -> c) -> d", methodName: nil, constraint: nil, expectedOrder: 3, expectedVars: ["a", "b", "c", "d"], expectHole: false, label: "3rd-order combinator"),
            Row(input: "f _ -> _", methodName: nil, constraint: nil, expectedOrder: 1, expectedVars: [], expectHole: true, label: "typed holes in function"),
            Row(input: "Map k v -> k -> Maybe v", methodName: nil, constraint: nil, expectedOrder: 1, expectedVars: ["k", "v"], expectHole: false, label: "multi-arg container"),
            Row(input: "Eq a => Ord a => a -> a -> Ordering", methodName: nil, constraint: "Eq a => Ord a", expectedOrder: 1, expectedVars: ["a"], expectHole: false, label: "chained constraints"),
            Row(input: "compare :: Ord a => a -> a -> Ordering -- ordering", methodName: "compare", constraint: "Ord a", expectedOrder: 1, expectedVars: ["a"], expectHole: false, label: "trailing line comment stripped"),
            Row(input: "() -> ()", methodName: nil, constraint: nil, expectedOrder: 1, expectedVars: [], expectHole: false, label: "unit arrow"),
            Row(input: "", methodName: nil, constraint: nil, expectedOrder: 0, expectedVars: [], expectHole: false, label: "empty resilient"),
            Row(input: "Eq a =>", methodName: nil, constraint: nil, expectedOrder: 0, expectedVars: ["a"], expectHole: false, label: "dangling constraint resilient"),
            Row(input: "(((a -> b", methodName: nil, constraint: nil, expectedOrder: 1, expectedVars: ["a", "b"], expectHole: false, label: "unclosed parens resilient"),
            Row(input: "a ->", methodName: nil, constraint: nil, expectedOrder: 1, expectedVars: ["a"], expectHole: false, label: "trailing arrow resilient"),
        ]

        XCTAssertGreaterThanOrEqual(rows.count, 20)
        for row in rows {
            let parsed = GeckoTypeSignatureParser.parse(row.input)
            XCTAssertEqual(parsed.methodName, row.methodName, "methodName mismatch for [\(row.label)]")
            XCTAssertEqual(parsed.constraint, row.constraint, "constraint mismatch for [\(row.label)]")
            XCTAssertEqual(parsed.root.functionOrder, row.expectedOrder, "functionOrder mismatch for [\(row.label)]")
            XCTAssertEqual(parsed.root.distinctTypeVariables, row.expectedVars, "distinctTypeVariables mismatch for [\(row.label)]")
            if row.expectHole {
                XCTAssertTrue(parsed.root.compactSummary.contains("_"), "Expected hole '_' in summary for [\(row.label)]")
            }
        }

        // Verify curriedChain flattening on right-associative arrow chain
        let mapParsed = GeckoTypeSignatureParser.parse("(a -> b) -> [a] -> [b]")
        let chain = mapParsed.root.curriedChain
        XCTAssertEqual(chain.arguments.count, 2)
        XCTAssertEqual(chain.arguments[0], .function(from: .typeVar("a"), to: .typeVar("b")))
        XCTAssertEqual(chain.arguments[1], .list(.typeVar("a")))
        XCTAssertEqual(chain.result, .list(.typeVar("b")))
        XCTAssertTrue(mapParsed.root.containsFunction)
    }

    func testGeckoTypeSignatureParserCoversAllBundledTypeclassesAndTypedHoles() async {
        let repo = await loadedRepository()
        GeckoTypeSignatureParser.prewarm(dataset: repo.typeclassGraph)

        for node in repo.typeclassGraph.nodes {
            let primary = GeckoTypeSignatureParser.extractPrimaryMethod(for: node)
            XCTAssertNotNil(primary, "Expected primary method for typeclass \(node.id)")
            if let primary {
                let parsed = GeckoTypeSignatureParser.parse(primary.typeSignature)
                XCTAssertFalse(parsed.root.compactSummary.isEmpty, "Empty AST summary for \(node.id)")
            }
        }

        for hole in repo.typeclassGraph.typedHoles {
            let holeParsed = GeckoTypeSignatureParser.parse(hole.inferredHoleType)
            XCTAssertFalse(holeParsed.root.compactSummary.isEmpty, "Empty hole AST for \(hole.id)")
            for candidate in hole.candidates {
                let candParsed = GeckoTypeSignatureParser.parse(candidate.typeSignature)
                XCTAssertFalse(candParsed.root.compactSummary.isEmpty, "Empty candidate AST for \(hole.id)/\(candidate.id)")
            }
        }
    }

    // MARK: - 3. ReductExpressionParser

    private func containsNode(_ root: ReductVisualNode, matching predicate: (ReductVisualNode) -> Bool) -> Bool {
        if predicate(root) { return true }
        switch root {
        case let .letScope(_, _, _, rhs, body, _, _):
            return containsNode(rhs, matching: predicate) || containsNode(body, matching: predicate)
        case let .lambdaScope(_, _, body):
            return containsNode(body, matching: predicate)
        case let .thunkCapsule(_, inner), let .redex(_, inner, _):
            return containsNode(inner, matching: predicate)
        case let .doBlock(_, statements):
            return statements.contains { containsNode($0, matching: predicate) }
        case let .listLiteral(_, elements, _, _):
            return elements.contains { containsNode($0, matching: predicate) }
        case let .consChain(_, items), let .sequence(_, items):
            return items.contains { containsNode($0, matching: predicate) }
        case let .group(_, children, _, _):
            return children.contains { containsNode($0, matching: predicate) }
        case .token:
            return false
        }
    }

    func testReductExpressionParserCoreConstructsAndResilience() {
        // 1. Lambda abstraction binds parameter glyph into body
        let lambdaNode = ReductExpressionParser.parse(
            before: "",
            redex: "(\\x -> x + 1) 41",
            after: "",
            ruleKind: "beta"
        )
        XCTAssertTrue(containsNode(lambdaNode) {
            if case let .lambdaScope(_, params, _) = $0 { return params.map(\.name) == ["x"] }
            return false
        })
        XCTAssertTrue(containsNode(lambdaNode) {
            if case let .token(_, text, _, glyph) = $0 { return text == "x" && glyph != nil }
            return false
        })
        XCTAssertTrue(containsNode(lambdaNode) {
            if case .redex = $0 { return true }
            return false
        })

        // 2. let-scope binds variable & marks suspended thunk when RHS is unevaluated
        let letNode = ReductExpressionParser.parse(
            before: "let x = ",
            redex: "2 + 3",
            after: " in x * x",
            ruleKind: "lazy"
        )
        XCTAssertTrue(containsNode(letNode) {
            if case let .letScope(_, _, params, _, _, _, _) = $0 {
                return params.map(\.name).contains("x")
            }
            return false
        })
        XCTAssertTrue(containsNode(letNode) {
            if case .redex = $0 { return true }
            return false
        })

        // 3. do-block parses semicolon statements
        let doNode = ReductExpressionParser.parse(
            before: "do { ",
            redex: "a <- Just 2",
            after: "; pure (a + 3) }",
            ruleKind: "monad"
        )
        XCTAssertTrue(containsNode(doNode) {
            if case let .doBlock(_, stmts) = $0 { return stmts.count == 2 }
            return false
        })

        // 4. Cons chain `1 : 2 : 3 : []`
        let consNode = ReductExpressionParser.parse(
            before: "1 : ",
            redex: "2 : []",
            after: "",
            ruleKind: "list"
        )
        XCTAssertTrue(containsNode(consNode) {
            if case let .consChain(_, items) = $0 { return items.count >= 2 }
            return false
        })

        // 5. Explicit THUNK(...) capsule
        let thunkNode = ReductExpressionParser.parse(
            before: "",
            redex: "THUNK(1 + 2)",
            after: "",
            ruleKind: "thunk"
        )
        XCTAssertTrue(containsNode(thunkNode) {
            if case .thunkCapsule = $0 { return true }
            return false
        })

        // 6. List range & comprehension
        let rangeNode = ReductExpressionParser.parse(before: "take 3 ", redex: "[1..10]", after: "", ruleKind: "lazy")
        XCTAssertTrue(containsNode(rangeNode) {
            if case let .listLiteral(_, _, isRange, _) = $0 { return isRange }
            return false
        })
        let compNode = ReductExpressionParser.parse(before: "", redex: "[x * 2 | x <- [1,2]]", after: "", ruleKind: "list")
        XCTAssertTrue(containsNode(compNode) {
            if case let .listLiteral(_, _, _, isComp) = $0 { return isComp }
            return false
        })

        // 7. Malformed & empty inputs must never crash
        let malformedInputs: [(String, String, String)] = [
            ("", "", ""),
            ("   ", "  ", ""),
            ("(((x", "+", "y",),
            ("let", "", ""),
            ("\\", "->", ""),
            ("do {", "", ""),
        ]
        for (b, r, a) in malformedInputs {
            let parsed = ReductExpressionParser.parse(before: b, redex: r, after: a, ruleKind: "beta")
            XCTAssertFalse(parsed.id.isEmpty)
        }
    }

    func testReductExpressionParserParsesAllBundledReductionSteps() async {
        let repo = await loadedRepository()
        var totalVariants = 0
        var totalSteps = 0
        var parsedStepsByScenarioId: [String: Int] = [:]

        for scenario in repo.reductionScenarios {
            for variant in scenario.variants {
                totalVariants += 1
                for (stepIdx, step) in variant.steps.enumerated() {
                    totalSteps += 1
                    parsedStepsByScenarioId[scenario.id, default: 0] += 1
                    let node = ReductExpressionParser.parse(
                        before: step.before,
                        redex: step.redex,
                        after: step.after,
                        ruleKind: step.ruleKind
                    )
                    XCTAssertFalse(node.id.isEmpty, "Empty root ID for \(scenario.id) step \(stepIdx)")
                    XCTAssertFalse(node.plainTextFallback.isEmpty, "Empty fallback text for \(scenario.id) step \(stepIdx)")
                }
            }
        }
        XCTAssertEqual(repo.reductionScenarios.count, 21, "Expected 21 bundled reduction scenarios")
        XCTAssertEqual(totalVariants, 42, "Expected 42 bundled reduction variants")
        XCTAssertEqual(totalSteps, 234, "Expected all 234 bundled reduction steps parsed cleanly")
        XCTAssertEqual(parsedStepsByScenarioId["monad-transformer-lift"], 12)
        XCTAssertEqual(parsedStepsByScenarioId["stm-retry-orelse"], 12)
        XCTAssertEqual(parsedStepsByScenarioId["optics-lens-van-laarhoven"], 12)
    }

    // MARK: - 4. StudioPureEvaluator (Strudel Song Studio Pure Transforms)

    func testStudioPureEvaluatorArpUnfoldingAndCollisionRules() {
        var steps = Array(repeating: Set<Int>(), count: 16)
        steps[0] = [0, 2, 4]      // 3-note triad on step 0, steps 1 & 2 empty -> unfolds cleanly
        steps[4] = [1, 3, 5]      // 3-note triad on step 4, step 5 occupied -> step 5 stays protected
        steps[5] = [6]
        steps[15] = [0, 2, 4]     // boundary step 15 -> upper notes cannot spill past index 15

        let pattern = StudioTrackPattern(steps: steps)

        // 1. Disabled arp leaves pattern untouched with empty echoes
        let disabled = StudioPureEvaluator.evaluateArp(pattern: pattern, instrument: .piano, arpEnabled: false)
        XCTAssertEqual(disabled.primary, pattern.steps)
        XCTAssertTrue(disabled.arpEchoes.allSatisfy(\.isEmpty))

        // 2. Non-melodic `.drums` ignores arp even when enabled
        let drums = StudioPureEvaluator.evaluateArp(pattern: pattern, instrument: .drums, arpEnabled: true)
        XCTAssertEqual(drums.primary, pattern.steps)
        XCTAssertTrue(drums.arpEchoes.allSatisfy(\.isEmpty))

        // 3. Melodic `.piano` unfolds cleanly, protects occupied step 5, and respects bar boundary at 15
        let piano = StudioPureEvaluator.evaluateArp(pattern: pattern, instrument: .piano, arpEnabled: true)
        XCTAssertEqual(piano.primary[0], [0])
        XCTAssertEqual(piano.arpEchoes[1], [2])
        XCTAssertEqual(piano.arpEchoes[2], [4])

        // Step 5 was occupied by user note [6], so tone `3` stays in primary[4], while tone `5` unfolds to empty step 6
        XCTAssertEqual(piano.primary[4], [1, 3])
        XCTAssertEqual(piano.primary[5], [6])
        XCTAssertTrue(piano.arpEchoes[5].isEmpty)
        XCTAssertEqual(piano.arpEchoes[6], [5])

        // Boundary step 15 safely retains root without out-of-bounds access
        XCTAssertEqual(piano.primary[15], [0])
        XCTAssertEqual(piano.primary.count, 16)
        XCTAssertEqual(piano.arpEchoes.count, 16)
    }

    func testStudioPureEvaluatorEvery2RevSourceStepIndexTable() {
        for bar in 0..<6 {
            for step in 0..<16 {
                // Disabled `every 2 rev` is always identity
                XCTAssertEqual(
                    StudioPureEvaluator.sourceStepIndex(playbackStep: step, barIndex: bar, every2Rev: false),
                    step
                )
                // Enabled `every 2 rev`: even bars identity, odd bars reversed (`15 - step`)
                let expected = (bar % 2 == 1) ? (15 - step) : step
                XCTAssertEqual(
                    StudioPureEvaluator.sourceStepIndex(playbackStep: step, barIndex: bar, every2Rev: true),
                    expected,
                    "Mismatch at bar=\(bar), step=\(step)"
                )
            }
        }
    }
}
