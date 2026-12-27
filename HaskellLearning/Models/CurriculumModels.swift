import Foundation

// MARK: - 1. Chapters Dataset (`chapters.json` -> `[Chapter]`)

public struct Epigraph: Codable, Hashable, Sendable {
    public let quote: String
    public let source: String?

    public init(quote: String, source: String? = nil) {
        self.quote = quote
        self.source = source
    }
}

public struct ImperativeContrast: Codable, Hashable, Sendable {
    public let title: String
    public let imperativeLabel: String?
    public let imperative: String
    public let haskell: String
    public let insight: String

    public init(
        title: String,
        imperativeLabel: String? = nil,
        imperative: String,
        haskell: String,
        insight: String
    ) {
        self.title = title
        self.imperativeLabel = imperativeLabel
        self.imperative = imperative
        self.haskell = haskell
        self.insight = insight
    }
}

public struct DerivationStep: Codable, Hashable, Sendable, Identifiable {
    public let expression: String
    public let note: String

    public var id: String { "\(expression)::\(note)" }

    public init(expression: String, note: String) {
        self.expression = expression
        self.note = note
    }
}

public struct SectionDerivation: Codable, Hashable, Sendable {
    public let title: String
    public let steps: [DerivationStep]

    public init(title: String, steps: [DerivationStep]) {
        self.title = title
        self.steps = steps
    }
}

public struct PitfallCallout: Codable, Hashable, Sendable {
    public let title: String
    public let body: String
    public let wrongCode: String?
    public let rightCode: String?

    public init(
        title: String,
        body: String,
        wrongCode: String? = nil,
        rightCode: String? = nil
    ) {
        self.title = title
        self.body = body
        self.wrongCode = wrongCode
        self.rightCode = rightCode
    }
}

public struct CodeSnippet: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let description: String
    public let code: String
    public let displayCode: String?
    public let typeQuery: String?
    public let expectedOutput: String?

    public var renderedCode: String {
        if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return displayCode
        }
        return code
    }

    public init(
        id: String,
        title: String,
        description: String,
        code: String,
        displayCode: String? = nil,
        typeQuery: String? = nil,
        expectedOutput: String? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.code = code
        self.displayCode = displayCode
        self.typeQuery = typeQuery
        self.expectedOutput = expectedOutput
    }
}

public struct ChapterSection: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let heading: String
    public let lead: String?
    public let content: [String]
    public let imperativeContrast: ImperativeContrast?
    public let derivation: SectionDerivation?
    public let keyPoints: [String]?
    public let pitfall: PitfallCallout?
    public let code: CodeSnippet?
    public let extraCodes: [CodeSnippet]?
    public let embedReduction: String?

    private enum CodingKeys: String, CodingKey {
        case id, heading, lead, content, imperativeContrast, derivation
        case keyPoints, pitfall, code, extraCodes, embedReduction
    }

    public init(
        id: String,
        heading: String,
        lead: String? = nil,
        content: [String],
        imperativeContrast: ImperativeContrast? = nil,
        derivation: SectionDerivation? = nil,
        keyPoints: [String]? = nil,
        pitfall: PitfallCallout? = nil,
        code: CodeSnippet? = nil,
        extraCodes: [CodeSnippet]? = nil,
        embedReduction: String? = nil
    ) {
        self.id = id
        self.heading = heading
        self.lead = lead
        self.content = content
        self.imperativeContrast = imperativeContrast
        self.derivation = derivation
        self.keyPoints = keyPoints
        self.pitfall = pitfall
        self.code = code
        self.extraCodes = extraCodes
        self.embedReduction = embedReduction
    }
}

public struct PitfallSummaryItem: Codable, Hashable, Sendable, Identifiable {
    public let title: String
    public let detail: String

    public var id: String { title }

    public init(title: String, detail: String) {
        self.title = title
        self.detail = detail
    }
}

public struct QuizQuestion: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let question: String
    public let options: [String]
    public let correctIndex: Int
    public let hint: String
    public let explanation: String
    public let codeCheck: String?

    public init(
        id: String,
        question: String,
        options: [String],
        correctIndex: Int,
        hint: String,
        explanation: String,
        codeCheck: String? = nil
    ) {
        self.id = id
        self.question = question
        self.options = options
        self.correctIndex = correctIndex
        self.hint = hint
        self.explanation = explanation
        self.codeCheck = codeCheck
    }
}

