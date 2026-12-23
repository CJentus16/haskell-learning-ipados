import Foundation

// MARK: - GeckoGraph (2024) Visual Type-Language AST & O(n) Parser

/// Structural AST for Haskell type signatures powering `GeckoTypeSignatureDiagram`.
/// Expresses polymorphic type variables, functorial/monadic containers, right-associative
/// curried function arrows, higher-order function slots, tuples, lists, and typed holes.
indirect enum GeckoTypeNode: Equatable, Hashable, Sendable {
    case typeVar(String)
    case concrete(String)
    case container(wrapper: String, args: [GeckoTypeNode])
    case function(from: GeckoTypeNode, to: GeckoTypeNode)
    case hole
    case tuple([GeckoTypeNode])
    case list(GeckoTypeNode)

    /// Exact lambda-calculus / Haskell function order:
    /// - `0`: value (`a`, `[a]`, `m a`, `Int`)
    /// - `1`: first-order function (`a -> b`, `Int -> Int -> Int`, `m a -> t m a`)
    /// - `2`: higher-order function (`(a -> b) -> f a -> f b`, `f (a -> b) -> f a -> f b`, `m a -> (a -> m b) -> m b`)
    /// - `3+`: higher-order combinator (`((a -> b) -> c) -> d`)
    var functionOrder: Int {
        switch self {
        case .typeVar, .concrete, .hole:
            return 0
        case .list(let element):
            return element.functionOrder
        case .tuple(let elements):
            return elements.map(\.functionOrder).max() ?? 0
        case .container(_, let args):
            return args.map(\.functionOrder).max() ?? 0
        case .function(let from, let to):
            return max(from.functionOrder + 1, to.functionOrder)
        }
    }

    var functionOrderLabel: String {
        switch functionOrder {
        case 0: return "0阶 值"
        case 1: return "1阶 函数"
        case 2: return "2阶 高阶函数"
        case 3: return "3阶 组合子"
        default: return "\(functionOrder)阶 组合子"
        }
    }

    /// Flattens a right-associative arrow chain (`A -> B -> C`) into curried parameter sockets and return node.
    var curriedChain: (arguments: [GeckoTypeNode], result: GeckoTypeNode) {
        var args: [GeckoTypeNode] = []
        var cursor = self
        while case .function(let from, let to) = cursor {
            args.append(from)
            cursor = to
        }
        return (args, cursor)
    }

    /// True if this node is itself a function or wraps a function (e.g., `f (a -> b)` or `m (a, w -> w)`).
    var containsFunction: Bool {
        switch self {
        case .typeVar, .concrete, .hole:
            return false
        case .function:
            return true
        case .list(let element):
            return element.containsFunction
        case .tuple(let elements):
            return elements.contains(where: \.containsFunction)
        case .container(_, let args):
            return args.contains(where: \.containsFunction)
        }
    }

    /// Collects distinct value-level polymorphic type variables in left-to-right appearance order.
    func collectTypeVariables(into result: inout [String], seen: inout Set<String>) {
        switch self {
        case .typeVar(let name):
            if seen.insert(name).inserted {
                result.append(name)
            }
        case .concrete, .hole:
            break
        case .list(let element):
            element.collectTypeVariables(into: &result, seen: &seen)
        case .tuple(let elements):
            for elem in elements {
                elem.collectTypeVariables(into: &result, seen: &seen)
            }
        case .container(_, let args):
            for arg in args {
                arg.collectTypeVariables(into: &result, seen: &seen)
            }
        case .function(let from, let to):
            from.collectTypeVariables(into: &result, seen: &seen)
            to.collectTypeVariables(into: &result, seen: &seen)
        }
    }

    var distinctTypeVariables: [String] {
        var result: [String] = []
        var seen: Set<String> = []
        collectTypeVariables(into: &result, seen: &seen)
        return result
    }

    var compactSummary: String {
        switch self {
        case .typeVar(let name), .concrete(let name):
            return name
        case .hole:
            return "_"
        case .list(let element):
            return "[\(element.compactSummary)]"
        case .tuple(let elements):
            return "(\(elements.map(\.compactSummary).joined(separator: ", ")))"
        case .container(let wrapper, let args):
            let renderedArgs = args.map { arg -> String in
                switch arg {
                case .function, .container:
                    return "(\(arg.compactSummary))"
                default:
                    return arg.compactSummary
                }
            }.joined(separator: " ")
            return "\(wrapper) \(renderedArgs)"
        case .function(let from, let to):
            let lhs: String = {
                if case .function = from { return "(\(from.compactSummary))" }
                return from.compactSummary
            }()
            return "\(lhs) -> \(to.compactSummary)"
        }
    }
}

