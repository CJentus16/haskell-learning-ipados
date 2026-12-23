import Foundation
import XCTest
@testable import HaskellLearning

final class HoogleTypeCanonicalizerTests: XCTestCase {

    // MARK: - 1. isTypeSignatureQuery Table (24 Positive & Negative Rows)

    func testIsTypeSignatureQueryTable() {
        let cases: [(query: String, expected: Bool, label: String)] = [
            // Positive cases (ASCII & Unicode)
            ("(a -> b) -> [a] -> [b]", true, "map signature"),
            ("a -> b", true, "simple function arrow"),
            ("Eq a => a -> a -> Bool", true, "constraint + arrow"),
            ("Functor f => f a", true, "constraint fat arrow only"),
            ("map :: (a -> b) -> [a] -> [b]", true, "named double colon"),
            (":: Int", true, "bare double colon"),
            ("(a → b) → [a] → [b]", true, "unicode right arrow"),
            ("Monad m ⇒ m a → (a → m b) → m b", true, "unicode fat arrow + right arrow"),
            ("id ∷ a → a", true, "unicode double colon"),
            ("forall a. a -> a", true, "rank-1 forall with arrow"),
            ("Int ->", true, "trailing arrow"),
            ("=> a", true, "leading fat arrow"),

            // Negative cases
            ("", false, "empty string"),
            ("   \t\n  ", false, "whitespace only"),
            ("map", false, "plain function name"),
            ("foldl'", false, "identifier with prime"),
            ("Functor", false, "typeclass name"),
            ("Data.Map.Strict", false, "qualified module name"),
            ("<$>", false, "infix operator without arrow"),
            (">>=", false, "bind operator without arrow"),
            ("Maybe Int", false, "applied type without arrow or constraint"),
            ("[a]", false, "list type alone"),
            ("(a, b)", false, "tuple type alone"),
            ("单子 折叠", false, "CJK prose query"),
        ]

        XCTAssertGreaterThanOrEqual(cases.count, 20)
        for row in cases {
            XCTAssertEqual(
                HoogleTypeCanonicalizer.isTypeSignatureQuery(row.query),
                row.expected,
                "Failed isTypeSignatureQuery for [\(row.label)]: \(row.query)"
            )
        }
    }

    // MARK: - 2. α-Equivalence Consistency Pairs

    func testAlphaEquivalencePairs() {
        let pairs: [(lhs: String, rhs: String, expectedArity: Int, label: String)] = [
            (
                "(a -> b) -> [a] -> [b]",
                "(x -> y) -> [x] -> [y]",
                2,
                "map renamed type vars"
            ),
            (
                "Functor f => (a -> b) -> f a -> f b",
                "Functor g => (u -> v) -> g u -> g v",
                2,
                "fmap renamed functor & element vars"
            ),
            (
                "Monad m => m a -> (a -> m b) -> m b",
                "Monad f => f x -> (x -> f y) -> f y",
                2,
                "bind (>>=)"
            ),
            (
                "Applicative f => f (a -> b) -> f a -> f b",
                "Applicative g => g (p -> q) -> g p -> g q",
                2,
                "ap (<*>)"
            ),
            (
                "(a -> b -> b) -> b -> [a] -> b",
                "(elem -> acc -> acc) -> acc -> [elem] -> acc",
                3,
                "foldr descriptive var names"
            ),
            (
                "(b -> c) -> (a -> b) -> a -> c",
                "(y -> z) -> (x -> y) -> (x -> z)",
                3,
                "compose (.) right-associative return parens"
            ),
            (
                "forall a b. (a -> b) -> [a] -> [b]",
                "(x -> y) -> [x] -> [y]",
                2,
                "forall quantifier stripped"
            ),
            (
                "∀ a b. (a → b) → [a] → [b]",
                "(x -> y) -> [x] -> [y]",
                2,
                "unicode ∀ and →"
            ),
            (
                "map :: (a -> b) -> [a] -> [b]",
                "(x -> y) -> [x] -> [y]",
                2,
                "leading function name :: stripped"
            ),
            (
                "(.) :: (b -> c) -> (a -> b) -> a -> c",
                "(q -> r) -> (p -> q) -> p -> r",
                3,
                "leading parenthesized operator :: stripped"
            ),
            (
                "((a -> b)) -> ([a]) -> ([b])",
                "(a -> b) -> [a] -> [b]",
                2,
                "redundant outer parens stripped"
            ),
            (
                "Int -> ![a] -> !Int",
                "Int -> [a] -> Int",
                2,
                "strictness bangs stripped"
            ),
        ]

        for pair in pairs {
            guard let c1 = HoogleTypeCanonicalizer.canonicalize(pair.lhs),
                  let c2 = HoogleTypeCanonicalizer.canonicalize(pair.rhs) else {
                XCTFail("Expected both sides to canonicalize for [\(pair.label)]")
                continue
            }
            XCTAssertEqual(c1.alphaSkeleton, c2.alphaSkeleton, "α-skeleton mismatch for [\(pair.label)]")
            XCTAssertEqual(c1.arity, pair.expectedArity, "Unexpected arity for [\(pair.label)]")
            XCTAssertEqual(c2.arity, pair.expectedArity, "Unexpected rhs arity for [\(pair.label)]")
        }
    }

