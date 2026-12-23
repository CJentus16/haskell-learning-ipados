import Foundation
import XCTest
@testable import HaskellLearning

@MainActor
final class SymbolTapLookupTests: XCTestCase {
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

    // MARK: - 1. Prelude Core Symbols (Including Ch.02/05 `take`) & Operators

    func testPreludeTakeAndCoreFunctions() async throws {
        let repo = await loadedRepository()

        // Regression check for Ch.02 / Ch.05 `take`: MUST resolve to Prelude `Int -> [a] -> [a]`
        let take = try XCTUnwrap(repo.lookupSymbolForTap("take"))
        XCTAssertEqual(take.symbol, "take")
        XCTAssertEqual(take.moduleName, "Prelude")
        XCTAssertTrue(take.signature.contains("Int -> [a] -> [a]"), "Unexpected take signature: \(take.signature)")

        let preludeFunctions: [(token: String, expectedSymbol: String)] = [
            ("map", "map"),
            ("foldr", "foldr"),
            ("filter", "filter"),
            ("zipWith", "zipWith"),
            ("const", "const"),
            ("id", "id"),
            ("`elem`", "elem"),
            ("`div`", "div"),
        ]

        for row in preludeFunctions {
            let result = try XCTUnwrap(
                repo.lookupSymbolForTap(row.token),
                "Expected lookup hit for \(row.token)"
            )
            XCTAssertEqual(result.symbol, row.expectedSymbol, "Unexpected symbol for \(row.token)")
            XCTAssertFalse(result.signature.isEmpty, "Signature should not be empty for \(row.token)")
        }
    }

    func testOperatorsWithAndWithoutParens() async throws {
        let repo = await loadedRepository()

        let operatorCases: [String] = ["<$>", "(<$>)", ">>=", "(>>=)", ".", "(.)", "<*>", "(<*>)"]
        for op in operatorCases {
            let result = try XCTUnwrap(repo.lookupSymbolForTap(op), "Expected operator lookup for \(op)")
            XCTAssertFalse(result.signature.isEmpty, "Empty signature for \(op)")
            XCTAssertFalse(result.moduleName.isEmpty, "Empty module for \(op)")
        }
    }

    // MARK: - 2. Qualified Module Prefix Disambiguation

    func testQualifiedModuleDisambiguation() async throws {
        let repo = await loadedRepository()

        let cases: [(token: String, expectedSymbol: String, modulePrefix: String)] = [
            ("M.fromList", "fromList", "Data.Map"),
            ("Map.fromList", "fromList", "Data.Map"),
            ("T.toUpper", "toUpper", "Data.Text"),
            ("TIO.readFile", "readFile", "Data.Text.IO"),
            ("Gen.list", "list", "Hedgehog.Gen"),
            ("C.ord", "ord", "Data.Char"),
        ]

        for row in cases {
            let result = try XCTUnwrap(
                repo.lookupSymbolForTap(row.token),
                "Expected qualified lookup hit for \(row.token)"
            )
            XCTAssertEqual(result.symbol, row.expectedSymbol, "Symbol mismatch for \(row.token)")
            XCTAssertTrue(
                result.moduleName.hasPrefix(row.modulePrefix),
                "Expected module starting with \(row.modulePrefix) for \(row.token), got \(result.moduleName)"
            )
        }
    }

    func testUnknownSymbolUnderKnownQualifierAliasReturnsNil() async {
        let repo = await loadedRepository()

        let negativeQualifiedCases: [String] = [
            "M.nonExistentMapFuncXYZ",
            "Map.notInDataMap",
            "T.nonExistentTextOp",
            "TIO.fromList",          // real symbol elsewhere, NOT in Data.Text.IO
            "Gen.readFile",          // real symbol elsewhere, NOT in Hedgehog.Gen
            "Range.toUpper",         // real symbol elsewhere, NOT in Hedgehog.Range
            "BS.totallyFakeFunc",
            "STM.notAStmFunction",
        ]

        for token in negativeQualifiedCases {
            XCTAssertNil(
                repo.lookupSymbolForTap(token),
                "Known alias with missing module symbol MUST return nil instead of falling back: \(token)"
            )
        }
    }