public struct ChapterExercise: Codable, Hashable, Sendable, Identifiable {
    public let prompt: String
    public let hint: String
    public let solution: String

    public var id: String { prompt }

    public init(prompt: String, hint: String, solution: String) {
        self.prompt = prompt
        self.hint = hint
        self.solution = solution
    }
}

public struct Chapter: Codable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let slug: String
    public let partNumber: String
    public let lyahTitle: String
    public let title: String
    public let subtitle: String
    public let stage: String
    public let stageLabel: String
    public let difficulty: String
    public let readingMinutes: Int
    public let summary: String
    public let epigraph: Epigraph?
    public let learningGoals: [String]
    public let relatedReduction: String?
    public let relatedLab: String?
    public let hackageRefs: [String]
    public let sections: [ChapterSection]
    public let pitfallsSummary: [PitfallSummaryItem]?
    public let takeaways: [String]?
    public let nextChapterPreview: String?
    public let quizzes: [QuizQuestion]
    public let exercises: [ChapterExercise]

    public var formattedNumber: String {
        String(format: "%02d", id)
    }

    private enum CodingKeys: String, CodingKey {
        case id, slug, partNumber, lyahTitle, title, subtitle, stage, stageLabel
        case difficulty, readingMinutes, summary, epigraph, learningGoals
        case relatedReduction, relatedLab, hackageRefs
        case sections, pitfallsSummary, takeaways, nextChapterPreview, quizzes, exercises
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(Int.self, forKey: .id)
        self.slug = try c.decodeIfPresent(String.self, forKey: .slug) ?? "ch-\(id)"
        self.partNumber = try c.decodeIfPresent(String.self, forKey: .partNumber) ?? String(format: "%02d", id)
        self.lyahTitle = try c.decodeIfPresent(String.self, forKey: .lyahTitle) ?? ""
        self.title = try c.decode(String.self, forKey: .title)
        self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        self.stage = try c.decodeIfPresent(String.self, forKey: .stage) ?? "core"
        self.stageLabel = try c.decodeIfPresent(String.self, forKey: .stageLabel) ?? "核心篇章"
        self.difficulty = try c.decodeIfPresent(String.self, forKey: .difficulty) ?? "进阶"
        self.readingMinutes = try c.decodeIfPresent(Int.self, forKey: .readingMinutes) ?? 15
        self.summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.epigraph = try c.decodeIfPresent(Epigraph.self, forKey: .epigraph)
        self.learningGoals = try c.decodeIfPresent([String].self, forKey: .learningGoals) ?? []
        self.relatedReduction = try c.decodeIfPresent(String.self, forKey: .relatedReduction)
        self.relatedLab = try c.decodeIfPresent(String.self, forKey: .relatedLab)
        self.hackageRefs = try c.decodeIfPresent([String].self, forKey: .hackageRefs) ?? []
        self.sections = try c.decodeIfPresent([ChapterSection].self, forKey: .sections) ?? []
        self.pitfallsSummary = try c.decodeIfPresent([PitfallSummaryItem].self, forKey: .pitfallsSummary)
        self.takeaways = try c.decodeIfPresent([String].self, forKey: .takeaways)
        self.nextChapterPreview = try c.decodeIfPresent(String.self, forKey: .nextChapterPreview)
        self.quizzes = try c.decodeIfPresent([QuizQuestion].self, forKey: .quizzes) ?? []
        self.exercises = try c.decodeIfPresent([ChapterExercise].self, forKey: .exercises) ?? []
    }
}

// MARK: - 2. Chapter Knowledge Dataset (`chapter_knowledge.json` -> `[ChapterKnowledge]`)

public struct GhcExtensionItem: Codable, Hashable, Sendable, Identifiable {
    public let name: String
    public let pragma: String
    public let since: String
    public let status: String
    public let summary: String
    public let example: String

    public var id: String { name }
}

