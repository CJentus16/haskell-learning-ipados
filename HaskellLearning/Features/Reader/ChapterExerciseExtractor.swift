import Foundation

/// Deterministic off-main-thread blank-slot & distractor extractor covering all 58 chapter exercises
/// (both pure Haskell solutions and mixed prose+code diagnostic solutions).
enum ExercisePracticeExtractor {
    private struct CandidateSpan {
        let start: Int
        let end: Int
        let text: String
        let priority: Int
    }

    private static let priorityTokens: Set<String> = [
        "foldr", "foldl", "foldl'", "foldM", "fmap", "pure", "return", "map", "filter",
        "zip", "take", "takeWhile", "iterate", "sum", "length", "maximum", "compare",
        "fromIntegral", "show", "pred", "succ", "even", "odd", "mod", "div", "words",
        "lines", "unlines", "intercalate", "chr", "ord", "toUpper", "putStrLn",
        "replicate", "guard", "break", "flip", "id", "head", "tail", "fst", "snd",
        "Just", "Nothing", "Left", "Right", "EmptyTree", "Node", "Empty", "True", "False",
        "Folder", "Ordering", "ExceptT", "State", "StateT", "Either", "ReaderT", "TVar",
        "STM", "IO", "Text", "Map", "DList", "Property", "Expr", "Pair", "Fst",
        "Concurrently", "MonadUnliftIO", "IOE", "modify'", "throwError", "readTVar",
        "writeTVar", "check", "race", "threadDelay", "runConcurrently", "forAll",
        "property", "bracket", "withFile", "mask", "build", "UNPACK", "StrictData",
        "DerivingVia", "DeriveFunctor", "GeneralizedNewtypeDeriving", "moveKnight",
        "quicksortDesc", "inorder", "treeMap", "safeDiv", "roadStepFast", "goUp",
        "deleteCur", "safeFsTo", "takeToken", "timeoutEither", "sumAndLen", "wordFreq",
        "emptyDL", "singletonDL", "prodLimit", "inMany", "step",
        ">>=", "<$>", "<*>", "<>", "<=<", ">=>", ">>", "++", "&&", "||", ">=", "<=", "==", "/=", "$"
    ]

    private static let excludedKeywords: Set<String> = [
        "module", "where", "import", "qualified", "as", "hiding", "data", "newtype",
        "type", "class", "instance", "deriving", "stock", "anyclass", "via",
        "let", "in", "case", "of", "if", "then", "else", "do", "forall", "infix",
        "infixl", "infixr", "family", "default", "LANGUAGE"
    ]