    func testNonAlphaEquivalentSignaturesRemainDistinct() {
        let distinctPairs: [(String, String, String)] = [
            ("(a -> b) -> [a] -> [b]", "(a -> b) -> [b] -> [a]", "swapped list element vars"),
            ("a -> b -> a", "a -> b -> b", "const vs flip const"),
            ("Int -> [a] -> [a]", "Int -> [a] -> a", "take vs index"),
            ("Maybe a -> [a]", "[a] -> Maybe a", "reversed direction"),
            ("(a, b) -> a", "(a, b) -> b", "fst vs snd"),
            ("Either a b -> Maybe b", "Either a b -> Maybe a", "right vs left projection"),
        ]

        for (lhs, rhs, label) in distinctPairs {
            let c1 = HoogleTypeCanonicalizer.canonicalize(lhs)
            let c2 = HoogleTypeCanonicalizer.canonicalize(rhs)
            XCTAssertNotNil(c1, label)
            XCTAssertNotNil(c2, label)
            XCTAssertNotEqual(c1?.alphaSkeleton, c2?.alphaSkeleton, "Should differ: \(label)")
        }
    }

    // MARK: - 3. Argument-Order Independence (reorderedFingerprint)

    func testArgumentOrderIndependenceReorderedFingerprint() {
        let matchingPairs: [(String, String, String)] = [
            (
                "(a -> b) -> [a] -> [b]",
                "[x] -> (x -> y) -> [y]",
                "map vs flipped map"
            ),
            (
                "Int -> [a] -> [a]",
                "[x] -> Int -> [x]",
                "take vs flipped take"
            ),
            (
                "a -> b -> a",
                "y -> x -> x",
                "const vs flip const"
            ),
            (
                "(a -> b -> c) -> [a] -> [b] -> [c]",
                "[x] -> [y] -> (x -> y -> z) -> [z]",
                "zipWith 3-arg permutation"
            ),
            (
                "Ord k => k -> Map k v -> Maybe v",
                "Map key val -> key -> Maybe val",
                "Map.lookup swapped args"
            ),
            (
                "Monad m => m a -> (a -> m b) -> m b",
                "(x -> f y) -> f x -> f y",
                "(>>=) vs (=<<)"
            ),
        ]

        for (lhs, rhs, label) in matchingPairs {
            guard let c1 = HoogleTypeCanonicalizer.canonicalize(lhs),
                  let c2 = HoogleTypeCanonicalizer.canonicalize(rhs) else {
                XCTFail("Failed to canonicalize pair: \(label)")
                continue
            }
            XCTAssertNotNil(c1.reorderedFingerprint, "Expected non-nil fingerprint for \(label)")
            XCTAssertEqual(
                c1.reorderedFingerprint,
                c2.reorderedFingerprint,
                "Expected identical reorderedFingerprint for \(label)"
            )
            XCTAssertNotEqual(c1.alphaSkeleton, c2.alphaSkeleton, "Order-sensitive α-skeleton should differ for \(label)")
        }

        // Single-argument and nullary signatures have nil reorderedFingerprint
        XCTAssertNil(HoogleTypeCanonicalizer.canonicalize("a -> a")?.reorderedFingerprint)
        XCTAssertNil(HoogleTypeCanonicalizer.canonicalize("Int")?.reorderedFingerprint)

        // Different return type must not share a reordered fingerprint
        let retA = HoogleTypeCanonicalizer.canonicalize("Int -> String -> Bool")
        let retB = HoogleTypeCanonicalizer.canonicalize("Int -> Bool -> String")
        XCTAssertNotEqual(retA?.reorderedFingerprint, retB?.reorderedFingerprint)
    }

    // MARK: - 4. Constraint Handling & Order Invariance