public struct DeepInsightItem: Codable, Hashable, Sendable, Identifiable {
    public let title: String
    public let tag: String
    public let source: String
    public let body: String
    public let code: String?

    public var id: String { title }
}

public struct ChapterKnowledge: Codable, Hashable, Sendable, Identifiable {
    public let chapterId: Int
    public let ghcExtensions: [GhcExtensionItem]
    public let deepInsights: [DeepInsightItem]
    public let relatedReductionIds: [String]
    public let advancedReductionIds: [String]
    public let relatedTypeclassIds: [String]

    public var id: Int { chapterId }

    private enum CodingKeys: String, CodingKey {
        case chapterId, ghcExtensions, deepInsights, relatedReductionIds, advancedReductionIds, relatedTypeclassIds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.chapterId = try c.decode(Int.self, forKey: .chapterId)
        self.ghcExtensions = try c.decodeIfPresent([GhcExtensionItem].self, forKey: .ghcExtensions) ?? []
        self.deepInsights = try c.decodeIfPresent([DeepInsightItem].self, forKey: .deepInsights) ?? []
        self.relatedReductionIds = try c.decodeIfPresent([String].self, forKey: .relatedReductionIds) ?? []
        self.advancedReductionIds = try c.decodeIfPresent([String].self, forKey: .advancedReductionIds) ?? []
        self.relatedTypeclassIds = try c.decodeIfPresent([String].self, forKey: .relatedTypeclassIds) ?? []
    }
}

// MARK: - 3. Equational Reduction Scenarios (`reduction_scenarios.json` -> `[ReductionScenario]`)

public struct ReductionStep: Codable, Hashable, Sendable, Identifiable {
    public let before: String
    public let redex: String
    public let after: String
    public let rule: String
    public let ruleKind: String
    public let explanation: String
    public let heapNote: String?

    public var id: String { "\(before)|\(redex)|\(after)|\(rule)" }

    public var fullExpression: String {
        "\(before)\(redex)\(after)"
    }
}

public struct ReductionVariant: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let shortLabel: String
    public let expression: String
    public let summary: String
    public let relatedChapterId: Int
    public let steps: [ReductionStep]

    private enum CodingKeys: String, CodingKey {
        case id, label, shortLabel, expression, summary, relatedChapterId, steps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.label = try c.decode(String.self, forKey: .label)
        self.shortLabel = try c.decodeIfPresent(String.self, forKey: .shortLabel) ?? label
        self.expression = try c.decode(String.self, forKey: .expression)
        self.summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.relatedChapterId = try c.decodeIfPresent(Int.self, forKey: .relatedChapterId) ?? 1
        self.steps = try c.decodeIfPresent([ReductionStep].self, forKey: .steps) ?? []
    }
}

public struct ReductionScenario: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let num: String
    public let title: String
    public let shortTitle: String
    public let enTitle: String
    public let tagline: String
    public let relatedChapterId: Int
    public let relatedChapterLabel: String
    public let variants: [ReductionVariant]

    private enum CodingKeys: String, CodingKey {
        case id, num, title, shortTitle, enTitle, tagline, relatedChapterId, relatedChapterLabel, variants
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.num = try c.decodeIfPresent(String.self, forKey: .num) ?? "01"
        self.title = try c.decode(String.self, forKey: .title)
        self.shortTitle = try c.decodeIfPresent(String.self, forKey: .shortTitle) ?? title
        self.enTitle = try c.decodeIfPresent(String.self, forKey: .enTitle) ?? ""
        self.tagline = try c.decodeIfPresent(String.self, forKey: .tagline) ?? ""
        self.relatedChapterId = try c.decodeIfPresent(Int.self, forKey: .relatedChapterId) ?? 1
        self.relatedChapterLabel = try c.decodeIfPresent(String.self, forKey: .relatedChapterLabel) ?? "第 \(relatedChapterId) 章"
        self.variants = try c.decodeIfPresent([ReductionVariant].self, forKey: .variants) ?? []
    }
}

// MARK: - 4. Typeclass Graph & Typed Holes (`typeclass_graph.json` -> `TypeclassGraphDataset`)

