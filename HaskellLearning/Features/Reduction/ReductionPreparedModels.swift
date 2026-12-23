import SwiftUI

// MARK: - Adaptive Quiet 3-Tone Editorial Syntax Palette (Synced 1:1 with HaskellSyntaxHighlighter)

internal enum ReductionSyntaxColors {
    static let adaptive: EditorialSyntaxPalette = EditorialSyntaxPalette.adaptive

    static func resolved(isDark _: Bool) -> EditorialSyntaxPalette {
        adaptive
    }
}

// MARK: - Thread-Safe O(1) Scenario Cache (Off-Main-Thread Build & Full In-Memory Retention)

internal final class PreparedReductionScenarioCache: @unchecked Sendable {
    internal static let shared = PreparedReductionScenarioCache()

    private final class Storage: @unchecked Sendable {
        let lock = NSLock()
        var byId: [String: PreparedReductionScenario] = [:]
        var didScheduleInitialPrewarm: Bool = false
    }

    private static let storage = Storage()
    /// Holds all 21 scenarios (plus headroom) concurrently in memory so cached switches cost 0ms.
    private static let maxEntries = 32

    private init() {}

    /// Stage-1 startup prewarm hook: idempotently pre-builds the default + top reduction scenarios
    /// off-main-thread at `.utility` priority so entering `归约` has 0ms scenario preparation hitch.
    internal func prewarmInitialScenariosIfNeeded(scenarios: [ReductionScenario]) {
        guard !scenarios.isEmpty else { return }
        let shouldStart: Bool = Self.storage.lock.withLock {
            guard !Self.storage.didScheduleInitialPrewarm else { return false }
            Self.storage.didScheduleInitialPrewarm = true
            return true
        }
        guard shouldStart else { return }

        let initialBatch = Array(scenarios.prefix(4))
        Task.detached(priority: .utility) {
            for scenario in initialBatch {
                if !PreparedReductionScenarioCache.contains(scenario.id) {
                    let built = PreparedReductionScenarioCache.build(scenario)
                    PreparedReductionScenarioCache.store(built)
                }
            }
        }
    }

    static func cached(for scenarioId: String) -> PreparedReductionScenario? {
        storage.lock.lock()
        defer { storage.lock.unlock() }
        return storage.byId[scenarioId]
    }

    static func contains(_ scenarioId: String) -> Bool {
        storage.lock.lock()
        defer { storage.lock.unlock() }
        return storage.byId[scenarioId] != nil
    }

    static func store(_ prepared: PreparedReductionScenario) {
        storage.lock.lock()
        if storage.byId.count >= maxEntries && storage.byId[prepared.scenarioId] == nil {
            storage.byId.removeAll(keepingCapacity: true)
        }
        storage.byId[prepared.scenarioId] = prepared
        storage.lock.unlock()
    }

    static func build(_ scenario: ReductionScenario) -> PreparedReductionScenario {
        PreparedReductionScenario(scenario: scenario)
    }

    /// Synchronous lookup/build retained solely for embedded compact initializers.
    static func prepared(for scenario: ReductionScenario) -> PreparedReductionScenario {
        if let hit = cached(for: scenario.id) {
            return hit
        }
        let built = build(scenario)
        store(built)
        return built
    }

    /// Builds off-main-thread at `.userInitiated` priority on cache miss; returns immediately on hit.
    static func prepareAsync(for scenario: ReductionScenario) async -> PreparedReductionScenario {
        if let hit = cached(for: scenario.id) {
            return hit
        }
        let built = await Task.detached(priority: .userInitiated) {
            PreparedReductionScenario(scenario: scenario)
        }.value
        store(built)
        return built
    }

    /// Quiet background prewarm at `.utility` priority for neighboring scenarios (`index ± 1`).
    static func prewarm(_ scenario: ReductionScenario) async {
        guard !contains(scenario.id) else { return }
        let built = await Task.detached(priority: .utility) {
            PreparedReductionScenario(scenario: scenario)
        }.value
        store(built)
    }
}

// MARK: - Precomputed Cache Models (Built Once Per Scenario, Strictly Sendable)

internal struct PreparedReductionScenario: Equatable, Sendable {
    internal let scenarioId: String
    internal let num: String
    internal let title: String
    internal let shortTitle: String
    internal let enTitle: String
    internal let tagline: String
    internal let variants: [PreparedReductionVariant]

