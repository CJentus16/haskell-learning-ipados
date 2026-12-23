import Foundation

// MARK: - Pure-Swift Hoogle α-Equivalent & Argument-Order-Independent Type Canonicalizer

public struct HoogleCanonicalType: Equatable, Hashable, Sendable {
    public let alphaSkeleton: String
    public let alphaSkeletonUTF8: [UInt8]
    public let reorderedFingerprint: String?
    public let constraints: [String]
    public let arity: Int

    public init(
        alphaSkeleton: String,
        reorderedFingerprint: String?,
        constraints: [String],
        arity: Int
    ) {
        self.alphaSkeleton = alphaSkeleton
        self.alphaSkeletonUTF8 = Array(alphaSkeleton.utf8)
        self.reorderedFingerprint = reorderedFingerprint
        self.constraints = constraints
        self.arity = arity
    }
}

public enum HoogleTypeCanonicalizer {
    private enum Token: Equatable {
        case arrow          // ->
        case fatArrow       // =>
        case doubleColon    // ::
        case forallKw       // forall
        case lparen         // (
        case rparen         // )
        case lbracket       // [
        case rbracket       // ]
        case lbrace         // {
        case rbrace         // }
        case comma          // ,
        case dot            // .
        case typeVar(String)
        case typeCon(String)
        case symbol(String)
    }

    /// Returns true when the user query looks like a Haskell type signature query
    /// (containing `->`, `=>`, `::`, or Unicode equivalents `→`, `⇒`, `∷`).
    public static func isTypeSignatureQuery(_ raw: String) -> Bool {
        raw.contains("->")
            || raw.contains("=>")
            || raw.contains("::")
            || raw.contains("→")
            || raw.contains("⇒")
            || raw.contains("∷")
    }

    /// Extracts and canonicalizes all individual Haskell type signatures from a potentially
    /// multi-line curated signature block (e.g. `class Functor f where\n  fmap :: ...`).
    public static func canonicalizeAll(from rawBlock: String) -> [HoogleCanonicalType] {
        guard !rawBlock.isEmpty else { return [] }
        let lines = rawBlock.split(whereSeparator: \.isNewline)
        var results: [HoogleCanonicalType] = []
        var seenSkeletons: Set<String> = []

        if lines.count <= 1 {
            if let single = canonicalize(rawBlock) {
                return [single]
            }
            return []
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("--"), !line.hasPrefix("class "), !line.hasPrefix("data "),
                  !line.hasPrefix("newtype "), !line.hasPrefix("type ") else { continue }
            guard line.contains("::") || line.contains("->") || line.contains("=>") else { continue }
            if let canonical = canonicalize(line), seenSkeletons.insert(canonical.alphaSkeleton).inserted {
                results.append(canonical)
            }
        }
        return results
    }

    /// Canonicalizes a single Haskell type signature into:
    /// 1. Deterministic left-to-right α-normalized skeleton (`($0->$1)->[$0]->[$1]`).
    /// 2. Variable-order-independent argument-multiset fingerprint for `flip` / reordered-argument queries.
    /// 3. Lowercased constraint class names for optional tie-breaking bonus.
    public static func canonicalize(_ raw: String) -> HoogleCanonicalType? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var tokens = tokenize(trimmed)
        guard !tokens.isEmpty else { return nil }

        // 1. Strip leading `name ::` or `(op) ::` at depth 0 before any `->`, `=>`, or `forall`.
        tokens = stripLeadingNameDoubleColon(tokens)
        guard !tokens.isEmpty else { return nil }

        // 2. Strip `forall ... .` quantifiers (both top-level and higher-rank).
        tokens = stripForallClauses(tokens)
        guard !tokens.isEmpty else { return nil }

        // 3. Strip top-level `Constraint =>` context while preserving constraint names for bonus scoring.
        let (constraints, bodyTokens) = extractConstraintsAndBody(tokens)
        guard !bodyTokens.isEmpty else { return nil }

