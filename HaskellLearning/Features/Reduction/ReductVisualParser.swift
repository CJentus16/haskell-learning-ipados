import Foundation

// MARK: - Reduct Progressive Abstraction Fading & Alligator-Eggs Visual Reduction Engine

/// Geometric identity markers assigned deterministically to bound variables inside `let` / `λ` scopes
/// (Bret Victor's Alligator Eggs binding correspondence, using crisp non-circular polygons — zero bullseyes).
internal enum ReductVarGlyph: Int, Equatable, Hashable, Sendable {
    case diamond
    case square
    case triangle
    case hexagon

    static func forSlot(_ index: Int) -> ReductVarGlyph {
        let all: [ReductVarGlyph] = [.diamond, .square, .triangle, .hexagon]
        return all[abs(index) % all.count]
    }
}

internal struct ReductBoundParam: Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let glyph: ReductVarGlyph
}

internal enum ReductTokenKind: Equatable, Sendable {
    case keyword
    case constructor
    case ident
    case literal
    case operatorToken
    case comment
}

internal indirect enum ReductVisualNode: Equatable, Identifiable, Sendable {
    case letScope(
        id: String,
        binderDisplay: String,
        boundParams: [ReductBoundParam],
        rhs: ReductVisualNode,
        body: ReductVisualNode,
        bindingHeaderIsRedex: Bool,
        isThunkSuspended: Bool
    )
    case lambdaScope(
        id: String,
        params: [ReductBoundParam],
        body: ReductVisualNode
    )
    case thunkCapsule(
        id: String,
        inner: ReductVisualNode
    )
    case doBlock(
        id: String,
        statements: [ReductVisualNode]
    )
    case listLiteral(
        id: String,
        elements: [ReductVisualNode],
        isRange: Bool,
        isComprehension: Bool
    )
    case consChain(
        id: String,
        items: [ReductVisualNode]
    )
    case group(
        id: String,
        children: [ReductVisualNode],
        isTuple: Bool,
        isOperatorSection: Bool
    )
    case redex(
        id: String,
        inner: ReductVisualNode,
        isWholeExpression: Bool
    )
    case sequence(
        id: String,
        items: [ReductVisualNode]
    )
    case token(
        id: String,
        text: String,
        kind: ReductTokenKind,
        boundGlyph: ReductVarGlyph?
    )

    var id: String {
        switch self {
        case let .letScope(id, _, _, _, _, _, _): return id
        case let .lambdaScope(id, _, _): return id
        case let .thunkCapsule(id, _): return id
        case let .doBlock(id, _): return id
        case let .listLiteral(id, _, _, _): return id
        case let .consChain(id, _): return id
        case let .group(id, _, _, _): return id
        case let .redex(id, _, _): return id
        case let .sequence(id, _): return id
        case let .token(id, _, _, _): return id
        }
    }

    /// Flat monospaced text fallback used only if an expression ever exceeds the safe visual nesting depth.
    var plainTextFallback: String {
        switch self {
        case let .letScope(_, binderDisplay, _, rhs, body, _, _):
            return "let \(binderDisplay) = \(rhs.plainTextFallback) in \(body.plainTextFallback)"
        case let .lambdaScope(_, params, body):
            let p = params.map(\.name).joined(separator: " ")
            return "\\\(p) -> \(body.plainTextFallback)"
        case let .thunkCapsule(_, inner):
            return "THUNK(\(inner.plainTextFallback))"
        case let .doBlock(_, statements):
            return "do { " + statements.map(\.plainTextFallback).joined(separator: "; ") + " }"
        case let .listLiteral(_, elements, isRange, isComprehension):
            let sep = (isRange || isComprehension) ? " " : ", "
            return "[" + elements.map(\.plainTextFallback).joined(separator: sep) + "]"
        case let .consChain(_, items):
            return items.map(\.plainTextFallback).joined(separator: " : ")
        case let .group(_, children, isTuple, isOperatorSection):
            if isOperatorSection, let first = children.first {
                return first.plainTextFallback
            }
            let sep = isTuple ? ", " : " "
            return "(" + children.map(\.plainTextFallback).joined(separator: sep) + ")"
        case let .redex(_, inner, _):
            return inner.plainTextFallback
        case let .sequence(_, items):
            return items.map(\.plainTextFallback).joined(separator: " ")
        case let .token(_, text, _, _):
            return text
        }
    }
}

/// Deterministic, single-pass, zero-regex Haskell expression-to-Reduct-AST parser.
/// Precomputed once per scenario load inside `PreparedReductionStep.init` (never runs in SwiftUI `body`).
internal enum ReductExpressionParser {
    private enum LexKind: Equatable {
        case keyword
        case constructor
        case ident
        case literal
        case lambdaSlash
        case arrow
        case bindArrow
        case consOp
        case equalsOp
        case rangeDots
        case operatorToken
        case delimiter
        case comment
    }

    private struct LexToken {
        let text: String
        let kind: LexKind
        let range: Range<Int>
    }

    private struct ParserState {
        var nextNodeId: Int = 0
        var nextGlyphSlot: Int = 0
        let ruleKindLower: String

        mutating func makeId(_ prefix: String) -> String {
            nextNodeId += 1
            return "\(prefix)-\(nextNodeId)"
        }

        mutating func nextGlyph() -> ReductVarGlyph {
            let g = ReductVarGlyph.forSlot(nextGlyphSlot)
            nextGlyphSlot += 1
            return g
        }
    }