    private static let relatedDistractors: [String: [String]] = [
        "foldr": ["foldl'", "scanl", "traverse"],
        "foldl": ["foldr", "foldl'", "zipWith"],
        "foldl'": ["foldr", "foldl", "scanr"],
        "foldM": ["foldr", "mapM", "traverse"],
        "fmap": ["pure", "traverse", "bind"],
        "map": ["filter", "foldr", "concatMap"],
        "filter": ["takeWhile", "partition", "map"],
        "take": ["drop", "takeWhile", "splitAt"],
        "takeWhile": ["dropWhile", "filter", "take"],
        "zip": ["zipWith", "unzip", "concat"],
        "sum": ["product", "length", "foldl'"],
        "Just": ["Nothing", "Right", "Left"],
        "Nothing": ["Just", "Left", "Empty"],
        "Left": ["Right", "Nothing", "Just"],
        "Right": ["Left", "Just", "Nothing"],
        "EmptyTree": ["Node", "Nothing", "Empty"],
        "Node": ["EmptyTree", "Leaf", "Just"],
        ">>=": ["<$>", "<*>", ">>"],
        "<$>": ["<*>", ">>=", "."],
        "<*>": ["<$>", ">>=", "<>"],
        "<>": ["++", ">>=", "<*>"],
        "<=<": [">=>", ">>=", "."],
        ">>": [">>=", "<*>", "<>"],
        "++": [":", "<>", "concat"],
        "return": ["pure", "join", "lift"],
        "pure": ["return", "fmap", "empty"],
        "guard": ["when", "unless", "filter"],
        "TVar": ["MVar", "IORef", "TMVar"],
        "STM": ["IO", "ReaderT", "ExceptT"],
        "readTVar": ["writeTVar", "retry", "atomically"],
        "writeTVar": ["modifyTVar'", "readTVar", "retry"],
        "check": ["retry", "guard", "when"],
        "race": ["concurrently", "forkIO", "async"],
        "ExceptT": ["StateT", "ReaderT", "MaybeT"],
        "StateT": ["ReaderT", "ExceptT", "WriterT"],
        "ReaderT": ["StateT", "ExceptT", "Identity"],
        "modify'": ["put", "get", "asks"],
        "throwError": ["catchError", "fail", "retry"],
        "bracket": ["finally", "mask", "onException"],
        "MonadUnliftIO": ["MonadIO", "MonadBase", "MonadFix"],
        "fromIntegral": ["realToFrac", "truncate", "round"],
        "compare": ["ordering", "min", "max"],
        "even": ["odd", "null", "not"],
        "odd": ["even", "elem", "any"],
        "mod": ["div", "rem", "quot"],
        "div": ["mod", "quot", "rem"],
        "pred": ["succ", "head", "init"],
        "succ": ["pred", "last", "tail"],
        "words": ["lines", "unwords", "intercalate"],
        "lines": ["unlines", "words", "splitAt"],
        "unlines": ["unwords", "lines", "concat"],
        "intercalate": ["intersperse", "concat", "unwords"],
        "iterate": ["repeat", "cycle", "unfoldr"],
        "flip": ["const", "curry", "id"],
        "id": ["const", "flip", "fix"],
        "build": ["augment", "foldr", "unfoldr"],
        "StrictData": ["BangPatterns", "UnboxedTuples", "OverloadedStrings"],
        "UNPACK": ["INLINE", "SPECIALIZE", "NOINLINE"],
        "-O2": ["-O0", "-Wall", "-threaded"],
        "+RTS": ["-rtsopts", "-prof", "-ddump-simpl"]
    ]

    private static let fallbackPool: [String] = [
        "foldr", "foldl'", "fmap", "pure", "map", "filter", "Just", "Nothing",
        "Left", "Right", ">>=", "<$>", "<*>", "return", "traverse", "mconcat"
    ]

    static func extractChapterVocabulary(from chapter: Chapter) -> [String] {
        var vocab: [String] = []
        var seen = Set<String>()
        func harvest(_ code: String) {
            for token in HaskellSyntaxHighlighter.tokenize(code) {
                switch token.kind {
                case .typeName:
                    if token.text.count >= 2 && !excludedKeywords.contains(token.text) && seen.insert(token.text).inserted {
                        vocab.append(token.text)
                    }
                case .operator:
                    if priorityTokens.contains(token.text) && seen.insert(token.text).inserted {
                        vocab.append(token.text)
                    }
                case .plain:
                    for word in extractAsciiIdentifiers(from: token.text) where word.count >= 3 && !excludedKeywords.contains(word) {
                        if seen.insert(word).inserted {
                            vocab.append(word)
                        }
                    }
                case .comment, .keyword, .literal:
                    break
                }
            }
        }
        for section in chapter.sections {
            if let c = section.code { harvest(c.renderedCode) }
            if let extras = section.extraCodes {
                for extra in extras { harvest(extra.renderedCode) }
            }
            if let contrast = section.imperativeContrast { harvest(contrast.haskell) }
        }
        return vocab
    }