    // MARK: - 3. Typeclasses Attach hackageIndexSignature

    func testTypeclassesResolveWithHackageIndexSignature() async throws {
        let repo = await loadedRepository()

        let typeclasses = ["Functor", "Applicative", "Monad", "Eq", "Ord", "Show", "Foldable", "Traversable"]
        for name in typeclasses {
            let result = try XCTUnwrap(repo.lookupSymbolForTap(name), "Expected typeclass hit for \(name)")
            XCTAssertEqual(result.symbol, name)
            XCTAssertEqual(result.typeclassId, name, "Expected typeclassId == \(name)")
            XCTAssertNotNil(
                result.hackageIndexSignature,
                "Typeclass \(name) must attach hackageIndexSignature for direct Hackage jump"
            )
        }
    }

    // MARK: - 4. Case-Class Guard & Negative/Edge Table (≥20 Rows)

    func testCaseClassGuardAndNegativeTable() async throws {
        let repo = await loadedRepository()

        // Maybe (type constructor) must NOT attach lowercase curated `maybe`
        let upperMaybe = try XCTUnwrap(repo.lookupSymbolForTap("Maybe"))
        XCTAssertEqual(upperMaybe.symbol, "Maybe")
        XCTAssertNil(upperMaybe.hackageCuratedId, "Maybe must never bind to lowercase curated maybe")

        let lowerMaybe = try XCTUnwrap(repo.lookupSymbolForTap("maybe"))
        XCTAssertEqual(lowerMaybe.symbol, "maybe")
        XCTAssertTrue(lowerMaybe.signature.contains("Maybe a -> b"))

        // `ord` (Data.Char.ord) must NOT bind to `Ord` typeclass
        let lowerOrd = try XCTUnwrap(repo.lookupSymbolForTap("ord"))
        XCTAssertEqual(lowerOrd.symbol, "ord")
        XCTAssertEqual(lowerOrd.moduleName, "Data.Char")
        XCTAssertNil(lowerOrd.typeclassId, "Data.Char.ord must NOT bind to Ord typeclass")

        let upperOrd = try XCTUnwrap(repo.lookupSymbolForTap("Ord"))
        XCTAssertEqual(upperOrd.typeclassId, "Ord")

        // ≥20 negative & local-variable edge cases that MUST return nil
        let nilCases: [(token: String, label: String)] = [
            ("bs", "local ByteString var must not match BS"),
            ("rs", "local results var must not match RS"),
            ("d1", "local var d1 must not match D1"),
            ("num", "local var num must not match Num"),
            ("functor", "lowercase functor must not match Functor typeclass"),
            ("monad", "lowercase monad must not match Monad typeclass"),
            ("xs", "list local variable"),
            ("ys", "second list local variable"),
            ("acc", "accumulator variable"),
            ("tmpVal", "camelCase local variable"),
            ("userRecord123", "arbitrary identifier"),
            ("", "empty string"),
            ("   \t\n ", "whitespace only"),
            ("( )", "spaced empty parens"),
            ("``", "empty backticks"),
            ("M.", "trailing dot qualifier"),
            (".foo", "leading dot unknown"),
            ("12345", "numeric literal"),
            ("___", "underscores"),
            ("not_a_haskell_symbol_xyz", "unknown snake_case"),
            ("TIO.fromList", "cross-module miss under known alias"),
            ("Gen.nonexistent", "missing symbol under Hedgehog.Gen"),
        ]

        XCTAssertGreaterThanOrEqual(nilCases.count, 20)
        for row in nilCases {
            XCTAssertNil(
                repo.lookupSymbolForTap(row.token),
                "Expected nil for [\(row.label)]: '\(row.token)'"
            )
        }
    }
}