        // 4. Split top-level `->` respecting nested `(...)`, `[...]`, `{...}` and right-associativity.
        let rawParts = splitTopLevelArrows(bodyTokens)
        guard !rawParts.isEmpty else { return nil }

        let cleanedParts: [[Token]] = rawParts.enumerated().map { idx, part in
            let isReturn = (idx == rawParts.count - 1)
            let unwrapped = unwrapRedundantOuterParens(part)
            if !isReturn && containsTopLevelArrow(unwrapped) {
                var wrapped: [Token] = []
                wrapped.reserveCapacity(unwrapped.count + 2)
                wrapped.append(.lparen)
                wrapped.append(contentsOf: unwrapped)
                wrapped.append(.rparen)
                return wrapped
            }
            return unwrapped
        }

        // 5. Left-to-right α-normalization (`$0`, `$1`, `$2`, ...).
        var alphaVarMap: [String: Int] = [:]
        var alphaParts: [String] = []
        alphaParts.reserveCapacity(cleanedParts.count)
        for part in cleanedParts {
            alphaParts.append(renderTokens(part, varMap: &alphaVarMap, bindNewVars: true))
        }
        let alphaSkeleton = alphaParts.joined(separator: "->")
        guard !alphaSkeleton.isEmpty else { return nil }

        let arity = max(0, cleanedParts.count - 1)

        // 6. Argument-order-independent fingerprint (for >= 2 arguments, e.g. `flip` or reordered params).
        let reorderedFingerprint = buildReorderedFingerprint(arity: arity, cleanedParts: cleanedParts)