    private static func extractAsciiIdentifiers(from text: String) -> [String] {
        var result: [String] = []
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isASCII && c.isLetter {
                let start = i
                i += 1
                while i < chars.count {
                    let ch = chars[i]
                    if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "'") {
                        i += 1
                    } else {
                        break
                    }
                }
                result.append(String(chars[start..<i]))
            } else {
                i += 1
            }
        }
        return result
    }

    static func build(
        solution: String,
        chapterVocabulary: [String],
        seedKey: String
    ) -> PreparedExercisePractice {
        let chars = Array(extractCompactTemplate(from: solution))

        var candidates = scanCandidateSpans(in: chars, includeComments: false)
        if candidates.count < 2 {
            candidates = scanCandidateSpans(in: chars, includeComments: true)
        }

        let chosenBlanks = selectTargetBlanks(from: candidates)
        let (lines, expectedTokens) = assemblePracticeLines(from: chars, blanks: chosenBlanks)
        let choices = buildShuffledTokenChoices(
            expectedTokens: expectedTokens,
            chapterVocabulary: chapterVocabulary,
            seedKey: seedKey
        )

        return PreparedExercisePractice(
            lines: lines,
            expectedTokens: expectedTokens,
            choices: choices
        )
    }

    // Keep the interactive template compact (max 6 core non-empty lines) so it never scrolls or overwhelms iPad layout
    private static func extractCompactTemplate(from solution: String) -> String {
        let rawLines = solution.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var keptLines: [String] = []
        keptLines.reserveCapacity(min(rawLines.count, 6))
        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("--") && keptLines.count >= 1 { continue }
            if trimmed.hasPrefix("import ") && rawLines.count > 5 { continue }
            keptLines.append(rawLine)
            if keptLines.count >= 6 { break }
        }
        if keptLines.isEmpty {
            keptLines = [solution.trimmingCharacters(in: .whitespacesAndNewlines)]
        }
        return keptLines.joined(separator: "\n")
    }

    // Scan candidate tokens across the template (handles Haskell source, GHCi `:t` commands, and prose+code explanations)
    private static func scanCandidateSpans(
        in chars: [Character],
        includeComments: Bool
    ) -> [CandidateSpan] {
        let n = chars.count
        let opSet: Set<Character> = [">", "<", "=", "$", "+", "&", "|", "/", ".", ":"]
        var found: [CandidateSpan] = []
        var i = 0

        while i < n {
            let c = chars[i]

            // Skip Haskell line comments `-- ...` unless fallback scan is requested (e.g. `:t filter -- filter :: ...`)
            if c == "-", i + 1 < n, chars[i + 1] == "-" {
                if !includeComments {
                    while i < n && chars[i] != "\n" { i += 1 }
                    continue
                } else {
                    i += 2
                    continue
                }
            }
            // Skip string literals `"..."`
            if c == "\"" {
                i += 1
                while i < n && chars[i] != "\"" {
                    if chars[i] == "\\" && i + 1 < n { i += 2 } else { i += 1 }
                }
                if i < n { i += 1 }
                continue
            }
            // GHCi commands like `:t`, `:type`, `:i`, `:k` at start of line
            if c == ":", i + 1 < n, chars[i + 1].isASCII && chars[i + 1].isLetter {
                let prevIsStart = (i == 0) || chars[i - 1] == "\n" || chars[i - 1].isWhitespace
                if prevIsStart {
                    let start = i
                    i += 2
                    while i < n && chars[i].isASCII && chars[i].isLetter { i += 1 }
                    let cmd = String(chars[start..<i])
                    found.append(CandidateSpan(start: start, end: i, text: cmd, priority: 3))
                    continue
                }
            }
            // CLI flags like `-O2` or `+RTS` (e.g. Ch.20.3)
            if (c == "-" || c == "+"), i + 1 < n, chars[i + 1].isASCII && chars[i + 1].isLetter {
                let prevIsSpaceOrTick = (i == 0) || chars[i - 1].isWhitespace || chars[i - 1] == "`"
                if prevIsSpaceOrTick {
                    let start = i
                    i += 2
                    while i < n && chars[i].isASCII && (chars[i].isLetter || chars[i].isNumber || chars[i] == "-") {
                        i += 1
                    }
                    let flag = String(chars[start..<i])
                    found.append(CandidateSpan(start: start, end: i, text: flag, priority: 3))
                    continue
                }
            }
            // ASCII Haskell identifier / constructor
            if c.isASCII && c.isLetter {
                let start = i
                i += 1
                while i < n {
                    let ch = chars[i]
                    if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "'") {
                        i += 1
                    } else {
                        break
                    }
                }
                let word = String(chars[start..<i])
                if !excludedKeywords.contains(word) {
                    if priorityTokens.contains(word) {
                        found.append(CandidateSpan(start: start, end: i, text: word, priority: 4))
                    } else if word.count >= 3 {
                        let isUpper = word.first?.isUppercase == true
                        found.append(CandidateSpan(start: start, end: i, text: word, priority: isUpper ? 3 : 2))
                    }
                }
                continue
            }
            // Multi-char iconic Haskell operators (`>>=`, `<$>`, `<*>`, `<>`, `<=<`, `++`, `&&`, `||`, `>=`, `<=`, `==`)
            if opSet.contains(c) {
                let start = i
                i += 1
                while i < n && opSet.contains(chars[i]) {
                    i += 1
                }
                let op = String(chars[start..<i])
                if priorityTokens.contains(op) {
                    found.append(CandidateSpan(start: start, end: i, text: op, priority: 4))
                } else if op == "." || op == ":" {
                    // Only treat isolated `.` or `:` with surrounding whitespace as operator candidates
                    let leftOk = start > 0 && chars[start - 1] == " "
                    let rightOk = i < n && chars[i] == " "
                    if leftOk && rightOk {
                        found.append(CandidateSpan(start: start, end: i, text: op, priority: 2))
                    }
                }
                continue
            }

            i += 1
        }
        return found
    }

    // Choose 2..4 well-spaced distinct-preferring target blanks in left-to-right reading order
    private static func selectTargetBlanks(from candidates: [CandidateSpan]) -> [CandidateSpan] {
        let targetCount = min(4, max(2, candidates.count >= 6 ? 3 : candidates.count))
        var chosen: [CandidateSpan] = []
        var usedTexts = Set<String>()

        let ranked = candidates.sorted { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            if lhs.text.count != rhs.text.count { return lhs.text.count > rhs.text.count }
            return lhs.start < rhs.start
        }

        for cand in ranked {
            if chosen.count >= targetCount { break }
            if usedTexts.contains(cand.text) { continue }
            let overlaps = chosen.contains { abs($0.start - cand.start) < 4 }
            if overlaps { continue }
            chosen.append(cand)
            usedTexts.insert(cand.text)
        }

        // If fewer than 2 distinct candidates, allow distinct positions
        if chosen.count < 2 {
            for cand in ranked {
                if chosen.count >= 2 { break }
                let overlaps = chosen.contains { !($0.end <= cand.start || cand.end <= $0.start) }
                if !overlaps {
                    chosen.append(cand)
                    usedTexts.insert(cand.text)
                }
            }
        }

        chosen.sort { $0.start < $1.start }
        return chosen
    }

    // Split template into line-by-line literal & blank segments
    private static func assemblePracticeLines(
        from chars: [Character],
        blanks: [CandidateSpan]
    ) -> ([PreparedExercisePracticeLine], [String]) {
        let n = chars.count
        var lines: [PreparedExercisePracticeLine] = []
        var expectedTokens: [String] = []
        var segmentIdCounter = 0
        var currentLineSegments: [PreparedExerciseBlankSegment] = []

        func pushLiteral(_ slice: String) {
            let sublines = slice.split(separator: "\n", omittingEmptySubsequences: false)
            for (sIdx, sub) in sublines.enumerated() {
                if sIdx > 0 {
                    lines.append(PreparedExercisePracticeLine(id: lines.count, segments: currentLineSegments))
                    currentLineSegments.removeAll(keepingCapacity: true)
                }
                let text = String(sub)
                if !text.isEmpty {
                    currentLineSegments.append(
                        PreparedExerciseBlankSegment(id: segmentIdCounter, text: text, blankIndex: nil)
                    )
                    segmentIdCounter += 1
                }
            }
        }

        var cursor = 0
        for (blankIdx, span) in blanks.enumerated() {
            if span.start > cursor {
                pushLiteral(String(chars[cursor..<span.start]))
            }
            currentLineSegments.append(
                PreparedExerciseBlankSegment(id: segmentIdCounter, text: span.text, blankIndex: blankIdx)
            )
            segmentIdCounter += 1
            expectedTokens.append(span.text)
            cursor = span.end
        }
        if cursor < n {
            pushLiteral(String(chars[cursor..<n]))
        }
        if !currentLineSegments.isEmpty || lines.isEmpty {
            lines.append(PreparedExercisePracticeLine(id: lines.count, segments: currentLineSegments))
        }

        return (lines, expectedTokens)
    }

    // Pick 2..3 plausible distractors (domain-related first -> chapter vocabulary -> curated fallback) and shuffle deterministically
    private static func buildShuffledTokenChoices(
        expectedTokens: [String],
        chapterVocabulary: [String],
        seedKey: String
    ) -> [PreparedExerciseTokenChoice] {
        let expectedSet = Set(expectedTokens)
        let distractorTarget = expectedTokens.count >= 3 ? 3 : 2
        var distractors: [String] = []
        var seenDistractors = expectedSet

        for target in expectedTokens {
            guard distractors.count < distractorTarget else { break }
            if let candidatesForToken = relatedDistractors[target] {
                for d in candidatesForToken where seenDistractors.insert(d).inserted {
                    distractors.append(d)
                    if distractors.count >= distractorTarget { break }
                }
            }
        }

        // Deterministic hash seed from seedKey
        var rngState: UInt64 = 14_695_981_039_346_656_037
        for byte in seedKey.utf8 {
            rngState ^= UInt64(byte)
            rngState = rngState &* 1_099_511_628_211
        }
        func nextRand() -> UInt64 {
            rngState = rngState &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return rngState
        }

        if distractors.count < distractorTarget && !chapterVocabulary.isEmpty {
            let offset = Int(nextRand() % UInt64(chapterVocabulary.count))
            for step in 0..<chapterVocabulary.count {
                let candidate = chapterVocabulary[(offset + step) % chapterVocabulary.count]
                if seenDistractors.insert(candidate).inserted {
                    distractors.append(candidate)
                    if distractors.count >= distractorTarget { break }
                }
            }
        }

        if distractors.count < distractorTarget {
            for candidate in fallbackPool where seenDistractors.insert(candidate).inserted {
                distractors.append(candidate)
                if distractors.count >= distractorTarget { break }
            }
        }

        var choices: [PreparedExerciseTokenChoice] = []
        choices.reserveCapacity(expectedTokens.count + distractors.count)
        for (idx, token) in expectedTokens.enumerated() {
            choices.append(PreparedExerciseTokenChoice(id: "e_\(idx)_\(token)", text: token, isDistractor: false))
        }
        for (idx, token) in distractors.enumerated() {
            choices.append(PreparedExerciseTokenChoice(id: "d_\(idx)_\(token)", text: token, isDistractor: true))
        }

        // Deterministic Fisher-Yates shuffle
        if choices.count > 1 {
            for idx in stride(from: choices.count - 1, through: 1, by: -1) {
                let swapIdx = Int(nextRand() % UInt64(idx + 1))
                if swapIdx != idx {
                    choices.swapAt(idx, swapIdx)
                }
            }
        }

        return choices
    }
}