    internal init(scenario: ReductionScenario) {
        self.scenarioId = scenario.id
        self.num = scenario.num
        self.title = scenario.title
        self.shortTitle = scenario.shortTitle
        self.enTitle = scenario.enTitle
        self.tagline = scenario.tagline
        let allVariants = scenario.variants
        self.variants = allVariants.map { variant in
            let siblings = allVariants.filter { $0.id != variant.id }
            return PreparedReductionVariant(
                scenarioId: scenario.id,
                scenarioTitle: scenario.title,
                variant: variant,
                siblingVariants: siblings
            )
        }
    }
}

internal struct PreparedPredictionOption: Equatable, Identifiable, Sendable {
    let id: String
    let expression: String
    let isCorrect: Bool
    let misconceptionCue: String
    let highlighted: AttributedString

    init(
        id: String,
        expression: String,
        isCorrect: Bool,
        misconceptionCue: String
    ) {
        self.id = id
        self.expression = expression
        self.isCorrect = isCorrect
        self.misconceptionCue = misconceptionCue
        self.highlighted = HaskellExpressionHighlighter.highlight(expression)
    }

    func attributed() -> AttributedString {
        highlighted
    }
}

internal struct PreparedReductionVariant: Equatable, Identifiable, Sendable {
    let id: String
    let label: String
    let shortLabel: String
    let expression: String
    let summary: String
    let steps: [PreparedReductionStep]

    init(
        scenarioId: String,
        scenarioTitle: String,
        variant: ReductionVariant,
        siblingVariants: [ReductionVariant]
    ) {
        self.id = variant.id
        self.label = variant.label
        self.shortLabel = variant.shortLabel
        self.expression = variant.expression
        self.summary = variant.summary

        let rawSteps = variant.steps
        let count = rawSteps.count
        var builtSteps: [PreparedReductionStep] = []
        builtSteps.reserveCapacity(count)

        var forwardDiffs: [RedexContractumDiff?] = Array(repeating: nil, count: count)
        for idx in 0..<count {
            if idx + 1 < count {
                forwardDiffs[idx] = Self.computeDiff(from: rawSteps[idx], to: rawSteps[idx + 1])
            }
        }

        for idx in 0..<count {
            let raw = rawSteps[idx]
            let isFinal = (idx == count - 1)
            let incomingDiff: RedexContractumDiff? = idx > 0 ? forwardDiffs[idx - 1] : nil
            let outgoingDiff: RedexContractumDiff? = forwardDiffs[idx]
            let predictionOptions: [PreparedPredictionOption] = isFinal
                ? []
                : Self.buildPredictionOptions(
                    stepIndex: idx,
                    rawSteps: rawSteps,
                    variant: variant,
                    siblingVariants: siblingVariants
                )

            builtSteps.append(
                PreparedReductionStep(
                    identityKey: "\(scenarioId)::\(variant.id)::\(idx)",
                    index: idx,
                    raw: raw,
                    isFinalStep: isFinal,
                    incomingDiff: incomingDiff,
                    outgoingDiff: outgoingDiff,
                    predictionOptions: predictionOptions
                )
            )
        }
        self.steps = builtSteps
    }

    // MARK: - Deterministic Brilliant Prediction Deck Generator (Zero Runtime Allocation)

    private struct PredictionDistractorPool {
        var items: [(expr: String, cue: String)] = []
        var usedExpressions: Set<String>

        init(initialUsed: Set<String>) {
            self.usedExpressions = initialUsed
        }

        mutating func append(_ rawExpr: String, cue: String) {
            guard items.count < 2 else { return }
            let trimmed = rawExpr.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= 140, !usedExpressions.contains(trimmed) else { return }
            usedExpressions.insert(trimmed)
            items.append((trimmed, cue))
        }
    }

    private static func buildPredictionOptions(
        stepIndex: Int,
        rawSteps: [ReductionStep],
        variant: ReductionVariant,
        siblingVariants: [ReductionVariant]
    ) -> [PreparedPredictionOption] {
        guard stepIndex + 1 < rawSteps.count else { return [] }
        let current = rawSteps[stepIndex]
        let next = rawSteps[stepIndex + 1]
        let currentExpr = current.fullExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        let correctExpr = next.fullExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !correctExpr.isEmpty else { return [] }

        var pool = PredictionDistractorPool(initialUsed: [correctExpr, currentExpr])
        let initialBinding = extractLetBinding(from: rawSteps.first?.fullExpression ?? "")

        appendPedagogicalDistractors(
            current: current,
            currentExpr: currentExpr,
            correctExpr: correctExpr,
            initialBinding: initialBinding,
            into: &pool
        )
        appendStepSkippingDistractors(
            stepIndex: stepIndex,
            rawSteps: rawSteps,
            into: &pool
        )
        appendSiblingAndFallbackDistractors(
            stepIndex: stepIndex,
            current: current,
            currentExpr: currentExpr,
            correctExpr: correctExpr,
            rawSteps: rawSteps,
            siblingVariants: siblingVariants,
            into: &pool
        )

        return assembleDeterministicOptions(
            variantId: variant.id,
            stepIndex: stepIndex,
            correctExpr: correctExpr,
            distractors: pool.items
        )
    }

