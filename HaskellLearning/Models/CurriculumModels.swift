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
    public let embedAnimation: String?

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
        embedReduction: String? = nil,
        embedAnimation: String? = nil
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
        self.embedAnimation = embedAnimation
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
    public let ghciCode: String?

    public var id: String { prompt }

    public init(prompt: String, hint: String, solution: String, ghciCode: String? = nil) {
        self.prompt = prompt
        self.hint = hint
        self.solution = solution
        self.ghciCode = ghciCode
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
    public let relatedAnimation: String?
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

public struct RelatedH99Item: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let difficulty: String?
    public let categoryZh: String
    public let why: String
}

public struct ChapterKnowledge: Codable, Hashable, Sendable, Identifiable {
    public let chapterId: Int
    public let ghcExtensions: [GhcExtensionItem]
    public let deepInsights: [DeepInsightItem]
    public let relatedReductionIds: [String]
    public let relatedTypeclassIds: [String]
    public let relatedH99: [RelatedH99Item]

    public var id: Int { chapterId }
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
    public let ghciCode: String
    public let ghciLabel: String
    public let relatedChapterId: Int
    public let relatedH99Ids: [String]?
    public let steps: [ReductionStep]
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
    public let relatedH99Ids: [String]
    public let variants: [ReductionVariant]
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
}

public struct TypeclassLaw: Codable, Hashable, Sendable, Identifiable {
    public let name: String
    public let equation: String
    public let explanation: String

    public var id: String { "\(name)::\(equation)" }
}

public struct TypeclassInstanceNote: Codable, Hashable, Sendable, Identifiable {
    public let typeName: String
    public let behavior: String
    public let example: String?

    public var id: String { typeName }
}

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
    public let instances: [TypeclassInstanceNote]
    public let ghciExample: String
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
    public let ghciCode: String
}

public struct TypedHoleChallenge: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let conceptTag: String
    public let relatedTypeclass: String?
    public let exprBefore: String
    public let exprAfter: String
    public let holeDisplay: String
    public let fullTemplate: String
    public let inferredHoleType: String
    public let ghcHoleDiagnostic: String
    public let unificationSteps: [TypedHoleStep]
    public let candidates: [TypedHoleCandidate]
    public let defaultGhciTypeQuery: String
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

// MARK: - 7. H-99 Problems Dataset (`h99_problems.json` -> `H99Dataset`)

public struct H99CategoryMeta: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let labelZh: String
    public let count: Int
}

public struct H99OtherExample: Codable, Hashable, Sendable, Identifiable {
    public let lang: String
    public let text: String

    public var id: String { "\(lang)::\(text)" }
}

public struct H99Solution: Codable, Hashable, Sendable, Identifiable {
    public let variant: Int
    public let note: String
    public let code: String

    public var id: Int { variant }
}

public struct H99Hints: Codable, Hashable, Sendable {
    public let approach: String
    public let signature: String
    public let keywords: [String]
}

public struct H99Problem: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let numberSort: Int
    public let title: String
    public let zhSummary: String
    public let category: String
    public let categoryZh: String
    public let group: String
    public let groupUrl: String
    public let difficulty: String?
    public let difficultyLevel: Int?
    public let description: String
    public let definitions: [String]
    public let examplesHaskell: [String]
    public let examplesOther: [H99OtherExample]
    public let solutionExpected: Bool
    public let noSolutionNote: String?
    public let specialKind: String
    public let solutionsUrl: String
    public let solutionCount: Int
    public let solutions: [H99Solution]
    public let signatures: [String]
    public let hints: H99Hints
    public let relatedChapters: [Int]
    public let relatedReductionId: String?

    private enum CodingKeys: String, CodingKey {
        case id, numberSort, title, zhSummary, category, categoryZh, group, groupUrl
        case difficulty, difficultyLevel, description, definitions, examplesHaskell
        case examplesOther, solutionExpected, noSolutionNote, specialKind, solutionsUrl
        case solutionCount, solutions, signatures, hints, relatedChapters, relatedReductionId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.numberSort = try c.decode(Int.self, forKey: .numberSort)
        self.title = try c.decode(String.self, forKey: .title)
        self.zhSummary = try c.decode(String.self, forKey: .zhSummary)
        self.category = try c.decode(String.self, forKey: .category)
        self.categoryZh = try c.decode(String.self, forKey: .categoryZh)
        self.group = try c.decode(String.self, forKey: .group)
        self.groupUrl = try c.decode(String.self, forKey: .groupUrl)
        self.difficulty = try c.decodeIfPresent(String.self, forKey: .difficulty)
        self.difficultyLevel = try c.decodeIfPresent(Int.self, forKey: .difficultyLevel)
        self.description = try c.decode(String.self, forKey: .description)
        self.definitions = try c.decodeIfPresent([String].self, forKey: .definitions) ?? []
        self.examplesHaskell = try c.decodeIfPresent([String].self, forKey: .examplesHaskell) ?? []
        self.examplesOther = try c.decodeIfPresent([H99OtherExample].self, forKey: .examplesOther) ?? []
        self.solutionExpected = try c.decodeIfPresent(Bool.self, forKey: .solutionExpected) ?? true
        self.noSolutionNote = try c.decodeIfPresent(String.self, forKey: .noSolutionNote)
        self.specialKind = try c.decodeIfPresent(String.self, forKey: .specialKind) ?? "standard"
        // Some discussion/open problems in h99_problems.json have null solutionsUrl.
        self.solutionsUrl = try c.decodeIfPresent(String.self, forKey: .solutionsUrl) ?? ""
        self.solutionCount = try c.decodeIfPresent(Int.self, forKey: .solutionCount) ?? 0
        self.solutions = try c.decodeIfPresent([H99Solution].self, forKey: .solutions) ?? []
        self.signatures = try c.decodeIfPresent([String].self, forKey: .signatures) ?? []
        self.hints = try c.decode(H99Hints.self, forKey: .hints)
        self.relatedChapters = try c.decodeIfPresent([Int].self, forKey: .relatedChapters) ?? []
        self.relatedReductionId = try c.decodeIfPresent(String.self, forKey: .relatedReductionId)
    }

    public var displayNumber: String {
        String(format: "P%02d", numberSort)
    }

    public var difficultyLabel: String {
        switch difficulty {
        case "*": return "入门 ★"
        case "**": return "进阶 ★★"
        case "***": return "挑战 ★★★"
        default: return "开放讨论"
        }
    }
}