    private static let keywords: Set<String> = [
        "let", "in", "case", "of", "where", "do", "if", "then", "else"
    ]

    private static let operatorChars: Set<Character> = [
        "=", ">", "<", "+", "-", "*", "/", ":", "$", ".", "|", "&", "!", "?", "~", "^", "@"
    ]

    private static let delimiterChars: Set<Character> = [
        "(", ")", "[", "]", "{", "}", ",", ";"
    ]

    static func parse(
        before: String,
        redex: String,
        after: String,
        ruleKind: String
    ) -> ReductVisualNode {
        let full = before + redex + after
        let chars = Array(full)
        var state = ParserState(ruleKindLower: ruleKind.lowercased())

        let redexRange = trimmedRedexRange(
            chars: chars,
            rawStart: before.count,
            rawEnd: before.count + redex.count
        )

        let tokens = tokenize(chars)
        guard !tokens.isEmpty else {
            return .token(id: state.makeId("empty"), text: full, kind: .ident, boundGlyph: nil)
        }

        let (root, caughtRedex) = parseSlice(
            tokens[...],
            boundEnv: [:],
            redexRange: redexRange,
            isTopLevel: true,
            state: &state
        )

        // Guaranteed safety net: if the redex span split across an asymmetric boundary and wasn't
        // caught as a single AST subtree, render a clean 3-part sequence so the active redex is
        // 100% guaranteed to be highlighted and directly tappable.
        if let _ = redexRange, !caughtRedex {
            let beforeTrimmed = before.trimmingCharacters(in: .whitespacesAndNewlines)
            let redexTrimmed = redex.trimmingCharacters(in: .whitespacesAndNewlines)
            let afterTrimmed = after.trimmingCharacters(in: .whitespacesAndNewlines)

            var env: [String: ReductVarGlyph] = [:]
            var parts: [ReductVisualNode] = []

            if !beforeTrimmed.isEmpty {
                let bTokens = tokenize(Array(beforeTrimmed))
                collectHintedBinders(from: bTokens, into: &env, state: &state)
                let (bNode, _) = parseSlice(bTokens[...], boundEnv: env, redexRange: nil, isTopLevel: false, state: &state)
                parts.append(bNode)
            }

            if !redexTrimmed.isEmpty {
                let rTokens = tokenize(Array(redexTrimmed))
                let (rNode, _) = parseSlice(rTokens[...], boundEnv: env, redexRange: nil, isTopLevel: false, state: &state)
                parts.append(
                    .redex(
                        id: state.makeId("redex"),
                        inner: rNode,
                        isWholeExpression: beforeTrimmed.isEmpty && afterTrimmed.isEmpty
                    )
                )
            }

            if !afterTrimmed.isEmpty {
                let aTokens = tokenize(Array(afterTrimmed))
                let (aNode, _) = parseSlice(aTokens[...], boundEnv: env, redexRange: nil, isTopLevel: false, state: &state)
                parts.append(aNode)
            }

            if parts.count == 1, let only = parts.first {
                return only
            }
            return .sequence(id: state.makeId("seq"), items: parts)
        }

        return root
    }

    private static func trimmedRedexRange(chars: [Character], rawStart: Int, rawEnd: Int) -> Range<Int>? {
        var lo = max(0, min(rawStart, chars.count))
        var hi = max(lo, min(rawEnd, chars.count))
        while lo < hi && chars[lo].isWhitespace { lo += 1 }
        while hi > lo && chars[hi - 1].isWhitespace { hi -= 1 }
        return lo < hi ? (lo..<hi) : nil
    }

    private static func collectHintedBinders(
        from tokens: [LexToken],
        into env: inout [String: ReductVarGlyph],
        state: inout ParserState
    ) {
        var idx = 0
        while idx < tokens.count {
            let tok = tokens[idx]
            if tok.kind == .keyword && tok.text == "let" {
                var j = idx + 1
                while j < tokens.count && tokens[j].kind != .equalsOp {
                    if tokens[j].kind == .ident && tokens[j].text != "_" {
                        if env[tokens[j].text] == nil {
                            env[tokens[j].text] = state.nextGlyph()
                        }
                    }
                    j += 1
                }
            } else if tok.kind == .lambdaSlash {
                var j = idx + 1
                while j < tokens.count && tokens[j].kind != .arrow {
                    if tokens[j].kind == .ident && tokens[j].text != "_" {
                        if env[tokens[j].text] == nil {
                            env[tokens[j].text] = state.nextGlyph()
                        }
                    }
                    j += 1
                }
            }
            idx += 1
        }
    }

    private static func tokenize(_ chars: [Character]) -> [LexToken] {
        var tokens: [LexToken] = []
        let n = chars.count
        var i = 0

        while i < n {
            let ch = chars[i]
            if ch.isWhitespace {
                i += 1
                continue
            }
            tokens.append(scanNextToken(chars, index: &i))
        }

        return tokens
    }