    private static func appendPedagogicalDistractors(
        current: ReductionStep,
        currentExpr: String,
        correctExpr: String,
        initialBinding: (name: String, rhs: String, body: String)?,
        into pool: inout PredictionDistractorPool
    ) {
        if let binding = extractLetBinding(from: currentExpr) {
            let duplicated = replaceIdentifier(binding.name, with: "(\(binding.rhs))", in: binding.body)
            pool.append(
                duplicated,
                cue: "这是 Call-by-Name 的重复展开；Call-by-Need 只在堆上建立单个共享 Thunk，不会急着把绑定体复制多份。"
            )
            if let eagerRhs = evaluateSimpleBinaryArithmetic(in: binding.rhs) {
                pool.append(
                    "let \(binding.name) = \(eagerRhs) in \(binding.body)",
                    cue: "这是急切求值（Call-by-Value）；惰性求值在绑定阶段不会立即计算右侧算术表达式。"
                )
                let eagerBody = replaceIdentifier(binding.name, with: eagerRhs, in: binding.body)
                pool.append(
                    eagerBody,
                    cue: "急切求值会提前算完绑定并代入；GHC 会先进入主体，等真正需求时再强制求值。"
                )
            }
        }

        if current.ruleKind.lowercased() == "share", let binding = initialBinding {
            let unshared = replaceIdentifier(binding.name, with: "(\(binding.rhs))", in: currentExpr)
            pool.append(
                unshared,
                cue: "忽略了堆节点共享（Sharing）：第一次求值后 Thunk 已被原地覆写，第二次引用直接复用结果。"
            )
        }

        if let eagerInner = reduceOneParenthesizedArithmetic(in: correctExpr) {
            pool.append(
                eagerInner,
                cue: "过早对内部子表达式执行了严格求值；惰性归约会在堆中保留未求值的 Thunk，而非立即折叠算术。"
            )
        }

        if currentExpr.contains("take ") && currentExpr.contains("[1..]") {
            pool.append(
                "take 3 [1, 2, 3]",
                cue: "无限流不会一次性展开完整列表；take 每次仅按需驱动 enumFrom 吐出一个 (:) 构造子。"
            )
        }

        if current.ruleKind.lowercased() == "shortcircuit" {
            if currentExpr.contains("False &&") {
                pool.append(
                    "False && undefined",
                    cue: "(&&) 对右操作数非严格：遇到 False 即立刻短路，绝不会去触碰右支的 undefined。"
                )
            } else if currentExpr.contains("Nothing >>=") {
                pool.append(
                    "Just (Nothing + 1)",
                    cue: "Monad 失败态命中 Nothing >>= _ = Nothing，会直接跳过右侧整个 lambda。"
                )
            } else if currentExpr.contains("take 0") {
                pool.append(
                    "1 : 2 : 3 : enumFrom 4",
                    cue: "take 0 _ = [] 是短路基准情形，会立即以 [] 收尾并丢弃尾部休眠 Thunk。"
                )
            }
        }

        if currentExpr.hasPrefix("do {") {
            let wrongSeq = correctExpr.replacingOccurrences(of: ">>=", with: ">>")
            pool.append(
                wrongSeq,
                cue: "注意 `<-` 绑定必须把解包出的值传给后续作用域，去糖后应使用 `(>>=)` 与 lambda，而非丢弃值的 `(>>)`。"
            )
        }
    }