public struct TypeclassCluster: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let labelZh: String
    public let labelEn: String
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    private enum CodingKeys: String, CodingKey {
        case id, labelZh, labelEn, x, y, width, height
    }

    public init(
        id: String,
        labelZh: String,
        labelEn: String,
        x: Double = 0,
        y: Double = 0,
        width: Double = 0,
        height: Double = 0
    ) {
        self.id = id
        self.labelZh = labelZh
        self.labelEn = labelEn
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.labelZh = try c.decode(String.self, forKey: .labelZh)
        self.labelEn = try c.decodeIfPresent(String.self, forKey: .labelEn) ?? labelZh
        self.x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        self.y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        self.width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 0
        self.height = try c.decodeIfPresent(Double.self, forKey: .height) ?? 0
    }
}

public struct TypeclassLaw: Codable, Hashable, Sendable, Identifiable {
    public let name: String
    public let equation: String
    public let explanation: String

    public var id: String { "\(name)::\(equation)" }
}

public struct TypeclassInstanceExample: Codable, Hashable, Sendable, Identifiable {
    public let container: String   // e.g. "Maybe", "[]", "Either e", "(->) r", "IO"
    public let snippet: String     // concise Haskell instance implementation/behavior
    public let note: String        // 1-line intuition

    public var id: String { container }

    // Backwards-compatible aliases matching legacy `TypeclassInstanceNote` JSON & view accessors
    public var typeName: String { container }
    public var behavior: String { note }
    public var example: String? { snippet.isEmpty ? nil : snippet }

    public init(container: String, snippet: String, note: String) {
        self.container = container
        self.snippet = snippet
        self.note = note
    }

    public init(typeName: String, behavior: String, example: String? = nil) {
        self.container = typeName
        self.snippet = example ?? ""
        self.note = behavior
    }

    private enum CodingKeys: String, CodingKey {
        case container, snippet, note
        case typeName, behavior, example
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let container = try c.decodeIfPresent(String.self, forKey: .container) {
            self.container = container
            let decodedSnippet = try c.decodeIfPresent(String.self, forKey: .snippet)
                ?? (try c.decodeIfPresent(String.self, forKey: .example) ?? "")
            let decodedNote = try c.decodeIfPresent(String.self, forKey: .note)
                ?? (try c.decodeIfPresent(String.self, forKey: .behavior) ?? "")
            self.snippet = decodedSnippet
            self.note = decodedNote
        } else {
            self.container = try c.decode(String.self, forKey: .typeName)
            self.note = try c.decodeIfPresent(String.self, forKey: .behavior) ?? ""
            self.snippet = try c.decodeIfPresent(String.self, forKey: .example) ?? ""
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(container, forKey: .container)
        try c.encode(snippet, forKey: .snippet)
        try c.encode(note, forKey: .note)
    }
}

public typealias TypeclassInstanceNote = TypeclassInstanceExample

public struct TypeclassNode: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let cluster: String
    public let x: Double
    public let y: Double
    public let kind: String
    public let kindShort: String
    public let module: String
    public let hackageUrl: String
    public let chapterId: Int
    public let chapterLabel: String
    public let superclasses: [String]
    public let subclasses: [String]
    public let companions: [String]?
    public let intuition: String
    public let minimalDefinition: String
    public let coreSignature: String
    public let laws: [TypeclassLaw]
    public let instances: [TypeclassInstanceExample]

