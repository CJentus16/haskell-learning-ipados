import Foundation
import XCTest
@testable import HaskellLearning

@MainActor
final class PreindexedHackageSearchTests: XCTestCase {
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

    // MARK: - 1. normalizeTypeQuery Table (20 Rows + Idempotence)

    func testNormalizeTypeQueryTable() {
        let cases: [(input: String, expected: String, label: String)] = [
            ("", "", "empty"),
            ("   \t\n  ", "", "whitespace only"),
            ("(a -> b) -> [a] -> [b]", "(a->b)->[a]->[b]", "map canonical spacing"),
            ("(a->b)->[a]->[b]", "(a->b)->[a]->[b]", "already compact"),
            ("  (  a   ->   b  )  ->  [ a ]  ->  [ b ]  ", "(a->b)->[a]->[b]", "excessive spaces"),
            ("Monad m => m a -> (a -> m b) -> m b", "monad m=>m a->(a->m b)->m b", "constraint + arrows"),
            ("Monad m=>m a", "monad m=>m a", "compact fat arrow"),
            ("map :: (a -> b) -> [a] -> [b]", "map::(a->b)->[a]->[b]", "double colon"),
            ("(Eq a, Ord b) => a -> b -> Bool", "(eq a,ord b)=>a->b->bool", "comma spacing"),
            ("Int\t->\nString", "int->string", "tabs and newlines"),
            ("Either   a   b", "either a b", "internal multi-space collapse"),
            ("Map k v -> [ ( k , v ) ]", "map k v->[(k,v)]", "nested brackets and tuples"),
            ("FUNCTOR F => F A -> F B", "functor f=>f a->f b", "uppercase lowercased"),
            ("fmap", "fmap", "plain identifier"),
            ("foldl'", "foldl'", "prime preserved"),
            ("(<$>)", "(<$>)", "operator in parens"),
            ("a -> (b -> c)", "a->(b->c)", "right parens"),
            ("[ [ a ] ] -> [ a ]", "[[a]]->[a]", "nested lists"),
            ("State s a -> s -> (a, s)", "state s a->s->(a,s)", "state runner"),
            ("a   ,   b   ,   c", "a,b,c", "comma-only spacing"),
        ]

        XCTAssertGreaterThanOrEqual(cases.count, 20)
        for row in cases {
            let normalized = PreindexedHackageSearch.normalizeTypeQuery(row.input)
            XCTAssertEqual(normalized, row.expected, "Failed normalizeTypeQuery for [\(row.label)]")
            // Idempotence invariant
            XCTAssertEqual(
                PreindexedHackageSearch.normalizeTypeQuery(normalized),
                normalized,
                "normalizeTypeQuery must be idempotent for [\(row.label)]"
            )
        }
    }

    // MARK: - 2. Curated Search Ranking Tiers & Category Filters

    func testCuratedSearchEmptyFastPathAndCategoryFiltering() async {
        let repo = await loadedRepository()

        let emptyRes = repo.searchCuratedSignaturesWithTiers(query: "", category: "ALL")
        XCTAssertEqual(emptyRes.items.count, 62)
        XCTAssertTrue(emptyRes.matchTiersById.isEmpty)

        let monadOnly = repo.searchCuratedSignatures(query: "", category: "monad")
        XCTAssertFalse(monadOnly.isEmpty)
        XCTAssertTrue(monadOnly.allSatisfy { $0.category == "monad" })

        let nonexistentCategory = repo.searchCuratedSignatures(query: "map", category: "nonexistent-cat-xyz")
        XCTAssertTrue(nonexistentCategory.isEmpty)
    }

    func testCuratedSearchAlphaEquivalentAndReorderedTiers() async {
        let repo = await loadedRepository()

        // α-equivalent query for `map`
        let alphaRes = repo.searchCuratedSignaturesWithTiers(query: "(x -> y) -> [x] -> [y]")
        XCTAssertFalse(alphaRes.items.isEmpty)
        XCTAssertEqual(alphaRes.items.first?.id, "prelude-map")
        XCTAssertEqual(alphaRes.matchTiersById["prelude-map"], .alphaEquivalent)

        // Argument-order-independent (reordered) query for `map`
        let reorderedRes = repo.searchCuratedSignaturesWithTiers(query: "[x] -> (x -> y) -> [y]")
        XCTAssertTrue(reorderedRes.items.contains { $0.id == "prelude-map" })
        XCTAssertEqual(reorderedRes.matchTiersById["prelude-map"], .reorderedArgs)

        // α-equivalent query for `(.)`
        let composeRes = repo.searchCuratedSignaturesWithTiers(query: "(q -> r) -> (p -> q) -> p -> r")
        XCTAssertTrue(composeRes.items.contains { $0.id == "prelude-compose" })
        XCTAssertEqual(composeRes.matchTiersById["prelude-compose"], .alphaEquivalent)
    }