    private static func appendStepSkippingDistractors(
        stepIndex: Int,
        rawSteps: [ReductionStep],
        into pool: inout PredictionDistractorPool
    ) {
        if stepIndex + 2 < rawSteps.count {
            pool.append(
                rawSteps[stepIndex + 2].fullExpression,
                cue: "这一步跳过了中间的按需归约环节；请追踪当前外层 Redex 精确的下一步重写。"
            )
        }
        if stepIndex + 1 < rawSteps.count - 1, let lastStep = rawSteps.last {
            pool.append(
                lastStep.fullExpression,
                cue: "这是最终范式而非当前单步结果；先确认紧接在当前 Redex 之后的中间状态。"
            )
        }
        if stepIndex + 3 < rawSteps.count {
            pool.append(
                rawSteps[stepIndex + 3].fullExpression,
                cue: "步幅跨得太远了，当前只需完成单个 Redex 的等式替换。"
            )
        }
    }

    private static func appendSiblingAndFallbackDistractors(
        stepIndex: Int,
        current: ReductionStep,
        currentExpr: String,
        correctExpr: String,
        rawSteps: [ReductionStep],
        siblingVariants: [ReductionVariant],
        into pool: inout PredictionDistractorPool
    ) {
        for sibling in siblingVariants {
            if pool.items.count >= 2 { break }
            let candidateIndices = [stepIndex + 1, stepIndex, max(0, sibling.steps.count - 1)]
            for sIdx in candidateIndices where sibling.steps.indices.contains(sIdx) {
                pool.append(
                    sibling.steps[sIdx].fullExpression,
                    cue: "这是对照变体的求值路径，注意当前变体在严格性与求值顺序上的差异。"
                )
            }
        }

        if stepIndex > 0 {
            pool.append(
                rawSteps[stepIndex - 1].fullExpression,
                cue: "这是上一步的表达式，归约应当向前推进而不是回退。"
            )
        }

        for idx in 0..<rawSteps.count where idx != stepIndex && idx != stepIndex + 1 {
            pool.append(
                rawSteps[idx].fullExpression,
                cue: "该表达式属于本推演中的其他阶段，并非当前 Redex 的直接下一步。"
            )
        }

        if pool.items.count < 2 {
            let trimmedRedex = current.redex.trimmingCharacters(in: .whitespacesAndNewlines)
            pool.append(
                "\(current.before)THUNK(\(trimmedRedex))\(current.after)",
                cue: "此处并不会将当前 Redex 原样再次封装为 Thunk。"
            )
        }
        if pool.items.count < 2 {
            pool.append(
                "(\(correctExpr)) `seq` \(currentExpr)",
                cue: "GHC 不会在无 `seq` 标注时插入额外的强制求值屏障。"
            )
        }
    }

    private static func assembleDeterministicOptions(
        variantId: String,
        stepIndex: Int,
        correctExpr: String,
        distractors: [(expr: String, cue: String)]
    ) -> [PreparedPredictionOption] {
        let rawOptions: [PreparedPredictionOption] = [
            PreparedPredictionOption(
                id: "\(variantId)-\(stepIndex)-correct",
                expression: correctExpr,
                isCorrect: true,
                misconceptionCue: ""
            )
        ] + distractors.enumerated().map { offset, item in
            PreparedPredictionOption(
                id: "\(variantId)-\(stepIndex)-d\(offset)",
                expression: item.expr,
                isCorrect: false,
                misconceptionCue: item.cue
            )
        }

        return rawOptions.sorted { lhs, rhs in
            let lh = fnv1a64("\(variantId)::\(stepIndex)::\(lhs.expression)")
            let rh = fnv1a64("\(variantId)::\(stepIndex)::\(rhs.expression)")
            if lh != rh { return lh < rh }
            return lhs.expression < rhs.expression
        }
    }

    private static func fnv1a64(_ string: String) -> UInt64 {
        var hash: UInt64 = 14695981039346656037
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return hash
    }