    private enum CodingKeys: String, CodingKey {
        case id, cluster, x, y, kind, kindShort, module, hackageUrl
        case chapterId, chapterLabel, superclasses, subclasses, companions
        case intuition, minimalDefinition, coreSignature, laws, instances
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.cluster = try c.decodeIfPresent(String.self, forKey: .cluster) ?? "core"
        self.x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        self.y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        self.kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "(* -> *) -> Constraint"
        self.kindShort = try c.decodeIfPresent(String.self, forKey: .kindShort) ?? kind
        self.module = try c.decodeIfPresent(String.self, forKey: .module) ?? "Prelude"
        self.hackageUrl = try c.decodeIfPresent(String.self, forKey: .hackageUrl) ?? "https://hackage.haskell.org/package/base"
        self.chapterId = try c.decodeIfPresent(Int.self, forKey: .chapterId) ?? 1
        self.chapterLabel = try c.decodeIfPresent(String.self, forKey: .chapterLabel) ?? "第 \(chapterId) 章"
        self.superclasses = try c.decodeIfPresent([String].self, forKey: .superclasses) ?? []
        self.subclasses = try c.decodeIfPresent([String].self, forKey: .subclasses) ?? []
        self.companions = try c.decodeIfPresent([String].self, forKey: .companions)
        self.intuition = try c.decodeIfPresent(String.self, forKey: .intuition) ?? ""
        self.minimalDefinition = try c.decodeIfPresent(String.self, forKey: .minimalDefinition) ?? ""
        self.coreSignature = try c.decodeIfPresent(String.self, forKey: .coreSignature) ?? ""
        self.laws = try c.decodeIfPresent([TypeclassLaw].self, forKey: .laws) ?? []
        self.instances = try c.decodeIfPresent([TypeclassInstanceExample].self, forKey: .instances) ?? []
    }
}

public struct TypeclassEdgeLabelPos: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double
}

public struct TypeclassEdge: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let from: String
    public let to: String
    public let relation: String
    public let label: String?
    public let path: String?
    public let labelPos: TypeclassEdgeLabelPos?
}

public struct TypedHoleStep: Codable, Hashable, Sendable, Identifiable {
    public let step: Int
    public let source: String
    public let constraint: String
    public let detail: String

    public var id: Int { step }
}

public struct TypedHoleCandidate: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let code: String
    public let typeSignature: String
    public let isValid: Bool
    public let evalResult: String?
    public let ghcError: String?
    public let explanation: String

    private enum CodingKeys: String, CodingKey {
        case id, code, typeSignature, isValid, evalResult, ghcError, explanation
    }
}

public struct TypedHoleChallenge: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let conceptTag: String
    public let difficulty: String?
    public let relatedChapterId: Int?
    public let relatedTypeclass: String?
    public let exprBefore: String
    public let exprAfter: String
    public let holeDisplay: String
    public let fullTemplate: String
    public let inferredHoleType: String
    public let ghcHoleDiagnostic: String
    public let unificationSteps: [TypedHoleStep]
    public let candidates: [TypedHoleCandidate]

    private enum CodingKeys: String, CodingKey {
        case id, title, conceptTag, difficulty, relatedChapterId, relatedTypeclass, exprBefore, exprAfter
        case holeDisplay, fullTemplate, inferredHoleType, ghcHoleDiagnostic
        case unificationSteps, candidates
    }
}

public struct TypeclassGraphDataset: Codable, Hashable, Sendable {
    public let clusters: [TypeclassCluster]
    public let nodes: [TypeclassNode]
    public let edges: [TypeclassEdge]
    public let typedHoles: [TypedHoleChallenge]

    public static let empty = TypeclassGraphDataset(clusters: [], nodes: [], edges: [], typedHoles: [])
}

// MARK: - 5. Hackage Curated Signatures (`hackage_signatures.json` -> `[HackageSignature]`)

public struct HackageSignature: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let module: String
    public let signature: String
    public let hackageUrl: String
    public let category: String
    public let summary: String
    public let laws: [TypeclassLaw]?
    public let complexity: String?
    public let example: String?
    public let pitfall: String?
}

// MARK: - 6. Hackage Full Index (`hackage_index.json` -> `HackageIndexDataset`)

public struct HackageCorePackage: Codable, Hashable, Sendable, Identifiable {
    public let name: String
    public let version: String?
    public let modules: [String]?
    public let hackage_url: String?

    public var id: String { name }
}

public struct HackageIndexSignature: Codable, Hashable, Sendable, Identifiable {
    public let p: String
    public let m: String
    public let k: String
    public let n: String
    public let t: String
    public let d: String?
    public let ms: [String]?

    private enum CodingKeys: String, CodingKey {
        case p, m, k, n, t, d, ms
    }