    // MARK: - 3. Full 13,336-Entry Index Search Ranking Tiers & Filters

    func testFullIndexEmptyQueryFastPathAndLimits() async {
        let repo = await loadedRepository()

        let res = await repo.searchIndexSignaturesWithTiersAsync(query: "", package: "ALL", kind: "ALL", limit: 25)
        XCTAssertEqual(res.totalCount, 13_336)
        XCTAssertEqual(res.items.count, 25)
        XCTAssertTrue(res.matchTiersById.isEmpty)

        // Package filter on empty query
        let containersOnly = await repo.searchIndexSignaturesAsync(query: "", package: "containers", kind: "ALL", limit: 40)
        XCTAssertGreaterThan(containersOnly.totalCount, 0)
        XCTAssertLessThan(containersOnly.totalCount, 13_336)
        XCTAssertTrue(containersOnly.items.allSatisfy { $0.packageName == "containers" })

        // Kind filter ("typeclass" maps to both "typeclass" and "class")
        let classesOnly = await repo.searchIndexSignaturesAsync(query: "", package: "base", kind: "typeclass", limit: 40)
        XCTAssertGreaterThan(classesOnly.totalCount, 0)
        XCTAssertTrue(classesOnly.items.allSatisfy {
            let k = $0.kind.lowercased()
            return k == "class" || k == "typeclass"
        })
    }

    func testFullIndexNameRankingTiersPreferExactPreludeAndBase() async {
        let repo = await loadedRepository()

        // Exact name query "take" must rank Prelude.take first
        let takeRes = await repo.searchIndexSignaturesAsync(query: "take", limit: 20)
        XCTAssertGreaterThan(takeRes.totalCount, 20)
        XCTAssertEqual(takeRes.items.first?.symbolName, "take")
        XCTAssertEqual(takeRes.items.first?.moduleName, "Prelude")
        XCTAssertEqual(takeRes.items.first?.packageName, "base")

        // Exact parenthesized operator "(.)" or "."
        let composeRes = await repo.searchIndexSignaturesAsync(query: ".", limit: 15)
        XCTAssertTrue(composeRes.items.prefix(3).contains {
            ($0.symbolName == "(.)" || $0.symbolName == ".") && $0.moduleName == "Prelude"
        })

        // Prefix query
        let prefixRes = await repo.searchIndexSignaturesAsync(query: "concatM", limit: 20)
        XCTAssertTrue(prefixRes.items.contains { $0.symbolName.hasPrefix("concatMap") })
    }

    func testFullIndexHoogleTypeSearchAlphaAndReorderedTiers() async {
        let repo = await loadedRepository()

        // Exact α-equivalent search for `map`
        let alphaRes = await repo.searchIndexSignaturesWithTiersAsync(
            query: "(x -> y) -> [x] -> [y]",
            limit: 30
        )
        XCTAssertGreaterThan(alphaRes.totalCount, 0)
        let preludeMap = alphaRes.items.first { $0.symbolName == "map" && $0.moduleName == "Prelude" }
        XCTAssertNotNil(preludeMap, "Expected Prelude.map in α-equivalent results")
        if let id = preludeMap?.id {
            XCTAssertEqual(alphaRes.matchTiersById[id], .alphaEquivalent)
        }

        // Reordered-argument search for `take`: `[x] -> Int -> [x]`
        let reorderedRes = await repo.searchIndexSignaturesWithTiersAsync(
            query: "[x] -> Int -> [x]",
            limit: 40
        )
        let preludeTake = reorderedRes.items.first { $0.symbolName == "take" && $0.moduleName == "Prelude" }
        XCTAssertNotNil(preludeTake, "Expected Prelude.take in reordered-argument results")
        if let id = preludeTake?.id {
            XCTAssertEqual(reorderedRes.matchTiersById[id], .reorderedArgs)
        }
    }