struct ParsedGeckoSignature: Equatable, Sendable {
    let methodName: String?
    let constraint: String?
    let root: GeckoTypeNode
}

struct TypeclassPrimaryMethod: Equatable, Sendable {
    let methodName: String
    let typeSignature: String
}

/// Deterministic, linear-time O(n) lexer and recursive-descent parser for Haskell type signatures.
/// Thread-safe memoization guarantees O(1) lookups across theme toggles, font-scale changes, and candidate taps.
enum GeckoTypeSignatureParser {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var parsedSignatures: [String: ParsedGeckoSignature] = [:]
        var primaryMethods: [String: TypeclassPrimaryMethod?] = [:]
        var didPrewarm: Bool = false
    }

    private static let cache = CacheBox()

    /// Pre-parses all 24 typeclass primary signatures and all 20 Typed Hole + candidate signatures
    /// once off-main-thread so switching holes or opening the specimen sheet hits 100% O(1) cache.
    static func prewarm(dataset: TypeclassGraphDataset) {
        cache.lock.lock()
        let alreadyDone = cache.didPrewarm
        if !alreadyDone {
            cache.didPrewarm = true
        }
        cache.lock.unlock()
        guard !alreadyDone else { return }

        for node in dataset.nodes {
            if let primary = extractPrimaryMethod(for: node) {
                _ = parse(primary.typeSignature)
            }
        }
        for hole in dataset.typedHoles {
            _ = parse(hole.inferredHoleType)
            for candidate in hole.candidates {
                _ = parse(candidate.typeSignature)
            }
        }
    }

    private enum Token: Equatable {
        case arrow
        case lParen
        case rParen
        case lBracket
        case rBracket
        case comma
        case underscore
        case ident(String)
    }

    /// Preferred canonical defining combinator for each Typeclassopedia node so the visual diagram
    /// immediately contrasts `Functor`, `Applicative`, `Monad`, `Contravariant`, `Bifunctor`, `Traversable`, etc.
    private static let preferredPrimaryMethodByTypeclass: [String: String] = [
        "Eq": "(==)",
        "Ord": "compare",
        "Show": "show",
        "Semigroup": "(<>)",
        "Monoid": "mempty",
        "Functor": "fmap",
        "Applicative": "(<*>)",
        "Alternative": "(<|>)",
        "Monad": "(>>=)",
        "MonadFail": "fail",
        "MonadPlus": "mplus",
        "MonadFix": "mfix",
        "MonadTrans": "lift",
        "MonadIO": "liftIO",
        "MonadReader": "local",
        "MonadState": "state",
        "MonadWriter": "listen",
        "MonadError": "catchError",
        "Contravariant": "contramap",
        "Bifunctor": "bimap",
        "Foldable": "foldMap",
        "Bifoldable": "bifoldMap",
        "Traversable": "traverse",
        "Bitraversable": "bitraverse",
        "Category": "(.)",
        "Arrow": "arr",
        "Profunctor": "dimap",
        "Comonad": "extend"
    ]

    /// Extracts the primary defining method signature from a `TypeclassNode`'s `coreSignature`.
    static func extractPrimaryMethod(for node: TypeclassNode) -> TypeclassPrimaryMethod? {
        cache.lock.lock()
        if let hit = cache.primaryMethods[node.id] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let computed = computePrimaryMethod(for: node)

        cache.lock.lock()
        cache.primaryMethods[node.id] = computed
        cache.lock.unlock()
        return computed
    }

    private static func computePrimaryMethod(for node: TypeclassNode) -> TypeclassPrimaryMethod? {
        let lines = node.coreSignature.split(separator: "\n", omittingEmptySubsequences: true)
        var candidates: [TypeclassPrimaryMethod] = []

        for rawLine in lines {
            let trimmed = stripLineComment(String(rawLine)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !trimmed.hasPrefix("class "),
                  !trimmed.hasPrefix("instance "),
                  !trimmed.hasPrefix("type "),
                  !trimmed.hasPrefix("data "),
                  let split = splitTopLevel(trimmed, delimiter: "::") else {
                continue
            }

            let rawNames = split.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let sig = split.right.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawNames.isEmpty, !sig.isEmpty else { continue }

            // Handle grouped method declarations like `(<), (<=), (>), (>=) :: a -> a -> Bool`
            let firstMethodName = rawNames
                .split(separator: ",", maxSplits: 1)
                .first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? rawNames

            candidates.append(TypeclassPrimaryMethod(methodName: firstMethodName, typeSignature: sig))
        }

        guard !candidates.isEmpty else { return nil }

        if let preferred = preferredPrimaryMethodByTypeclass[node.id],
           let matched = candidates.first(where: { $0.methodName == preferred }) {
            return matched
        }

        // Deterministic fallback: pick the structurally richest (highest function order) method, preserving order on ties.
        return candidates.max { lhs, rhs in
            parse(lhs.typeSignature).root.functionOrder < parse(rhs.typeSignature).root.functionOrder
        } ?? candidates.first
    }

    static func parse(_ rawInput: String) -> ParsedGeckoSignature {
        cache.lock.lock()
        if let hit = cache.parsedSignatures[rawInput] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = computeParsedSignature(rawInput)

        cache.lock.lock()
        if cache.parsedSignatures.count >= 512 {
            cache.parsedSignatures.removeAll(keepingCapacity: true)
        }
        cache.parsedSignatures[rawInput] = parsed
        cache.lock.unlock()
        return parsed
    }

    private static func computeParsedSignature(_ rawInput: String) -> ParsedGeckoSignature {
        let cleaned = stripTrailingProseAnnotation(stripLineComment(rawInput))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var methodName: String? = nil
        var remainder = cleaned

        if let colonSplit = splitTopLevel(remainder, delimiter: "::") {
            let lhs = colonSplit.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = colonSplit.right.trimmingCharacters(in: .whitespacesAndNewlines)
            if !lhs.isEmpty, !rhs.isEmpty {
                methodName = lhs
                remainder = rhs
            }
        }

        var constraints: [String] = []
        while let arrowSplit = splitTopLevel(remainder, delimiter: "=>") {
            let lhs = arrowSplit.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = arrowSplit.right.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lhs.isEmpty, !rhs.isEmpty else { break }
            constraints.append(lhs)
            remainder = rhs
        }
        let constraint = constraints.isEmpty ? nil : constraints.joined(separator: " => ")

        let tokens = tokenize(remainder)
        guard !tokens.isEmpty else {
            let fallback: GeckoTypeNode = remainder == "_" ? .hole : .concrete(remainder.isEmpty ? "()" : remainder)
            return ParsedGeckoSignature(methodName: methodName, constraint: constraint, root: fallback)
        }

        var cursor = 0
        let root = parseType(tokens: tokens, cursor: &cursor)
        return ParsedGeckoSignature(methodName: methodName, constraint: constraint, root: root)
    }

    // MARK: - Preprocessing (Strictly O(n))

    private static func stripLineComment(_ text: String) -> String {
        let chars = Array(text)
        var i = 0
        while i + 1 < chars.count {
            if chars[i] == "-" && chars[i + 1] == "-" {
                return String(chars[0..<i])
            }
            i += 1
        }
        return text
    }

    /// Removes trailing Chinese prose annotations such as `a -> a  (统一为 e ~ String)` while
    /// preserving real Haskell tuple or parenthesized type expressions.
    private static func stripTrailingProseAnnotation(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.last == ")" else { return trimmed }
        let chars = Array(trimmed)
        var depth = 0
        var openIndex: Int? = nil
        for i in stride(from: chars.count - 1, through: 0, by: -1) {
            if chars[i] == ")" {
                depth += 1
            } else if chars[i] == "(" {
                depth -= 1
                if depth == 0 {
                    openIndex = i
                    break
                }
            }
        }
        guard let start = openIndex, start > 0 else { return trimmed }
        let inner = chars[(start + 1)..<(chars.count - 1)]
        let containsNonASCII = inner.contains { scalarChar in
            scalarChar.unicodeScalars.contains { $0.value > 0x7F }
        }
        if containsNonASCII {
            return String(chars[0..<start]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private static func splitTopLevel(_ text: String, delimiter: String) -> (left: String, right: String)? {
        let chars = Array(text)
        let delim = Array(delimiter)
        guard delim.count == 2, chars.count >= 2 else { return nil }
        var parenDepth = 0
        var bracketDepth = 0
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "(" {
                parenDepth += 1
            } else if ch == ")" {
                parenDepth = max(0, parenDepth - 1)
            } else if ch == "[" {
                bracketDepth += 1
            } else if ch == "]" {
                bracketDepth = max(0, bracketDepth - 1)
            } else if parenDepth == 0 && bracketDepth == 0 && i + 1 < chars.count &&
                        ch == delim[0] && chars[i + 1] == delim[1] {
                return (
                    left: String(chars[0..<i]),
                    right: String(chars[(i + 2)..<chars.count])
                )
            }
            i += 1
        }
        return nil
    }

    // MARK: - Single-Pass O(n) Tokenizer

    private static func tokenize(_ source: String) -> [Token] {
        let chars = Array(source)
        var tokens: [Token] = []
        tokens.reserveCapacity(max(8, chars.count / 2))

        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch.isWhitespace {
                i += 1
                continue
            }
            if ch == "-" && i + 1 < chars.count && chars[i + 1] == ">" {
                tokens.append(.arrow)
                i += 2
                continue
            }
            if ch == "→" {
                tokens.append(.arrow)
                i += 1
                continue
            }
            switch ch {
            case "(":
                tokens.append(.lParen)
                i += 1
            case ")":
                tokens.append(.rParen)
                i += 1
            case "[":
                tokens.append(.lBracket)
                i += 1
            case "]":
                tokens.append(.rBracket)
                i += 1
            case ",":
                tokens.append(.comma)
                i += 1
            case "_":
                // Standalone `_` is a typed hole; `_foo` is a named hole/ident
                let start = i
                i += 1
                while i < chars.count && isIdentContinuation(chars[i]) {
                    i += 1
                }
                if i == start + 1 {
                    tokens.append(.underscore)
                } else {
                    tokens.append(.ident(String(chars[start..<i])))
                }
            default:
                if isIdentStart(ch) {
                    let start = i
                    i += 1
                    while i < chars.count && isIdentContinuation(chars[i]) {
                        i += 1
                    }
                    tokens.append(.ident(String(chars[start..<i])))
                } else {
                    // Gracefully skip unrecognized punctuation so we always terminate in O(n)
                    i += 1
                }
            }
        }
        return tokens
    }

    private static func isIdentStart(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
    }

    private static func isIdentContinuation(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || (v >= 48 && v <= 57) || v == 39 || v == 95
    }

    // MARK: - O(n) Recursive-Descent Parser

    private static func parseType(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode {
        guard depth < 16 else {
            if cursor < tokens.count { cursor += 1 }
            return .concrete("…")
        }
        let lhs = parseApp(tokens: tokens, cursor: &cursor, depth: depth + 1)
        if cursor < tokens.count && tokens[cursor] == .arrow {
            cursor += 1
            let rhs = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            return .function(from: lhs, to: rhs)
        }
        return lhs
    }

    private static func parseApp(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode {
        guard depth < 16 else {
            if cursor < tokens.count { cursor += 1 }
            return .concrete("…")
        }
        var atoms: [GeckoTypeNode] = []
        while cursor < tokens.count {
            switch tokens[cursor] {
            case .arrow, .rParen, .rBracket, .comma:
                break
            default:
                if let atom = parseAtom(tokens: tokens, cursor: &cursor, depth: depth + 1) {
                    atoms.append(atom)
                    continue
                }
            }
            break
        }

        guard let first = atoms.first else {
            return .concrete("()")
        }
        if atoms.count == 1 {
            return first
        }
        let args = Array(atoms.dropFirst())
        switch first {
        case .typeVar(let wrapper), .concrete(let wrapper):
            return .container(wrapper: wrapper, args: args)
        default:
            return .container(wrapper: first.compactSummary, args: args)
        }
    }

    private static func parseAtom(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode? {
        guard cursor < tokens.count, depth < 16 else { return nil }
        switch tokens[cursor] {
        case .underscore:
            cursor += 1
            return .hole

        case .ident(let name):
            cursor += 1
            if let first = name.first, first.isLowercase {
                return .typeVar(name)
            }
            if name.hasPrefix("_") {
                return .hole
            }
            return .concrete(name)

        case .lParen:
            cursor += 1
            if cursor < tokens.count && tokens[cursor] == .rParen {
                cursor += 1
                return .concrete("()")
            }
            // Handle `(->)` operator type if encountered
            if cursor < tokens.count && tokens[cursor] == .arrow {
                cursor += 1
                if cursor < tokens.count && tokens[cursor] == .rParen {
                    cursor += 1
                }
                return .concrete("(->)")
            }
            let first = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            if cursor < tokens.count && tokens[cursor] == .comma {
                var elements: [GeckoTypeNode] = [first]
                while cursor < tokens.count && tokens[cursor] == .comma {
                    cursor += 1
                    elements.append(parseType(tokens: tokens, cursor: &cursor, depth: depth + 1))
                }
                if cursor < tokens.count && tokens[cursor] == .rParen {
                    cursor += 1
                }
                return .tuple(elements)
            }
            if cursor < tokens.count && tokens[cursor] == .rParen {
                cursor += 1
            }
            return first

        case .lBracket:
            cursor += 1
            if cursor < tokens.count && tokens[cursor] == .rBracket {
                cursor += 1
                return .concrete("[]")
            }
            let element = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            if cursor < tokens.count && tokens[cursor] == .rBracket {
                cursor += 1
            }
            return .list(element)

        case .arrow, .rParen, .rBracket, .comma:
            return nil
        }
    }
}