        return HoogleCanonicalType(
            alphaSkeleton: alphaSkeleton,
            reorderedFingerprint: reorderedFingerprint,
            constraints: constraints,
            arity: arity
        )
    }

    private static func buildReorderedFingerprint(arity: Int, cleanedParts: [[Token]]) -> String? {
        guard arity >= 2, let returnTokens = cleanedParts.last else { return nil }
        let argTokensList = Array(cleanedParts.dropLast())
        var rMap: [String: Int] = [:]
        let renderedRet = renderTokens(returnTokens, varMap: &rMap, bindNewVars: true)

        let shapedArgs: [(shape: String, tokens: [Token])] = argTokensList.map { arg in
            var readOnlyMap = rMap
            let shape = renderTokens(arg, varMap: &readOnlyMap, bindNewVars: false)
            return (shape, arg)
        }
        let sortedArgs = shapedArgs.sorted { $0.shape < $1.shape }

        var renderedArgs: [String] = []
        renderedArgs.reserveCapacity(sortedArgs.count)
        for item in sortedArgs {
            renderedArgs.append(renderTokens(item.tokens, varMap: &rMap, bindNewVars: true))
        }
        renderedArgs.sort()
        return "\(renderedRet)||\(renderedArgs.joined(separator: "|"))"
    }

    // MARK: - Tokenizer & AST Helpers

    @inline(__always)
    private static func isASCIIWhitespace(_ b: UInt8) -> Bool {
        b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D
    }

    @inline(__always)
    private static func isLowerASCII(_ b: UInt8) -> Bool {
        b >= 0x61 && b <= 0x7A
    }

    @inline(__always)
    private static func isUpperASCII(_ b: UInt8) -> Bool {
        b >= 0x41 && b <= 0x5A
    }

    @inline(__always)
    private static func isDigitASCII(_ b: UInt8) -> Bool {
        b >= 0x30 && b <= 0x39
    }

    @inline(__always)
    private static func isIdentContinue(_ b: UInt8) -> Bool {
        isLowerASCII(b) || isUpperASCII(b) || isDigitASCII(b) || b == 0x5F /* _ */ || b == 0x27 /* ' */
    }

    @inline(__always)
    private static func matchUnicodeOperator(in bytes: [UInt8], at i: Int) -> Token? {
        guard bytes[i] == 0xE2, i + 2 < bytes.count else { return nil }
        let b1 = bytes[i + 1]
        let b2 = bytes[i + 2]
        if b1 == 0x86 && b2 == 0x92 { return .arrow }
        if b1 == 0x87 && b2 == 0x92 { return .fatArrow }
        if b1 == 0x88 && b2 == 0xB7 { return .doubleColon }
        if b1 == 0x88 && b2 == 0x80 { return .forallKw }
        return nil
    }

    @inline(__always)
    private static func matchTwoByteASCIIOperator(in bytes: [UInt8], at i: Int) -> Token? {
        guard i + 1 < bytes.count else { return nil }
        let b = bytes[i]
        let b1 = bytes[i + 1]
        if b == 0x2D && b1 == 0x3E { return .arrow }        // ->
        if b == 0x3D && b1 == 0x3E { return .fatArrow }     // =>
        if b == 0x3A && b1 == 0x3A { return .doubleColon }  // ::
        return nil
    }

    @inline(__always)
    private static func singleBytePunctuationToken(for b: UInt8) -> Token? {
        switch b {
        case 0x28: return .lparen      // (
        case 0x29: return .rparen      // )
        case 0x5B: return .lbracket    // [
        case 0x5D: return .rbracket    // ]
        case 0x7B: return .lbrace      // {
        case 0x7D: return .rbrace      // }
        case 0x2C: return .comma       // ,
        case 0x2E: return .dot         // .
        default: return nil
        }
    }

    private static func scanIdentifierOrNumberToken(
        in bytes: [UInt8],
        from start: Int
    ) -> (token: Token, nextIndex: Int)? {
        let count = bytes.count
        let b = bytes[start]

        if isLowerASCII(b) || b == 0x5F {
            var i = start + 1
            while i < count && isIdentContinue(bytes[i]) { i += 1 }
            let word = String(decoding: bytes[start..<i], as: UTF8.self)
            return (word == "forall" ? .forallKw : .typeVar(word), i)
        }

        if isUpperASCII(b) {
            var i = start + 1
            while i < count && isIdentContinue(bytes[i]) { i += 1 }
            return (.typeCon(String(decoding: bytes[start..<i], as: UTF8.self)), i)
        }

        if isDigitASCII(b) {
            var i = start + 1
            while i < count && isDigitASCII(bytes[i]) { i += 1 }
            return (.symbol(String(decoding: bytes[start..<i], as: UTF8.self)), i)
        }

        return nil
    }

    private static func scanSymbolToken(
        in bytes: [UInt8],
        from start: Int
    ) -> (token: Token, nextIndex: Int) {
        let count = bytes.count
        var i = start + 1
        while i < count {
            let c = bytes[i]
            if isASCIIWhitespace(c) || isIdentContinue(c)
                || c == 0x28 || c == 0x29 || c == 0x5B || c == 0x5D
                || c == 0x7B || c == 0x7D || c == 0x2C || c == 0x2E || c == 0x21 {
                break
            }
            if matchTwoByteASCIIOperator(in: bytes, at: i) != nil {
                break
            }
            i += 1
        }
        return (.symbol(String(decoding: bytes[start..<i], as: UTF8.self)), i)
    }

    private static func tokenize(_ raw: String) -> [Token] {
        let bytes = Array(raw.utf8)
        let count = bytes.count
        var tokens: [Token] = []
        tokens.reserveCapacity(min(count / 2 + 4, 64))

        var i = 0
        while i < count {
            let b = bytes[i]
            if isASCIIWhitespace(b) || b == 0x21 { // whitespace or ! (strictness bang)
                i += 1
                continue
            }

            // Unicode Haskell math symbols: →, ⇒, ∷, ∀
            if let unicodeOp = matchUnicodeOperator(in: bytes, at: i) {
                tokens.append(unicodeOp)
                i += 3
                continue
            }

            // Two-byte ASCII operators: ->, =>, ::
            if let asciiOp = matchTwoByteASCIIOperator(in: bytes, at: i) {
                tokens.append(asciiOp)
                i += 2
                continue
            }

            if let punct = singleBytePunctuationToken(for: b) {
                tokens.append(punct)
                i += 1
                continue
            }

            if let ident = scanIdentifierOrNumberToken(in: bytes, from: i) {
                tokens.append(ident.token)
                i = ident.nextIndex
                continue
            }

            let sym = scanSymbolToken(in: bytes, from: i)
            tokens.append(sym.token)
            i = sym.nextIndex
        }

        return tokens
    }

    private static func stripLeadingNameDoubleColon(_ tokens: [Token]) -> [Token] {
        var depth = 0
        for (idx, tok) in tokens.enumerated() {
            switch tok {
            case .lparen, .lbracket, .lbrace:
                depth += 1
            case .rparen, .rbracket, .rbrace:
                depth = max(0, depth - 1)
            case .arrow, .fatArrow, .forallKw:
                if depth == 0 {
                    return tokens
                }
            case .doubleColon:
                if depth == 0 && idx + 1 < tokens.count {
                    return Array(tokens[(idx + 1)...])
                }
            default:
                break
            }
        }
        return tokens
    }

    private static func stripForallClauses(_ tokens: [Token]) -> [Token] {
        var out: [Token] = []
        out.reserveCapacity(tokens.count)
        var i = 0
        var depth = 0
        let n = tokens.count

        while i < n {
            let tok = tokens[i]
            if tok == .forallKw {
                let startDepth = depth
                var j = i + 1
                var scanDepth = startDepth
                var foundDot = false
                while j < n {
                    switch tokens[j] {
                    case .lparen, .lbracket, .lbrace:
                        scanDepth += 1
                    case .rparen, .rbracket, .rbrace:
                        scanDepth = max(0, scanDepth - 1)
                    case .dot:
                        if scanDepth == startDepth {
                            foundDot = true
                        }
                    default:
                        break
                    }
                    j += 1
                    if foundDot { break }
                }
                if foundDot {
                    i = j
                    continue
                }
            }

            switch tok {
            case .lparen, .lbracket, .lbrace:
                depth += 1
            case .rparen, .rbracket, .rbrace:
                depth = max(0, depth - 1)
            default:
                break
            }
            out.append(tok)
            i += 1
        }
        return out
    }

    private static func extractConstraintsAndBody(_ tokens: [Token]) -> (constraints: [String], body: [Token]) {
        var depth = 0
        var lastFatArrowIdx: Int? = nil

        for (idx, tok) in tokens.enumerated() {
            switch tok {
            case .lparen, .lbracket, .lbrace:
                depth += 1
            case .rparen, .rbracket, .rbrace:
                depth = max(0, depth - 1)
            case .fatArrow:
                if depth == 0 {
                    lastFatArrowIdx = idx
                }
            default:
                break
            }
        }

        guard let arrowIdx = lastFatArrowIdx else {
            return ([], tokens)
        }

        var constraints: [String] = []
        var seen: Set<String> = []
        for idx in 0..<arrowIdx {
            if case .typeCon(let name) = tokens[idx] {
                let lower = name.lowercased()
                if seen.insert(lower).inserted {
                    constraints.append(lower)
                }
            }
        }
        let body = arrowIdx + 1 < tokens.count ? Array(tokens[(arrowIdx + 1)...]) : []
        return (constraints, body)
    }

    private static func unwrapRedundantOuterParens(_ tokens: [Token]) -> [Token] {
        var current = tokens
        while current.count > 2 && current.first == .lparen && current.last == .rparen {
            var depth = 0
            var closesEarly = false
            var hasTopLevelComma = false

            for idx in 0..<(current.count - 1) {
                switch current[idx] {
                case .lparen, .lbracket, .lbrace:
                    depth += 1
                case .rparen, .rbracket, .rbrace:
                    depth -= 1
                    if depth == 0 {
                        closesEarly = true
                    }
                case .comma:
                    if depth == 1 {
                        hasTopLevelComma = true
                    }
                default:
                    break
                }
                if closesEarly || hasTopLevelComma { break }
            }

            if closesEarly || hasTopLevelComma {
                break
            }
            current = Array(current.dropFirst().dropLast())
        }
        return current
    }

    private static func containsTopLevelArrow(_ tokens: [Token]) -> Bool {
        var depth = 0
        for tok in tokens {
            switch tok {
            case .lparen, .lbracket, .lbrace: depth += 1
            case .rparen, .rbracket, .rbrace: depth = max(0, depth - 1)
            case .arrow:
                if depth == 0 { return true }
            default: break
            }
        }
        return false
    }

    private static func splitTopLevelArrows(_ tokens: [Token]) -> [[Token]] {
        var parts: [[Token]] = []
        var remainder = unwrapRedundantOuterParens(tokens)

        while !remainder.isEmpty {
            var depth = 0
            var current: [Token] = []
            var didSplit = false

            for (idx, tok) in remainder.enumerated() {
                switch tok {
                case .lparen, .lbracket, .lbrace:
                    depth += 1
                    current.append(tok)
                case .rparen, .rbracket, .rbrace:
                    depth = max(0, depth - 1)
                    current.append(tok)
                case .arrow where depth == 0:
                    if !current.isEmpty {
                        parts.append(current)
                    }
                    remainder = idx + 1 < remainder.count
                        ? unwrapRedundantOuterParens(Array(remainder[(idx + 1)...]))
                        : []
                    didSplit = true
                default:
                    current.append(tok)
                }
                if didSplit { break }
            }

            if !didSplit {
                if !current.isEmpty {
                    parts.append(current)
                }
                break
            }
        }

        return parts
    }

    private static func renderTokens(
        _ tokens: [Token],
        varMap: inout [String: Int],
        bindNewVars: Bool
    ) -> String {
        var out = ""
        out.reserveCapacity(tokens.count * 3)
        var prevEndsAtom = false

        for tok in tokens {
            let currStartsAtom: Bool
            let currEndsAtom: Bool
            let piece: String

            switch tok {
            case .arrow:
                piece = "->"
                currStartsAtom = false
                currEndsAtom = false
            case .fatArrow:
                piece = "=>"
                currStartsAtom = false
                currEndsAtom = false
            case .doubleColon:
                piece = "::"
                currStartsAtom = false
                currEndsAtom = false
            case .forallKw:
                continue
            case .lparen:
                piece = "("
                currStartsAtom = true
                currEndsAtom = false
            case .rparen:
                piece = ")"
                currStartsAtom = false
                currEndsAtom = true
            case .lbracket:
                piece = "["
                currStartsAtom = true
                currEndsAtom = false
            case .rbracket:
                piece = "]"
                currStartsAtom = false
                currEndsAtom = true
            case .lbrace:
                piece = "{"
                currStartsAtom = true
                currEndsAtom = false
            case .rbrace:
                piece = "}"
                currStartsAtom = false
                currEndsAtom = true
            case .comma:
                piece = ","
                currStartsAtom = false
                currEndsAtom = false
            case .dot:
                piece = "."
                currStartsAtom = false
                currEndsAtom = false
            case .typeVar(let name):
                if let existing = varMap[name] {
                    piece = "$\(existing)"
                } else if bindNewVars {
                    let nextId = varMap.count
                    varMap[name] = nextId
                    piece = "$\(nextId)"
                } else {
                    piece = "_"
                }
                currStartsAtom = true
                currEndsAtom = true
            case .typeCon(let name):
                piece = name
                currStartsAtom = true
                currEndsAtom = true
            case .symbol(let sym):
                piece = sym
                currStartsAtom = true
                currEndsAtom = true
            }

            if prevEndsAtom && currStartsAtom {
                out.append(" ")
            }
            out.append(piece)
            prevEndsAtom = currEndsAtom
        }

        return out
    }
}