    public init(
        p: String,
        m: String,
        k: String,
        n: String,
        t: String = "",
        d: String? = nil,
        ms: [String]? = nil
    ) {
        self.p = p
        self.m = m
        self.k = k
        self.n = n
        self.t = t
        self.d = d
        self.ms = ms
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.p = try container.decode(String.self, forKey: .p)
        self.m = try container.decode(String.self, forKey: .m)
        self.k = try container.decode(String.self, forKey: .k)
        self.n = try container.decode(String.self, forKey: .n)
        // Some typeclass/data declarations in hackage_index.json omit `t`.
        self.t = try container.decodeIfPresent(String.self, forKey: .t) ?? ""
        self.d = try container.decodeIfPresent(String.self, forKey: .d)
        self.ms = try container.decodeIfPresent([String].self, forKey: .ms)
    }

    public var id: String { "\(p)::\(m)::\(k)::\(n)::\(t)" }

    public var packageName: String { p }
    public var moduleName: String { m }
    public var kind: String { k }
    public var symbolName: String { n }
    public var typeSignature: String { t }
    public var docSummary: String? { d }

    public var hackageUrl: String {
        let dashed = m.replacingOccurrences(of: ".", with: "-")
        return "https://hackage.haskell.org/package/\(p)/docs/\(dashed).html"
    }
}

public struct HackageIndexPackage: Codable, Hashable, Sendable, Identifiable {
    public let n: String
    public let v: String
    public let vc: Int?
    public let s: String?
    public let c: String?
    public let l: String?
    public let r: Int?

    public var id: String { n }

    public var name: String { n }
    public var version: String { v }
    public var versionCount: Int { vc ?? 1 }
    public var synopsis: String { s ?? "" }
    public var category: String { c ?? "Uncategorized" }
    public var license: String { l ?? "" }
    public var reverseDeps: Int { r ?? 0 }

    public var hackageUrl: String {
        "https://hackage.haskell.org/package/\(n)"
    }
}

public struct HackageIndexCategory: Codable, Hashable, Sendable, Identifiable {
    public let category: String
    public let count: Int
    public let top: [String]?

    public var id: String { category }
}

public struct HackageIndexDataset: Codable, Hashable, Sendable {
    public let core_packages: [HackageCorePackage]?
    public let signatures: [HackageIndexSignature]
    public let packages: [HackageIndexPackage]
    public let categories: [HackageIndexCategory]?

    public var corePackages: [HackageCorePackage] { core_packages ?? [] }

    public static let empty = HackageIndexDataset(
        core_packages: [],
        signatures: [],
        packages: [],
        categories: []
    )
}

// MARK: - 7. FP Real-World Patterns (`fp_patterns.json` -> `[FPPatternItem]`)

public struct FPPatternItem: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let num: String
    public let title: String
    public let enTitle: String
    public let category: String
    public let difficulty: String
    public let summary: String
    public let problemStatement: String
    public let solutionExplanation: String
    public let antiPatternCode: String
    public let idiomaticCode: String
    public let relatedChapterIds: [Int]
    public let keyTakeaways: [String]

    private enum CodingKeys: String, CodingKey {
        case id, num, title, enTitle, category, difficulty, summary
        case problemStatement, solutionExplanation, antiPatternCode, idiomaticCode
        case relatedChapterIds, keyTakeaways
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.num = try c.decodeIfPresent(String.self, forKey: .num) ?? "01"
        self.title = try c.decode(String.self, forKey: .title)
        self.enTitle = try c.decodeIfPresent(String.self, forKey: .enTitle) ?? ""
        self.category = try c.decodeIfPresent(String.self, forKey: .category) ?? "架构模式"
        self.difficulty = try c.decodeIfPresent(String.self, forKey: .difficulty) ?? "进阶"
        self.summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.problemStatement = try c.decodeIfPresent(String.self, forKey: .problemStatement) ?? ""
        self.solutionExplanation = try c.decodeIfPresent(String.self, forKey: .solutionExplanation) ?? ""
        self.antiPatternCode = try c.decodeIfPresent(String.self, forKey: .antiPatternCode) ?? ""
        self.idiomaticCode = try c.decodeIfPresent(String.self, forKey: .idiomaticCode) ?? ""
        self.relatedChapterIds = try c.decodeIfPresent([Int].self, forKey: .relatedChapterIds) ?? []
        self.keyTakeaways = try c.decodeIfPresent([String].self, forKey: .keyTakeaways) ?? []
    }
}