    private static func scanNextToken(_ chars: [Character], index i: inout Int) -> LexToken {
        let n = chars.count
        let ch = chars[i]

        if ch == "-" && i + 1 < n && chars[i + 1] == "-" {
            let start = i
            i = n
            return LexToken(text: String(chars[start..<i]), kind: .comment, range: start..<i)
        }

        if ch == "\"" {
            return scanStringLiteral(chars, index: &i)
        }

        if ch == "`" {
            let start = i
            i += 1
            while i < n && chars[i] != "`" { i += 1 }
            if i < n && chars[i] == "`" { i += 1 }
            return LexToken(text: String(chars[start..<i]), kind: .operatorToken, range: start..<i)
        }

        if ch == "\\" {
            let tok = LexToken(text: "\\", kind: .lambdaSlash, range: i..<(i + 1))
            i += 1
            return tok
        }

        if ch.isNumber {
            return scanNumberLiteral(chars, index: &i)
        }

        if ch.isLetter || ch == "_" {
            return scanIdentifierOrKeyword(chars, index: &i)
        }

        if delimiterChars.contains(ch) {
            let tok = LexToken(text: String(ch), kind: .delimiter, range: i..<(i + 1))
            i += 1
            return tok
        }

        if operatorChars.contains(ch) {
            return scanOperatorToken(chars, index: &i)
        }

        let fallback = LexToken(text: String(ch), kind: .ident, range: i..<(i + 1))
        i += 1
        return fallback
    }

    private static func scanStringLiteral(_ chars: [Character], index i: inout Int) -> LexToken {
        let n = chars.count
        let start = i
        i += 1
        while i < n {
            if chars[i] == "\\" && i + 1 < n {
                i += 2
                continue
            }
            let c = chars[i]
            i += 1
            if c == "\"" { break }
        }
        return LexToken(text: String(chars[start..<i]), kind: .literal, range: start..<i)
    }

    private static func scanNumberLiteral(_ chars: [Character], index i: inout Int) -> LexToken {
        let n = chars.count
        let start = i
        while i < n {
            if chars[i].isNumber {
                i += 1
            } else if chars[i] == "." && i + 1 < n && chars[i + 1].isNumber {
                i += 1
            } else {
                break
            }
        }
        return LexToken(text: String(chars[start..<i]), kind: .literal, range: start..<i)
    }

    private static func scanIdentifierOrKeyword(_ chars: [Character], index i: inout Int) -> LexToken {
        let n = chars.count
        let start = i
        let firstChar = chars[i]
        while i < n && isIdentContinuation(chars[i]) {
            i += 1
        }
        let word = String(chars[start..<i])
        let kind: LexKind
        if keywords.contains(word) {
            kind = .keyword
        } else if firstChar.isUppercase {
            kind = .constructor
        } else {
            kind = .ident
        }
        return LexToken(text: word, kind: kind, range: start..<i)
    }

    private static func scanOperatorToken(_ chars: [Character], index i: inout Int) -> LexToken {
        let n = chars.count
        let start = i
        while i < n && operatorChars.contains(chars[i]) {
            i += 1
        }
        let op = String(chars[start..<i])
        let kind: LexKind
        switch op {
        case "->": kind = .arrow
        case "<-": kind = .bindArrow
        case ":": kind = .consOp
        case "=": kind = .equalsOp
        case "..": kind = .rangeDots
        default: kind = .operatorToken
        }
        return LexToken(text: op, kind: kind, range: start..<i)
    }

    private static func isIdentContinuation(_ ch: Character) -> Bool {
        if ch.isLetter || ch.isNumber || ch == "_" || ch == "'" {
            return true
        }
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        // Subscript digits ₀..₉ (U+2080..U+2089)
        return (0x2080...0x2089).contains(scalar.value)
    }

    private static func sliceRange(_ slice: ArraySlice<LexToken>) -> Range<Int>? {
        guard let first = slice.first, let last = slice.last else { return nil }
        return first.range.lowerBound..<last.range.upperBound
    }

    private static func matchesRedex(_ nodeRange: Range<Int>?, _ redexRange: Range<Int>?) -> Bool {
        guard let nodeRange, let redexRange else { return false }
        return nodeRange.lowerBound == redexRange.lowerBound && nodeRange.upperBound == redexRange.upperBound
    }

    private static let maxParseDepth: Int = 32

    private static func parseSlice(
        _ slice: ArraySlice<LexToken>,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int = 0
    ) -> (ReductVisualNode, Bool) {
        guard !slice.isEmpty else {
            return (.token(id: state.makeId("tok"), text: "", kind: .ident, boundGlyph: nil), false)
        }
        if depth >= maxParseDepth {
            let flat = slice.map(\.text).joined(separator: " ")
            let overall = sliceRange(slice)
            var node: ReductVisualNode = .token(id: state.makeId("flat"), text: flat, kind: .ident, boundGlyph: nil)
            let caught = matchesRedex(overall, redexRange)
            if caught {
                node = .redex(id: state.makeId("redex"), inner: node, isWholeExpression: isTopLevel)
            }
            return (node, caught)
        }

        let overallRange = sliceRange(slice)

        // 1. Check `let <binder> = <rhs> in <body>` at slice start
        if let first = slice.first, first.kind == .keyword && first.text == "let" {
            if let letResult = tryParseLetScope(
                slice,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: isTopLevel,
                state: &state,
                depth: depth
            ) {
                return letResult
            }
        }

        // 2. Check `\ <params> -> <body>` at slice start
        if let first = slice.first, first.kind == .lambdaSlash {
            if let lamResult = tryParseLambdaScope(
                slice,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: isTopLevel,
                state: &state,
                depth: depth
            ) {
                return lamResult
            }
        }

        // 3. Check `do { stmt1; stmt2; ... }` spanning the slice
        if let first = slice.first, first.kind == .keyword && first.text == "do" {
            if let doResult = tryParseDoBlock(
                slice,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: isTopLevel,
                state: &state,
                depth: depth
            ) {
                return doResult
            }
        }

        // 4. Check top-level Cons chain (`a : b : c : []`) when there are >= 2 non-empty segments
        let consParts = splitTopLevel(slice, where: { $0.kind == .consOp })
        if consParts.count >= 2 && consParts.allSatisfy({ !$0.isEmpty }) {
            return parseConsChain(
                consParts,
                overallRange: overallRange,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: isTopLevel,
                state: &state,
                depth: depth
            )
        }

        // 5. Parse flat sequence of atoms / balanced groups / embedded lambdas / THUNK(...) / do { ... }
        return parseFlatSequence(
            slice,
            overallRange: overallRange,
            boundEnv: boundEnv,
            redexRange: redexRange,
            isTopLevel: isTopLevel,
            state: &state,
            depth: depth
        )
    }