    func testConstraintExtractionAndOrderInvariance() throws {
        let c1 = try XCTUnwrap(HoogleTypeCanonicalizer.canonicalize("(Eq a, Ord b) => a -> b -> Bool"))
        let c2 = try XCTUnwrap(HoogleTypeCanonicalizer.canonicalize("(Ord b, Eq a) => a -> b -> Bool"))

        XCTAssertEqual(c1.alphaSkeleton, c2.alphaSkeleton)
        XCTAssertEqual(c1.reorderedFingerprint, c2.reorderedFingerprint)
        XCTAssertEqual(Set(c1.constraints), Set(["eq", "ord"]))
        XCTAssertEqual(Set(c1.constraints), Set(c2.constraints))

        // Duplicate constraints deduplicated & lowercased
        let dup = try XCTUnwrap(HoogleTypeCanonicalizer.canonicalize("(Eq a, Eq b, Show a) => a -> b -> String"))
        XCTAssertEqual(dup.constraints, ["eq", "show"])

        // Nested/chained fat arrows use the last top-level `=>`
        let chained = try XCTUnwrap(HoogleTypeCanonicalizer.canonicalize("Functor f => Foldable f => (a -> b) -> f a -> [b]"))
        XCTAssertEqual(Set(chained.constraints), Set(["functor", "foldable"]))
        XCTAssertEqual(chained.arity, 2)
    }

    // MARK: - 5. canonicalizeAll Multi-Line Blocks

    func testCanonicalizeAllMultiLineBlocks() {
        let block = """
        -- Functor class definition
        class Functor f where
          fmap :: (a -> b) -> f a -> f b
          (<$) :: a -> f b -> f a
          -- Duplicate α-equivalent signature should be deduplicated
          mapF :: (x -> y) -> g x -> g y
        data Maybe a = Nothing | Just a
        newtype Identity a = Identity a
        type String = [Char]
        """

        let results = HoogleTypeCanonicalizer.canonicalizeAll(from: block)
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results[0].alphaSkeleton, "($0->$1)->$2 $0->$2 $1")
        XCTAssertEqual(results[1].alphaSkeleton, "$0->$1 $2->$1 $0")

        // Single-line and empty inputs
        XCTAssertTrue(HoogleTypeCanonicalizer.canonicalizeAll(from: "").isEmpty)
        XCTAssertEqual(HoogleTypeCanonicalizer.canonicalizeAll(from: "a -> b -> a").count, 1)
    }

    // MARK: - 6. Edge-Case & Malformed Signature Resilience (≥20 Rows)

    func testEdgeAndMalformedInputsResilience() {
        let cases: [(input: String, expectNil: Bool, expectedArity: Int?, label: String)] = [
            ("", true, nil, "empty string"),
            ("    \n\t  ", true, nil, "whitespace only"),
            ("Eq a =>", true, nil, "constraint with empty body"),
            ("forall a.", true, nil, "forall with empty body"),
            ("forall a b .", true, nil, "spaced forall with empty body"),
            ("->", true, nil, "bare arrow"),
            ("-> ->", true, nil, "multiple bare arrows"),
            ("=> =>", true, nil, "multiple bare fat arrows"),
            ("!!", true, nil, "only strictness bangs"),
            ("foo ::", false, 0, "trailing double colon retains lhs token"),
            ("Int", false, 0, "nullary concrete type"),
            ("()", false, 0, "unit type"),
            ("() -> ()", false, 1, "unit to unit"),
            ("(a, b) -> (b, a)", false, 1, "tuple swap keeps parens around comma"),
            ("((a -> b) -> c) -> d", false, 1, "higher-order nested arrow"),
            ("forall a b", false, 0, "unterminated forall without dot"),
            ("(((a -> b", false, 0, "unclosed parens keeps arrow nested and does not crash"),
            ("a -> b)))", false, 1, "extra closing parens does not crash"),
            ("[a -> b", false, 0, "unclosed bracket keeps arrow nested and does not crash"),
            ("{a -> b}", false, 0, "braces around arrow treated as nested"),
            ("a -> (forall b. b -> a)", false, 2, "higher-rank forall inside right-associative parens normalizes to arity 2"),
            ("a_1 -> b' -> c2", false, 2, "underscores, primes, digits in type vars"),
            ("Int -> # -> Bool", false, 2, "symbolic token in type"),
            ("单子 -> 值", false, 1, "non-ASCII CJK characters resilient"),
        ]

        XCTAssertGreaterThanOrEqual(cases.count, 20)
        for row in cases {
            let result = HoogleTypeCanonicalizer.canonicalize(row.input)
            if row.expectNil {
                XCTAssertNil(result, "Expected nil for [\(row.label)]: \(row.input)")
            } else {
                XCTAssertNotNil(result, "Expected non-nil for [\(row.label)]: \(row.input)")
                if let expectedArity = row.expectedArity {
                    XCTAssertEqual(result?.arity, expectedArity, "Unexpected arity for [\(row.label)]")
                }
            }
        }
    }
}