    private static func extractLetBinding(from expr: String) -> (name: String, rhs: String, body: String)? {
        guard expr.hasPrefix("let "),
              let eqRange = expr.range(of: " = "),
              let inRange = expr.range(of: " in ", range: eqRange.upperBound..<expr.endIndex) else {
            return nil
        }
        let name = String(expr[expr.index(expr.startIndex, offsetBy: 4)..<eqRange.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        let rhs = String(expr[eqRange.upperBound..<inRange.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        let body = String(expr[inRange.upperBound...])
            .trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "'" }),
              !rhs.isEmpty, !body.isEmpty else {
            return nil
        }
        return (name, rhs, body)
    }

    private static func replaceIdentifier(_ identifier: String, with replacement: String, in source: String) -> String {
        let chars = Array(source)
        let count = chars.count
        var output = ""
        var i = 0
        while i < count {
            if chars[i].isLetter || chars[i] == "_" {
                let start = i
                while i < count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let word = String(chars[start..<i])
                output.append(word == identifier ? replacement : word)
            } else {
                output.append(chars[i])
                i += 1
            }
        }
        return output
    }

    private static func evaluateSimpleBinaryArithmetic(in expr: String) -> String? {
        let parts = expr.split(separator: " ").map(String.init)
        guard parts.count == 3, let lhs = Int(parts[0]), let rhs = Int(parts[2]) else {
            return nil
        }
        switch parts[1] {
        case "+": return String(lhs + rhs)
        case "-": return String(lhs - rhs)
        case "*": return String(lhs * rhs)
        default: return nil
        }
    }

    private static func reduceOneParenthesizedArithmetic(in expr: String) -> String? {
        let chars = Array(expr)
        var i = 0
        while i < chars.count {
            if chars[i] == "(" {
                var j = i + 1
                while j < chars.count && chars[j] != ")" && chars[j] != "(" {
                    j += 1
                }
                if j < chars.count && chars[j] == ")" {
                    let inner = String(chars[(i + 1)..<j]).trimmingCharacters(in: .whitespaces)
                    if let evaluated = evaluateSimpleBinaryArithmetic(in: inner) {
                        let prefix = String(chars[0..<i])
                        let suffix = String(chars[(j + 1)...])
                        return prefix + evaluated + suffix
                    }
                }
            }
            i += 1
        }
        return nil
    }

    private static func computeDiff(from current: ReductionStep, to next: ReductionStep) -> RedexContractumDiff? {
        let fromRedex = current.redex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fromRedex.isEmpty else { return nil }

        let nextFull = next.fullExpression

        if nextFull.hasPrefix(current.before) && nextFull.hasSuffix(current.after) {
            let startOffset = current.before.count
            let endOffset = nextFull.count - current.after.count
            if endOffset >= startOffset {
                let startIdx = nextFull.index(nextFull.startIndex, offsetBy: startOffset)
                let endIdx = nextFull.index(nextFull.startIndex, offsetBy: endOffset)
                let contractum = String(nextFull[startIdx..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !contractum.isEmpty && contractum != fromRedex {
                    return RedexContractumDiff(fromRedex: fromRedex, toContractum: contractum)
                }
            }
        }

        let prevChars = Array(current.fullExpression)
        let nextChars = Array(nextFull)
        var prefixLen = 0
        let minLen = min(prevChars.count, nextChars.count)
        while prefixLen < minLen && prevChars[prefixLen] == nextChars[prefixLen] {
            prefixLen += 1
        }
        var suffixLen = 0
        while suffixLen < (minLen - prefixLen) &&
                prevChars[prevChars.count - 1 - suffixLen] == nextChars[nextChars.count - 1 - suffixLen] {
            suffixLen += 1
        }

        let nextMidEnd = nextChars.count - suffixLen
        if prefixLen <= nextMidEnd {
            let changed = String(nextChars[prefixLen..<nextMidEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !changed.isEmpty && changed != fromRedex && changed.count <= 96 {
                return RedexContractumDiff(fromRedex: fromRedex, toContractum: changed)
            }
        }

        let trimmedNext = nextFull.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNext.isEmpty && trimmedNext != fromRedex && trimmedNext.count <= 64 {
            return RedexContractumDiff(fromRedex: fromRedex, toContractum: trimmedNext)
        }

        return nil
    }
}

internal struct RedexContractumDiff: Equatable, Sendable {
    let fromRedex: String
    let toContractum: String
}

internal struct PreparedReductionStep: Equatable, Identifiable, Sendable {
    let identityKey: String
    let index: Int
    let stepNumberLabel: String
    let before: String
    let redex: String
    let after: String
    let fullExpression: String
    let rule: String
    let explanation: String
    let trimmedHeapNote: String?
    let isFinalStep: Bool
    let presentation: RuleKindPresentation
    let incomingDiff: RedexContractumDiff?
    let outgoingDiff: RedexContractumDiff?
    let predictionOptions: [PreparedPredictionOption]

    // Theme-invariant dynamic AttributedStrings backed by EditorialSyntaxPalette.adaptive (0ms Light ↔ Dark repaint)
    let beforeHighlighted: AttributedString
    let afterHighlighted: AttributedString

    // Precomputed deterministic Reduct / Alligator-Eggs AST (zero parsing in `body`)
    let reductTree: ReductVisualNode

    var id: Int { index }

    /// O(1) value equality: every `PreparedReductionStep` is immutable once built for `(scenarioId, variantId, index)`.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.identityKey == rhs.identityKey
    }

    init(
        identityKey: String,
        index: Int,
        raw: ReductionStep,
        isFinalStep: Bool,
        incomingDiff: RedexContractumDiff?,
        outgoingDiff: RedexContractumDiff?,
        predictionOptions: [PreparedPredictionOption]
    ) {
        self.identityKey = identityKey
        self.index = index
        self.stepNumberLabel = String(format: "%02d", index + 1)
        self.before = raw.before
        self.redex = raw.redex
        self.after = raw.after
        self.fullExpression = raw.fullExpression
        self.rule = raw.rule
        self.explanation = raw.explanation
        self.isFinalStep = isFinalStep
        self.presentation = RuleKindPresentation(kind: raw.ruleKind, isFinalStep: isFinalStep)
        self.incomingDiff = incomingDiff
        self.outgoingDiff = outgoingDiff
        self.predictionOptions = predictionOptions

        let trimmed = raw.heapNote?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.trimmedHeapNote = (trimmed?.isEmpty == false) ? trimmed : nil

        self.beforeHighlighted = HaskellExpressionHighlighter.highlight(raw.before)
        self.afterHighlighted = HaskellExpressionHighlighter.highlight(raw.after)
        self.reductTree = ReductExpressionParser.parse(
            before: raw.before,
            redex: raw.redex,
            after: raw.after,
            ruleKind: raw.ruleKind
        )
    }

    func beforeAttributed() -> AttributedString {
        beforeHighlighted
    }

    func afterAttributed() -> AttributedString {
        afterHighlighted
    }
}

// MARK: - Single-Pass O(n) Haskell Expression Highlighter (No Regex, Dynamic Light/Dark Adaptive)

internal enum HaskellExpressionHighlighter {
    private static let keywords: Set<String> = [
        "let", "in", "case", "of", "where", "do", "if", "then", "else",
        "data", "newtype", "type", "class", "instance", "deriving"
    ]

    private static let operatorScalars: Set<Character> = [
        "=", ">", "<", "+", "-", "*", "/", ":", "$", ".", "\\", "|", "&", "!", "?", "~", "^", "@"
    ]

    private static let delimiterScalars: Set<Character> = [
        "(", ")", "[", "]", "{", "}", ","
    ]

    static func highlight(_ source: String) -> AttributedString {
        guard !source.isEmpty else { return AttributedString() }

        let syntax = ReductionSyntaxColors.adaptive
        let defaultColor = syntax.ink
        let keywordColor = syntax.keyword
        let constructorColor = syntax.typeName
        let literalColor = syntax.literal
        let operatorColor = syntax.operator
        let punctuationColor = syntax.comment

        var result = AttributedString()
        let chars = Array(source)
        let count = chars.count
        var i = 0

        while i < count {
            let ch = chars[i]

            if ch.isWhitespace {
                let start = i
                while i < count && chars[i].isWhitespace { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = defaultColor
                result.append(segment)
                continue
            }

            if ch == "\"" {
                let start = i
                i += 1
                while i < count {
                    if chars[i] == "\\" && i + 1 < count {
                        i += 2
                        continue
                    }
                    let c = chars[i]
                    i += 1
                    if c == "\"" { break }
                }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = literalColor
                result.append(segment)
                continue
            }

            if ch.isNumber {
                let start = i
                while i < count && (chars[i].isNumber || chars[i] == ".") { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = literalColor
                result.append(segment)
                continue
            }

            if ch.isLetter || ch == "_" {
                let start = i
                while i < count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let word = String(chars[start..<i])
                var segment = AttributedString(word)
                if keywords.contains(word) {
                    segment.foregroundColor = keywordColor
                    segment.inlinePresentationIntent = .stronglyEmphasized
                } else if ch.isUppercase {
                    segment.foregroundColor = constructorColor
                } else {
                    segment.foregroundColor = defaultColor
                }
                result.append(segment)
                continue
            }

            if operatorScalars.contains(ch) {
                let start = i
                while i < count && operatorScalars.contains(chars[i]) { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = operatorColor
                result.append(segment)
                continue
            }

            if delimiterScalars.contains(ch) {
                let start = i
                while i < count && delimiterScalars.contains(chars[i]) { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = punctuationColor
                result.append(segment)
                continue
            }

            var segment = AttributedString(String(ch))
            segment.foregroundColor = defaultColor
            result.append(segment)
            i += 1
        }

        return result
    }
}


// MARK: - Safe Collection Subscript Helper

internal extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