public struct H99Dataset: Codable, Hashable, Sendable {
    public let source: String
    public let attribution: String
    public let problemCount: Int
    public let categories: [H99CategoryMeta]
    public let problems: [H99Problem]

    public static let empty = H99Dataset(
        source: "",
        attribution: "",
        problemCount: 0,
        categories: [],
        problems: []
    )
}

// MARK: - 8. FP Real-World Patterns (`fp_patterns.json` -> `[FPPatternItem]`)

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
    public let ghciDemo: String
    public let relatedChapterIds: [Int]
    public let keyTakeaways: [String]
}

// MARK: - 9. Concept Flashcards (`flashcards.json` -> `[FlashcardItem]`)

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
    public let ghciCheck: String?
}

// MARK: - 10. Animations Manifest (`animations_manifest.json` -> `[AnimationManifestItem]`)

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

    public var isLottie: Bool { kind.lowercased() == "lottie" }
    public var isVideo: Bool { kind.lowercased() == "video" }
}

// MARK: - GHCi Runtime Models

public enum GhciCommand: String, CaseIterable, Codable, Sendable, Identifiable {
    case eval
    case type
    case kind
    case info

    public var id: String { rawValue }

    public var promptPrefix: String {
        switch self {
        case .eval: return "ghci>"
        case .type: return ":t"
        case .kind: return ":k"
        case .info: return ":info"
        }
    }

    public var displayLabel: String {
        switch self {
        case .eval: return "求值 Eval"
        case .type: return "类型 :t"
        case .kind: return "种类 :k"
        case .info: return "信息 :info"
        }
    }
}

public enum GhciEnginePreference: String, CaseIterable, Codable, Sendable, Identifiable {
    case auto
    case playground
    case offline

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "自动（在线优先 / 离线回退）"
        case .playground: return "Haskell Playground (GHC)"
        case .offline: return "内置离线引擎 (JavaScriptCore)"
        }
    }

    public var shortName: String {
        switch self {
        case .auto: return "自动"
        case .playground: return "在线 GHC"
        case .offline: return "离线引擎"
        }
    }
}

public enum GhciEngineUsed: String, Codable, Sendable {
    case haskellPlayground = "haskell-playground"
    case builtinOffline = "builtin-offline"

    public var displayLabel: String {
        switch self {
        case .haskellPlayground: return "Playground GHC"
        case .builtinOffline: return "内置离线引擎"
        }
    }
}

public struct GhciEvalResult: Codable, Hashable, Sendable {
    public let ok: Bool
    public let stdout: String
    public let stderr: String
    public let inferredType: String?
    public let engine: GhciEngineUsed
    public let ghcVersion: String?
    public let elapsedMs: Int
    public let fallbackNotice: String?

    public init(
        ok: Bool,
        stdout: String,
        stderr: String,
        inferredType: String? = nil,
        engine: GhciEngineUsed,
        ghcVersion: String? = nil,
        elapsedMs: Int,
        fallbackNotice: String? = nil
    ) {
        self.ok = ok
        self.stdout = stdout
        self.stderr = stderr
        self.inferredType = inferredType
        self.engine = engine
        self.ghcVersion = ghcVersion
        self.elapsedMs = elapsedMs
        self.fallbackNotice = fallbackNotice
    }
}

public struct GhciHistoryEntry: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let command: GhciCommand
    public let input: String
    public let result: GhciEvalResult

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        command: GhciCommand,
        input: String,
        result: GhciEvalResult
    ) {
        self.id = id
        self.timestamp = timestamp
        self.command = command
        self.input = input
        self.result = result
    }
}