    // MARK: - 4. Full 1,500-Package Search

    func testIndexPackagesSearchAndCategoryFilter() async {
        let repo = await loadedRepository()

        let allPkgs = await repo.searchIndexPackagesAsync(query: "", category: "ALL", limit: 30)
        XCTAssertEqual(allPkgs.totalCount, 1_500)
        XCTAssertEqual(allPkgs.items.count, 30)

        let aesonRes = await repo.searchIndexPackagesAsync(query: "aeson", category: "ALL", limit: 20)
        XCTAssertTrue(aesonRes.items.contains { $0.name == "aeson" })

        let textCatRes = await repo.searchIndexPackagesAsync(query: "", category: "Text", limit: 20)
        XCTAssertGreaterThan(textCatRes.totalCount, 0)
        XCTAssertTrue(textCatRes.items.allSatisfy { $0.category.lowercased().contains("text") })
    }

    // MARK: - 5. Synthetic Fixture Unit Tests (Direct Internal Entry Builders)

    func testSyntheticCuratedSearchRankingTiersAndConstraintBonus() {
        let curatedFixtures: [HackageSignature] = [
            HackageSignature(
                id: "syn-eq-compare",
                name: "sameBy",
                module: "Demo.Eq",
                signature: "Eq a => a -> a -> Bool",
                hackageUrl: "https://example.invalid/sameBy",
                category: "function",
                summary: "Equality comparison",
                laws: nil,
                complexity: nil,
                example: nil,
                pitfall: nil
            ),
            HackageSignature(
                id: "syn-ord-compare",
                name: "lessBy",
                module: "Demo.Ord",
                signature: "Ord a => a -> a -> Bool",
                hackageUrl: "https://example.invalid/lessBy",
                category: "function",
                summary: "Ordering comparison",
                laws: nil,
                complexity: nil,
                example: nil,
                pitfall: nil
            ),
            HackageSignature(
                id: "syn-map",
                name: "myMap",
                module: "Demo.List",
                signature: "(a -> b) -> [a] -> [b]",
                hackageUrl: "https://example.invalid/myMap",
                category: "function",
                summary: "Map over list",
                laws: nil,
                complexity: nil,
                example: nil,
                pitfall: nil
            ),
            HackageSignature(
                id: "syn-flip-map",
                name: "forList",
                module: "Demo.List",
                signature: "[a] -> (a -> b) -> [b]",
                hackageUrl: "https://example.invalid/forList",
                category: "foldable",
                summary: "Flipped map",
                laws: nil,
                complexity: nil,
                example: nil,
                pitfall: nil
            ),
            HackageSignature(
                id: "syn-substruct",
                name: "wrapMap",
                module: "Demo.List",
                signature: "Int -> (a -> b) -> [a] -> [b]",
                hackageUrl: "https://example.invalid/wrapMap",
                category: "function",
                summary: "Has map skeleton as substructure",
                laws: nil,
                complexity: nil,
                example: nil,
                pitfall: nil
            ),
        ]

        let search = PreindexedHackageSearch(
            curatedSignatures: PreindexedHackageSearch.buildCuratedEntries(from: curatedFixtures),
            indexSignatures: [],
            indexPackages: []
        )

        // Constraint tie-breaking: `Ord x => x -> x -> Bool` ranks `syn-ord-compare` ahead of `syn-eq-compare`
        let ordRes = search.searchCuratedSignaturesWithTiers(query: "Ord x => x -> x -> Bool")
        XCTAssertEqual(ordRes.items.map(\.id), ["syn-ord-compare", "syn-eq-compare"])
        XCTAssertEqual(ordRes.matchTiersById["syn-ord-compare"], .alphaEquivalent)

        // Tier ordering: α-equivalent (tier 0) -> reordered args (tier 1) -> substructure (tier 2)
        let mapRes = search.searchCuratedSignaturesWithTiers(query: "(u -> v) -> [u] -> [v]")
        XCTAssertEqual(mapRes.items.map(\.id), ["syn-map", "syn-flip-map", "syn-substruct"])
        XCTAssertEqual(mapRes.matchTiersById["syn-map"], .alphaEquivalent)
        XCTAssertEqual(mapRes.matchTiersById["syn-flip-map"], .reorderedArgs)
        XCTAssertNil(mapRes.matchTiersById["syn-substruct"])

        // Category filter isolates `foldable`
        let foldableOnly = search.searchCuratedSignaturesWithTiers(query: "(u -> v) -> [u] -> [v]", category: "foldable")
        XCTAssertEqual(foldableOnly.items.map(\.id), ["syn-flip-map"])
        XCTAssertEqual(foldableOnly.matchTiersById["syn-flip-map"], .reorderedArgs)
    }