    private static func parseConsChain(
        _ consParts: [ArraySlice<LexToken>],
        overallRange: Range<Int>?,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (ReductVisualNode, Bool) {
        var itemNodes: [ReductVisualNode] = []
        var caught = false
        for part in consParts {
            let (node, didCatch) = parseSlice(
                part,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: false,
                state: &state,
                depth: depth + 1
            )
            itemNodes.append(node)
            if didCatch { caught = true }
        }
        let chainNode = ReductVisualNode.consChain(id: state.makeId("cons"), items: itemNodes)
        if !caught && matchesRedex(overallRange, redexRange) {
            return (.redex(id: state.makeId("redex"), inner: chainNode, isWholeExpression: isTopLevel), true)
        }
        return (chainNode, caught)
    }

    private static func parseFlatSequence(
        _ slice: ArraySlice<LexToken>,
        overallRange: Range<Int>?,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (ReductVisualNode, Bool) {
        var items: [ReductVisualNode] = []
        var itemRanges: [Range<Int>] = []
        var caughtAny = false

        var idx = slice.startIndex
        while idx < slice.endIndex {
            let tok = slice[idx]

            if tok.kind == .lambdaSlash && idx > slice.startIndex {
                let tailSlice = slice[idx..<slice.endIndex]
                if let (lamNode, didCatch) = tryParseLambdaScope(
                    tailSlice,
                    boundEnv: boundEnv,
                    redexRange: redexRange,
                    isTopLevel: false,
                    state: &state,
                    depth: depth + 1
                ) {
                    items.append(lamNode)
                    if let r = sliceRange(tailSlice) { itemRanges.append(r) }
                    if didCatch { caughtAny = true }
                    break
                }
            }

            if tok.kind == .keyword && tok.text == "do" {
                let nextIdx = slice.index(after: idx)
                if nextIdx < slice.endIndex && slice[nextIdx].text == "{",
                   let closeIdx = findMatchingDelimiter(in: slice, from: nextIdx, open: "{", close: "}") {
                    let doSlice = slice[idx...closeIdx]
                    if let (doNode, didCatch) = tryParseDoBlock(
                        doSlice,
                        boundEnv: boundEnv,
                        redexRange: redexRange,
                        isTopLevel: false,
                        state: &state,
                        depth: depth + 1
                    ) {
                        items.append(doNode)
                        if let r = sliceRange(doSlice) { itemRanges.append(r) }
                        if didCatch { caughtAny = true }
                        idx = slice.index(after: closeIdx)
                        continue
                    }
                }
            }

            if tok.kind == .constructor && tok.text == "THUNK",
               let parsed = tryParseThunkAtom(
                   in: slice,
                   at: idx,
                   isFirstItem: items.isEmpty,
                   boundEnv: boundEnv,
                   redexRange: redexRange,
                   isTopLevel: isTopLevel,
                   state: &state,
                   depth: depth
               ) {
                items.append(parsed.node)
                itemRanges.append(parsed.range)
                if parsed.caught { caughtAny = true }
                idx = parsed.nextIdx
                continue
            }

            if tok.kind == .delimiter && tok.text == "(",
               let closeIdx = findMatchingDelimiter(in: slice, from: idx, open: "(", close: ")") {
                let parsed = parseParenthesizedGroup(
                    in: slice,
                    openIdx: idx,
                    closeIdx: closeIdx,
                    isFirstItem: items.isEmpty,
                    boundEnv: boundEnv,
                    redexRange: redexRange,
                    isTopLevel: isTopLevel,
                    state: &state,
                    depth: depth
                )
                items.append(parsed.node)
                itemRanges.append(parsed.range)
                if parsed.caught { caughtAny = true }
                idx = slice.index(after: closeIdx)
                continue
            }

            if tok.kind == .delimiter && tok.text == "[",
               let closeIdx = findMatchingDelimiter(in: slice, from: idx, open: "[", close: "]") {
                let parsed = parseListLiteral(
                    in: slice,
                    openIdx: idx,
                    closeIdx: closeIdx,
                    isFirstItem: items.isEmpty,
                    boundEnv: boundEnv,
                    redexRange: redexRange,
                    isTopLevel: isTopLevel,
                    state: &state,
                    depth: depth
                )
                items.append(parsed.node)
                itemRanges.append(parsed.range)
                if parsed.caught { caughtAny = true }
                idx = slice.index(after: closeIdx)
                continue
            }

            let isOnlyInSlice = isTopLevel && items.isEmpty && slice.index(after: idx) == slice.endIndex
            let (leafNode, localCaught) = parseLeafToken(
                tok,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isOnlyInSlice: isOnlyInSlice,
                state: &state
            )
            items.append(leafNode)
            itemRanges.append(tok.range)
            if localCaught { caughtAny = true }
            idx = slice.index(after: idx)
        }

        if !caughtAny, let redexRange {
            caughtAny = wrapMatchingSubsequenceRedex(
                items: &items,
                itemRanges: itemRanges,
                redexRange: redexRange,
                isTopLevel: isTopLevel,
                state: &state
            )
        }

        let combined: ReductVisualNode = items.count == 1
            ? items[0]
            : .sequence(id: state.makeId("seq"), items: items)

        if !caughtAny && matchesRedex(overallRange, redexRange) {
            return (.redex(id: state.makeId("redex"), inner: combined, isWholeExpression: isTopLevel), true)
        }
        return (combined, caughtAny)
    }

    private static func tryParseThunkAtom(
        in slice: ArraySlice<LexToken>,
        at idx: ArraySlice<LexToken>.Index,
        isFirstItem: Bool,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (node: ReductVisualNode, range: Range<Int>, caught: Bool, nextIdx: ArraySlice<LexToken>.Index)? {
        let tok = slice[idx]
        let nextIdx = slice.index(after: idx)
        guard nextIdx < slice.endIndex && slice[nextIdx].text == "(",
              let closeIdx = findMatchingDelimiter(in: slice, from: nextIdx, open: "(", close: ")") else {
            return nil
        }
        let innerStart = slice.index(after: nextIdx)
        let innerSlice = slice[innerStart..<closeIdx]
        let (innerNode, didCatch) = parseSlice(
            innerSlice,
            boundEnv: boundEnv,
            redexRange: redexRange,
            isTopLevel: false,
            state: &state,
            depth: depth + 1
        )
        let fullRange = tok.range.lowerBound..<slice[closeIdx].range.upperBound
        var thunkNode: ReductVisualNode = .thunkCapsule(id: state.makeId("thunk"), inner: innerNode)
        var localCaught = didCatch
        if !localCaught && matchesRedex(fullRange, redexRange) {
            let isWhole = isTopLevel && isFirstItem && slice.index(after: closeIdx) == slice.endIndex
            thunkNode = .redex(id: state.makeId("redex"), inner: thunkNode, isWholeExpression: isWhole)
            localCaught = true
        }
        return (thunkNode, fullRange, localCaught, slice.index(after: closeIdx))
    }

    private static func parseParenthesizedGroup(
        in slice: ArraySlice<LexToken>,
        openIdx: ArraySlice<LexToken>.Index,
        closeIdx: ArraySlice<LexToken>.Index,
        isFirstItem: Bool,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (node: ReductVisualNode, range: Range<Int>, caught: Bool) {
        let fullRange = slice[openIdx].range.lowerBound..<slice[closeIdx].range.upperBound
        let innerStart = slice.index(after: openIdx)
        let innerSlice = slice[innerStart..<closeIdx]
        let isOnlyInSlice = isTopLevel && isFirstItem && slice.index(after: closeIdx) == slice.endIndex

        var groupNode: ReductVisualNode
        var localCaught = false

        if innerSlice.isEmpty {
            groupNode = .token(id: state.makeId("unit"), text: "()", kind: .constructor, boundGlyph: nil)
        } else if isOperatorSection(innerSlice) {
            let compactText = compactOperatorSectionText(innerSlice)
            groupNode = .group(
                id: state.makeId("opsec"),
                children: [.token(id: state.makeId("tok"), text: compactText, kind: .operatorToken, boundGlyph: nil)],
                isTuple: false,
                isOperatorSection: true
            )
        } else {
            let tupleParts = splitTopLevel(innerSlice, where: { $0.kind == .delimiter && $0.text == "," })
            if tupleParts.count >= 2 && tupleParts.allSatisfy({ !$0.isEmpty }) {
                var tupleNodes: [ReductVisualNode] = []
                for part in tupleParts {
                    let (pNode, pCaught) = parseSlice(
                        part,
                        boundEnv: boundEnv,
                        redexRange: redexRange,
                        isTopLevel: false,
                        state: &state,
                        depth: depth + 1
                    )
                    tupleNodes.append(pNode)
                    if pCaught { localCaught = true }
                }
                groupNode = .group(
                    id: state.makeId("tuple"),
                    children: tupleNodes,
                    isTuple: true,
                    isOperatorSection: false
                )
            } else {
                let (innerNode, innerCaught) = parseSlice(
                    innerSlice,
                    boundEnv: boundEnv,
                    redexRange: redexRange,
                    isTopLevel: false,
                    state: &state,
                    depth: depth + 1
                )
                if innerCaught { localCaught = true }
                groupNode = .group(
                    id: state.makeId("grp"),
                    children: [innerNode],
                    isTuple: false,
                    isOperatorSection: false
                )
            }
        }

        if !localCaught && matchesRedex(fullRange, redexRange) {
            groupNode = .redex(id: state.makeId("redex"), inner: groupNode, isWholeExpression: isOnlyInSlice)
            localCaught = true
        }
        return (groupNode, fullRange, localCaught)
    }

    private static func parseListLiteral(
        in slice: ArraySlice<LexToken>,
        openIdx: ArraySlice<LexToken>.Index,
        closeIdx: ArraySlice<LexToken>.Index,
        isFirstItem: Bool,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (node: ReductVisualNode, range: Range<Int>, caught: Bool) {
        let fullRange = slice[openIdx].range.lowerBound..<slice[closeIdx].range.upperBound
        let innerStart = slice.index(after: openIdx)
        let innerSlice = slice[innerStart..<closeIdx]
        let isOnlyInSlice = isTopLevel && isFirstItem && slice.index(after: closeIdx) == slice.endIndex

        var listNode: ReductVisualNode
        var localCaught = false

        if innerSlice.isEmpty {
            listNode = .listLiteral(id: state.makeId("list"), elements: [], isRange: false, isComprehension: false)
        } else if innerSlice.contains(where: { $0.kind == .rangeDots }) {
            let (innerNode, innerCaught) = parseSlice(
                innerSlice,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: false,
                state: &state,
                depth: depth + 1
            )
            if innerCaught { localCaught = true }
            listNode = .listLiteral(id: state.makeId("list"), elements: [innerNode], isRange: true, isComprehension: false)
        } else if containsTopLevelBar(innerSlice) {
            let (innerNode, innerCaught) = parseSlice(
                innerSlice,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: false,
                state: &state,
                depth: depth + 1
            )
            if innerCaught { localCaught = true }
            listNode = .listLiteral(id: state.makeId("list"), elements: [innerNode], isRange: false, isComprehension: true)
        } else {
            let elemParts = splitTopLevel(innerSlice, where: { $0.kind == .delimiter && $0.text == "," })
            var elemNodes: [ReductVisualNode] = []
            for part in elemParts where !part.isEmpty {
                let (eNode, eCaught) = parseSlice(
                    part,
                    boundEnv: boundEnv,
                    redexRange: redexRange,
                    isTopLevel: false,
                    state: &state,
                    depth: depth + 1
                )
                elemNodes.append(eNode)
                if eCaught { localCaught = true }
            }
            listNode = .listLiteral(id: state.makeId("list"), elements: elemNodes, isRange: false, isComprehension: false)
        }

        if !localCaught && matchesRedex(fullRange, redexRange) {
            listNode = .redex(id: state.makeId("redex"), inner: listNode, isWholeExpression: isOnlyInSlice)
            localCaught = true
        }
        return (listNode, fullRange, localCaught)
    }

    private static func parseLeafToken(
        _ tok: LexToken,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isOnlyInSlice: Bool,
        state: inout ParserState
    ) -> (ReductVisualNode, Bool) {
        let leafKind: ReductTokenKind
        let boundGlyph: ReductVarGlyph?
        switch tok.kind {
        case .keyword:
            leafKind = .keyword
            boundGlyph = nil
        case .constructor:
            leafKind = .constructor
            boundGlyph = nil
        case .ident:
            leafKind = .ident
            boundGlyph = boundEnv[tok.text]
        case .literal:
            leafKind = .literal
            boundGlyph = nil
        case .comment:
            leafKind = .comment
            boundGlyph = nil
        default:
            leafKind = .operatorToken
            boundGlyph = nil
        }

        var leafNode: ReductVisualNode = .token(
            id: state.makeId("tok"),
            text: tok.text,
            kind: leafKind,
            boundGlyph: boundGlyph
        )
        if matchesRedex(tok.range, redexRange) {
            leafNode = .redex(id: state.makeId("redex"), inner: leafNode, isWholeExpression: isOnlyInSlice)
            return (leafNode, true)
        }
        return (leafNode, false)
    }

    private static func wrapMatchingSubsequenceRedex(
        items: inout [ReductVisualNode],
        itemRanges: [Range<Int>],
        redexRange: Range<Int>,
        isTopLevel: Bool,
        state: inout ParserState
    ) -> Bool {
        guard items.count >= 2, items.count == itemRanges.count,
              let startPos = itemRanges.firstIndex(where: { $0.lowerBound == redexRange.lowerBound }),
              let endPos = itemRanges.lastIndex(where: { $0.upperBound == redexRange.upperBound }),
              startPos <= endPos else {
            return false
        }
        let subItems = Array(items[startPos...endPos])
        let inner: ReductVisualNode = subItems.count == 1
            ? subItems[0]
            : .sequence(id: state.makeId("subseq"), items: subItems)
        let isWhole = isTopLevel && startPos == 0 && endPos == items.count - 1
        let wrapped: ReductVisualNode = .redex(
            id: state.makeId("redex"),
            inner: inner,
            isWholeExpression: isWhole
        )
        items.replaceSubrange(startPos...endPos, with: [wrapped])
        return true
    }

    private static func tryParseLetScope(
        _ slice: ArraySlice<LexToken>,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (ReductVisualNode, Bool)? {
        guard let firstIdx = slice.indices.first,
              let eqIdx = findTopLevelIndex(in: slice, from: slice.index(after: firstIdx), where: { $0.kind == .equalsOp }),
              let inIdx = findTopLevelIndex(in: slice, from: slice.index(after: eqIdx), where: { $0.kind == .keyword && $0.text == "in" }) else {
            return nil
        }

        let binderSlice = slice[slice.index(after: firstIdx)..<eqIdx]
        let rhsSlice = slice[slice.index(after: eqIdx)..<inIdx]
        let bodySlice = slice[slice.index(after: inIdx)..<slice.endIndex]
        guard !binderSlice.isEmpty, !rhsSlice.isEmpty, !bodySlice.isEmpty else { return nil }

        var extendedEnv = boundEnv
        var boundParams: [ReductBoundParam] = []
        for tok in binderSlice where tok.kind == .ident && tok.text != "_" {
            let glyph = state.nextGlyph()
            extendedEnv[tok.text] = glyph
            boundParams.append(ReductBoundParam(id: state.makeId("param"), name: tok.text, glyph: glyph))
        }

        let binderDisplay = binderSlice.map(\.text).joined(separator: " ")
            .replacingOccurrences(of: "( ", with: "(")
            .replacingOccurrences(of: " )", with: ")")
            .replacingOccurrences(of: " ,", with: ",")

        let headerEndIdx = slice.index(before: inIdx)
        let bindingHeaderRange = slice[firstIdx].range.lowerBound..<slice[headerEndIdx].range.upperBound
        let bindingHeaderIsRedex = matchesRedex(bindingHeaderRange, redexRange)
        let isThunkSuspended = (state.ruleKindLower == "thunk") && (bindingHeaderIsRedex || matchesRedex(sliceRange(rhsSlice), redexRange))

        // For recursive bindings like `let fibs = 0 : 1 : zipWith (+) fibs ...`, pass `extendedEnv` into RHS too!
        let (rhsNode, rhsCaught) = parseSlice(
            rhsSlice,
            boundEnv: extendedEnv,
            redexRange: bindingHeaderIsRedex ? nil : redexRange,
            isTopLevel: false,
            state: &state,
            depth: depth + 1
        )

        let (bodyNode, bodyCaught) = parseSlice(
            bodySlice,
            boundEnv: extendedEnv,
            redexRange: bindingHeaderIsRedex ? nil : redexRange,
            isTopLevel: false,
            state: &state,
            depth: depth + 1
        )

        var caught = bindingHeaderIsRedex || rhsCaught || bodyCaught
        var letNode: ReductVisualNode = .letScope(
            id: state.makeId("let"),
            binderDisplay: binderDisplay,
            boundParams: boundParams,
            rhs: rhsNode,
            body: bodyNode,
            bindingHeaderIsRedex: bindingHeaderIsRedex,
            isThunkSuspended: isThunkSuspended
        )

        if !caught && matchesRedex(sliceRange(slice), redexRange) {
            letNode = .redex(id: state.makeId("redex"), inner: letNode, isWholeExpression: isTopLevel)
            caught = true
        }
        return (letNode, caught)
    }

    private static func tryParseLambdaScope(
        _ slice: ArraySlice<LexToken>,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (ReductVisualNode, Bool)? {
        guard let firstIdx = slice.indices.first,
              let arrowIdx = findTopLevelIndex(in: slice, from: slice.index(after: firstIdx), where: { $0.kind == .arrow }) else {
            return nil
        }

        let paramSlice = slice[slice.index(after: firstIdx)..<arrowIdx]
        let bodySlice = slice[slice.index(after: arrowIdx)..<slice.endIndex]
        guard !paramSlice.isEmpty, !bodySlice.isEmpty else { return nil }

        var extendedEnv = boundEnv
        var params: [ReductBoundParam] = []
        for tok in paramSlice where tok.kind == .ident || tok.text == "_" {
            let glyph = state.nextGlyph()
            if tok.text != "_" {
                extendedEnv[tok.text] = glyph
            }
            params.append(ReductBoundParam(id: state.makeId("lparam"), name: tok.text, glyph: glyph))
        }
        guard !params.isEmpty else { return nil }

        let (bodyNode, bodyCaught) = parseSlice(
            bodySlice,
            boundEnv: extendedEnv,
            redexRange: redexRange,
            isTopLevel: false,
            state: &state,
            depth: depth + 1
        )

        var caught = bodyCaught
        var lamNode: ReductVisualNode = .lambdaScope(
            id: state.makeId("lam"),
            params: params,
            body: bodyNode
        )

        if !caught && matchesRedex(sliceRange(slice), redexRange) {
            lamNode = .redex(id: state.makeId("redex"), inner: lamNode, isWholeExpression: isTopLevel)
            caught = true
        }
        return (lamNode, caught)
    }

    private static func tryParseDoBlock(
        _ slice: ArraySlice<LexToken>,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (ReductVisualNode, Bool)? {
        guard let firstIdx = slice.indices.first else { return nil }
        let braceIdx = slice.index(after: firstIdx)
        guard braceIdx < slice.endIndex,
              slice[braceIdx].text == "{",
              let closeIdx = findMatchingDelimiter(in: slice, from: braceIdx, open: "{", close: "}"),
              slice.index(after: closeIdx) == slice.endIndex else {
            return nil
        }

        let innerSlice = slice[slice.index(after: braceIdx)..<closeIdx]
        let rawStatements = splitTopLevel(innerSlice, where: { $0.kind == .delimiter && $0.text == ";" })

        var env = boundEnv
        var stmtNodes: [ReductVisualNode] = []
        var caught = false

        for stmt in rawStatements where !stmt.isEmpty {
            // Check if redex covers this statement (with or without its trailing semicolon)
            let stmtRange = sliceRange(stmt)
            let matchesWithSemi: Bool = {
                guard let stmtRange, let redexRange else { return false }
                if stmtRange == redexRange { return true }
                // Allow matching trailing semicolon (e.g. `x <- Just 4;`)
                return stmtRange.lowerBound == redexRange.lowerBound
                    && redexRange.upperBound >= stmtRange.upperBound
                    && redexRange.upperBound <= stmtRange.upperBound + 2
            }()

            // Discover `x <- ...` binders for subsequent statements in the do block
            var nextEnv = env
            if let arrowIdx = findTopLevelIndex(in: stmt, from: stmt.startIndex, where: { $0.kind == .bindArrow }) {
                for tok in stmt[stmt.startIndex..<arrowIdx] where tok.kind == .ident && tok.text != "_" {
                    if nextEnv[tok.text] == nil {
                        nextEnv[tok.text] = state.nextGlyph()
                    }
                }
            }

            let (node, didCatch) = parseSlice(
                stmt,
                boundEnv: nextEnv,
                redexRange: matchesWithSemi ? nil : redexRange,
                isTopLevel: false,
                state: &state,
                depth: depth + 1
            )

            if matchesWithSemi && !didCatch {
                stmtNodes.append(.redex(id: state.makeId("redex"), inner: node, isWholeExpression: false))
                caught = true
            } else {
                stmtNodes.append(node)
                if didCatch { caught = true }
            }
            env = nextEnv
        }

        var doNode: ReductVisualNode = .doBlock(id: state.makeId("do"), statements: stmtNodes)
        if !caught && matchesRedex(sliceRange(slice), redexRange) {
            doNode = .redex(id: state.makeId("redex"), inner: doNode, isWholeExpression: isTopLevel)
            caught = true
        }
        return (doNode, caught)
    }

    private static func isOperatorSection(_ inner: ArraySlice<LexToken>) -> Bool {
        guard !inner.isEmpty, inner.count <= 2 else { return false }
        if inner.count == 1 {
            let k = inner[inner.startIndex].kind
            return k == .operatorToken || k == .consOp || k == .equalsOp || inner[inner.startIndex].text == ","
        }
        let first = inner[inner.startIndex]
        let second = inner[inner.index(after: inner.startIndex)]
        let firstIsOp = (first.kind == .operatorToken || first.kind == .consOp)
        let secondIsOp = (second.kind == .operatorToken || second.kind == .consOp)
        let firstIsAtom = (first.kind == .literal || first.kind == .ident)
        let secondIsAtom = (second.kind == .literal || second.kind == .ident)
        return (firstIsOp && secondIsAtom) || (firstIsAtom && secondIsOp)
    }

    private static func compactOperatorSectionText(_ inner: ArraySlice<LexToken>) -> String {
        if inner.count == 1 {
            return "(\(inner[inner.startIndex].text))"
        }
        let first = inner[inner.startIndex]
        let second = inner[inner.index(after: inner.startIndex)]
        if first.text == ">" || first.text == "<" || second.kind == .consOp {
            return "(\(first.text) \(second.text))"
        }
        return "(\(first.text)\(second.text))"
    }

    private static func containsTopLevelBar(_ slice: ArraySlice<LexToken>) -> Bool {
        findTopLevelIndex(in: slice, from: slice.startIndex, where: { $0.text == "|" }) != nil
    }

    private static func findMatchingDelimiter(
        in slice: ArraySlice<LexToken>,
        from openIdx: ArraySlice<LexToken>.Index,
        open: String,
        close: String
    ) -> ArraySlice<LexToken>.Index? {
        var depth = 0
        var idx = openIdx
        while idx < slice.endIndex {
            let t = slice[idx].text
            if t == open {
                depth += 1
            } else if t == close {
                depth -= 1
                if depth == 0 {
                    return idx
                }
            }
            idx = slice.index(after: idx)
        }
        return nil
    }

    private static func findTopLevelIndex(
        in slice: ArraySlice<LexToken>,
        from startIdx: ArraySlice<LexToken>.Index,
        where predicate: (LexToken) -> Bool
    ) -> ArraySlice<LexToken>.Index? {
        var paren = 0
        var bracket = 0
        var brace = 0
        var idx = startIdx
        while idx < slice.endIndex {
            let tok = slice[idx]
            if paren == 0 && bracket == 0 && brace == 0 && predicate(tok) {
                return idx
            }
            switch tok.text {
            case "(": paren += 1
            case ")": paren = max(0, paren - 1)
            case "[": bracket += 1
            case "]": bracket = max(0, bracket - 1)
            case "{": brace += 1
            case "}": brace = max(0, brace - 1)
            default: break
            }
            idx = slice.index(after: idx)
        }
        return nil
    }

    private static func splitTopLevel(
        _ slice: ArraySlice<LexToken>,
        where isSeparator: (LexToken) -> Bool
    ) -> [ArraySlice<LexToken>] {
        var parts: [ArraySlice<LexToken>] = []
        var paren = 0
        var bracket = 0
        var brace = 0
        var segStart = slice.startIndex
        var idx = slice.startIndex

        while idx < slice.endIndex {
            let tok = slice[idx]
            if paren == 0 && bracket == 0 && brace == 0 && isSeparator(tok) {
                parts.append(slice[segStart..<idx])
                segStart = slice.index(after: idx)
            } else {
                switch tok.text {
                case "(": paren += 1
                case ")": paren = max(0, paren - 1)
                case "[": bracket += 1
                case "]": bracket = max(0, bracket - 1)
                case "{": brace += 1
                case "}": brace = max(0, brace - 1)
                default: break
                }
            }
            idx = slice.index(after: idx)
        }
        parts.append(slice[segStart..<slice.endIndex])
        return parts
    }
}