// MARK: - 8. Concept Flashcards (`flashcards.json` -> `[FlashcardItem]`)

public struct FlashcardItem: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let chapterId: Int
    public let stageLabel: String
    public let category: String
    public let frontTitle: String
    public let frontPrompt: String
    public let frontCode: String?
    public let backAnswer: String
    public let backCode: String?
    public let intuitionNote: String

    private enum CodingKeys: String, CodingKey {
        case id, chapterId, stageLabel, category, frontTitle, frontPrompt
        case frontCode, backAnswer, backCode, intuitionNote
    }
}

// MARK: - 9. Concept Animations & Manim Videos (`animations_manifest.json` -> `[AnimationManifestItem]`)

public struct ConceptStoryBeat: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let timeRange: String
    public let startSeconds: Double
    public let title: String
    public let formula: String?
    public let explanation: String

    public init(
        id: String,
        timeRange: String,
        startSeconds: Double,
        title: String,
        formula: String? = nil,
        explanation: String
    ) {
        self.id = id
        self.timeRange = timeRange
        self.startSeconds = startSeconds
        self.title = title
        self.formula = formula
        self.explanation = explanation
    }
}

public struct AnimationManifestItem: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let description: String
    public let kind: String
    public let resourceName: String
    public let durationLabel: String
    public let concepts: [String]
    public let relatedChapterId: Int?
    public let relatedChapterIds: [Int]?
    public let relatedReductionIds: [String]?
    public let keyTakeaway: String?
    public let storyBeats: [ConceptStoryBeat]?

    public var isLottie: Bool { kind.lowercased() == "lottie" }
    public var isVideo: Bool { kind.lowercased() == "video" }

    /// Effective related chapter IDs prioritizing explicit `relatedChapterIds` over legacy single `relatedChapterId`.
    public var effectiveChapterIds: [Int] {
        if let ids = relatedChapterIds, !ids.isEmpty {
            return ids
        }
        if let single = relatedChapterId {
            return [single]
        }
        return []
    }

    /// Excludes decorative masthead/brand pulse assets from chapter and reduction concept cards.
    public var isMastheadOrChromeAsset: Bool {
        resourceName == "lambda_masthead_pulse" || id == "lottie-lambda-masthead-pulse"
    }

    public init(
        id: String,
        title: String,
        subtitle: String,
        description: String,
        kind: String,
        resourceName: String,
        durationLabel: String,
        concepts: [String] = [],
        relatedChapterId: Int? = nil,
        relatedChapterIds: [Int]? = nil,
        relatedReductionIds: [String]? = nil,
        keyTakeaway: String? = nil,
        storyBeats: [ConceptStoryBeat]? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.description = description
        self.kind = kind
        self.resourceName = resourceName
        self.durationLabel = durationLabel
        self.concepts = concepts
        self.relatedChapterId = relatedChapterId
        self.relatedChapterIds = relatedChapterIds
        self.relatedReductionIds = relatedReductionIds
        self.keyTakeaway = keyTakeaway
        self.storyBeats = storyBeats
    }
}

// MARK: - 10. Reader Tap-to-Inspect & Hoogle Match Tier Contracts

public struct ReaderSymbolInspectionResult: Equatable, Sendable {
    public let symbol: String
    public let moduleName: String
    public let signature: String
    public let summary: String
    public let hackageCuratedId: String?
    public let typeclassId: String?
    public let hackageIndexSignature: HackageIndexSignature?

    public init(
        symbol: String,
        moduleName: String,
        signature: String,
        summary: String,
        hackageCuratedId: String? = nil,
        typeclassId: String? = nil,
        hackageIndexSignature: HackageIndexSignature? = nil
    ) {
        self.symbol = symbol
        self.moduleName = moduleName
        self.signature = signature
        self.summary = summary
        self.hackageCuratedId = hackageCuratedId
        self.typeclassId = typeclassId
        self.hackageIndexSignature = hackageIndexSignature
    }
}

public enum HoogleMatchTier: String, Equatable, Hashable, Sendable {
    case standard
    case alphaEquivalent
    case reorderedArgs
}