    func testSyntheticIndexSignaturesAndPackagesRankingAndFilters() {
        let sigFixtures: [HackageIndexSignature] = [
            HackageIndexSignature(p: "thirdparty", m: "Third.Utils", k: "function", n: "take", t: "Int -> [a] -> [a]", d: "thirdparty take"),
            HackageIndexSignature(p: "containers", m: "Data.Sequence", k: "function", n: "take", t: "Int -> Seq a -> Seq a", d: "seq take"),
            HackageIndexSignature(p: "base", m: "Prelude", k: "function", n: "take", t: "Int -> [a] -> [a]", d: "prelude take"),
            HackageIndexSignature(p: "base", m: "Data.List", k: "function", n: "takeWhile", t: "(a -> Bool) -> [a] -> [a]", d: "prefix match"),
            HackageIndexSignature(p: "base", m: "Data.List", k: "function", n: "reTake", t: "[a] -> Int -> [a]", d: "substring + reordered args"),
            HackageIndexSignature(p: "base", m: "Prelude", k: "class", n: "Eq", t: "class Eq a", d: "equality class"),
        ]
        let pkgFixtures: [HackageIndexPackage] = [
            HackageIndexPackage(n: "lens-optics", v: "1.0", vc: 2, s: "Composable functional lenses", c: "Data, Optics", l: "BSD3", r: 50),
            HackageIndexPackage(n: "fast-json", v: "2.0", vc: 5, s: "Streaming JSON parser", c: "Text, Web", l: "MIT", r: 120),
        ]

        let search = PreindexedHackageSearch(
            curatedSignatures: [],
            indexSignatures: PreindexedHackageSearch.buildIndexSignatureEntries(from: sigFixtures),
            indexPackages: PreindexedHackageSearch.buildIndexPackageEntries(from: pkgFixtures)
        )

        // Name search: exact Prelude > exact containers > exact thirdparty > prefix > substring
        let nameRes = search.searchIndexSignatures(query: "take", limit: 10)
        XCTAssertEqual(nameRes.totalCount, 5)
        XCTAssertEqual(nameRes.items.map { "\($0.packageName).\($0.symbolName)" }, [
            "base.take",
            "containers.take",
            "thirdparty.take",
            "base.takeWhile",
            "base.reTake",
        ])

        // Type search: α-equivalent (Prelude > thirdparty) ahead of reordered-args (`reTake`)
        let typeRes = search.searchIndexSignaturesWithTiers(query: "Int -> [x] -> [x]", limit: 10)
        XCTAssertEqual(typeRes.items.map { "\($0.packageName).\($0.symbolName)" }, [
            "base.take",
            "thirdparty.take",
            "base.reTake",
        ])
        XCTAssertEqual(typeRes.matchTiersById[typeRes.items[0].id], .alphaEquivalent)
        XCTAssertEqual(typeRes.matchTiersById[typeRes.items[1].id], .alphaEquivalent)
        XCTAssertEqual(typeRes.matchTiersById[typeRes.items[2].id], .reorderedArgs)

        // Kind filter `"typeclass"` matches `"class"`
        let classRes = search.searchIndexSignatures(query: "", package: "base", kind: "typeclass", limit: 10)
        XCTAssertEqual(classRes.totalCount, 1)
        XCTAssertEqual(classRes.items.first?.symbolName, "Eq")

        // Multi-token + category package search
        let pkgRes = search.searchIndexPackages(query: "functional lenses", category: "Optics", limit: 10)
        XCTAssertEqual(pkgRes.totalCount, 1)
        XCTAssertEqual(pkgRes.items.first?.name, "lens-optics")
    }
}
