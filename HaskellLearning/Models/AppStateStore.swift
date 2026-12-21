import Foundation
import Observation
import SwiftUI

// MARK: - App Navigation Modes

public enum AppMode: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case reader
    case reduction
    case typeclass
    case hackage
    case patterns
    case flashcards

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .reader: return "精读"
        case .reduction: return "归约步进"
        case .typeclass: return "类型类图谱"
        case .hackage: return "Hackage 速查"
        case .patterns: return "实战模式"
        case .flashcards: return "概念卡片"
        }
    }

    public var shortTitle: String {
        switch self {
        case .reader: return "精读"
        case .reduction: return "归约"
        case .typeclass: return "图谱"
        case .hackage: return "Hackage"
        case .patterns: return "模式"
        case .flashcards: return "卡片"
        }
    }

    public var subtitle: String {
        switch self {
        case .reader: return "20 章交互式纯函数式精读专著"
        case .reduction: return "Call-by-Need 等式规约与 Thunk 追踪"
        case .typeclass: return "代数层级图谱与 Typed Holes 推导"
        case .hackage: return "base 核心签名与现代生态索引"
        case .patterns: return "生产级纯函数式架构与反模式对比"
        case .flashcards: return "间隔复习与核心类型签名记忆卡"
        }
    }

    public var systemImage: String {
        switch self {
        case .reader: return "book.closed"
        case .reduction: return "arrow.triangle.branch"
        case .typeclass: return "point.3.connected.trianglepath.dotted"
        case .hackage: return "books.vertical"
        case .patterns: return "square.stack.3d.up"
        case .flashcards: return "rectangle.on.rectangle.angled"
        }
    }
}

// MARK: - Cross-Column Workspace Selection Enums

public enum TypeclassSubmode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case graph
    case typedHoles

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .graph: return "代数图谱"
        case .typedHoles: return "Typed Holes"
        }
    }
}

public enum ReductionSubmode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case equational = "等式归约"
    case playgrounds = "交互工坊"

    public var id: String { rawValue }
    public var title: String { rawValue }

    public var systemImage: String {
        switch self {
        case .equational: return "arrow.triangle.branch"
        case .playgrounds: return "slider.horizontal.3"
        }
    }

    public static func fromLaunchArgument(_ raw: String) -> ReductionSubmode? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "equational", "reduction", "steps":
            return .equational
        case "playgrounds", "playground", "labs", "studio":
            return .playgrounds
        default:
            return nil
        }
    }
}

public enum InteractivePlaygroundKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case cubeComposer = "cube"
    case ensoDataflow = "enso"
    case strudelRhythm = "strudel"

    public var id: String { rawValue }

    public var indexNumber: String {
        switch self {
        case .cubeComposer: return "01"
        case .ensoDataflow: return "02"
        case .strudelRhythm: return "03"
        }
    }

    public var title: String {
        switch self {
        case .cubeComposer: return "Cube Composer"
        case .ensoDataflow: return "Enso Dataflow"
        case .strudelRhythm: return "Strudel Rhythm"
        }
    }

    public var subtitle: String {
        switch self {
        case .cubeComposer: return "高阶函数流水线拼装与中间状态"
        case .ensoDataflow: return "Maybe / Either 短路数据流管道"
        case .strudelRhythm: return "纯函数循环变换与节奏工坊"
        }
    }

    public var shortLabel: String {
        switch self {
        case .cubeComposer: return "流水线"
        case .ensoDataflow: return "数据流"
        case .strudelRhythm: return "节拍环"
        }
    }

    public var iconName: String {
        switch self {
        case .cubeComposer: return "square.grid.3x1.below.line.grid.1x2"
        case .ensoDataflow: return "point.topleft.down.to.point.bottomright.curvepath"
        case .strudelRhythm: return "metronome"
        }
    }

    public var relatedChapterId: Int {
        switch self {
        case .cubeComposer: return 6
        case .ensoDataflow: return 12
        case .strudelRhythm: return 7
        }
    }

    public static func fromLaunchArgument(_ raw: String) -> InteractivePlaygroundKind? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "cube", "cubecomposer", "pipeline":
            return .cubeComposer
        case "enso", "ensodataflow", "dataflow", "luna":
            return .ensoDataflow
        case "strudel", "strudelrhythm", "rhythm", "tidal":
            return .strudelRhythm
        default:
            return nil
        }
    }
}

public enum ReductFadingLevel: String, CaseIterable, Identifiable, Hashable, Sendable {
    case visual = "图形块"
    case hybrid = "混合"
    case code = "纯代码"

    public var id: String { rawValue }
    public var title: String { rawValue }

    public var systemImage: String {
        switch self {
        case .visual: return "square.on.square"
        case .hybrid: return "square.split.2x1"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }

    public static func fromLaunchArgument(_ raw: String) -> ReductFadingLevel? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "visual", "blocks", "block":
            return .visual
        case "hybrid", "mixed":
            return .hybrid
        case "code", "text", "haskell":
            return .code
        default:
            return nil
        }
    }
}

public enum HackageBrowseScope: String, CaseIterable, Identifiable, Hashable, Sendable {
    case curated
    case indexSignatures
    case packages

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .curated: return "精选"
        case .indexSignatures: return "全量"
        case .packages: return "生态包"
        }
    }
}

public enum FlashcardFilterMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all
    case unmastered
    case mastered

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .all: return "全部"
        case .unmastered: return "待巩固"
        case .mastered: return "已掌握"
        }
    }
}

// MARK: - Raycast HUD Toast & Brilliant Momentum Models

public enum StudioHudTone: String, Hashable, Sendable {
    case neutral
    case accent
    case jade
    case vermilion
}

public struct StudioHudToast: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let icon: String
    public let message: String
    public let badge: String?
    public let tone: StudioHudTone

    public init(
        id: UUID = UUID(),
        icon: String,
        message: String,
        badge: String? = nil,
        tone: StudioHudTone = .neutral
    ) {
        self.id = id
        self.icon = icon
        self.message = message
        self.badge = badge
        self.tone = tone
    }
}

public struct RecommendedNextAction: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let icon: String
    public let mode: AppMode
    public let targetId: String
    public let xpHint: Int

    public init(
        title: String,
        subtitle: String,
        icon: String,
        mode: AppMode,
        targetId: String,
        xpHint: Int
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.mode = mode
        self.targetId = targetId
        self.xpHint = xpHint
    }
}

// MARK: - App State Store

@MainActor
@Observable
public final class AppStateStore {
    // MARK: Persistence Keys
    private enum StorageKey {
        static let readerAppearance = "haskell.readerAppearance"
        static let readerFontScale = "haskell.readerFontScale"
        static let legacyReaderTheme = "haskell.readerTheme"
        static let completedChapters = "haskell.completedChapterIds"
        static let chapterNotes = "haskell.chapterNotes"
        static let bookmarkedChapters = "haskell.bookmarkedChapterIds"
        static let flashcardMastery = "haskell.flashcardMastery"
        static let quizAnswers = "haskell.quizAnswers"
        static let activeChapterId = "haskell.activeChapterId"
        static let learningXP = "haskell.learningXP"
        static let dailyStreakDays = "haskell.dailyStreakDays"
        static let streakFreezeCharges = "haskell.streakFreezeCharges"
        static let lastActiveDayStamp = "haskell.lastActiveDayStamp"
        static let awardedXPKeys = "haskell.awardedXPKeys"
        static let solvedCheckpointIds = "haskell.solvedCheckpointIds"
        static let predictedReductionStepKeys = "haskell.predictedReductionStepKeys"
        static let solvedPlaygroundPuzzleIds = "haskell.solvedPlaygroundPuzzleIds"
        static let savedHighlightKeys = "haskell.savedHighlightKeys"
        static let flashcardPreset = "haskell.flashcardPreset"
        static let legacyFlashcardStyle = "haskell.flashcardStyle"
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var celebrationDismissTask: Task<Void, Never>?
    @ObservationIgnored private var hudDismissTask: Task<Void, Never>?
    @ObservationIgnored private var pendingSaveTasks: [String: Task<Void, Never>] = [:]

    // MARK: Root Navigation & Workspace State
    public var activeMode: AppMode = .reader
    public var initialHideSidebar: Bool = false
    public var isFocusReadingMode: Bool = false
    public var pendingScrollSectionId: String? = nil
    public var prefersReductionPredictMode: Bool = false

    // MARK: QA / Simulator Launch Flags (Populated only under #if DEBUG)
    public var debugAutoFlipCard: Bool = false
    public var debugFlashcardIndex: Int? = nil
    public var debugShowAppearancePopover: Bool = false
    public var debugOpenTypeclassSheet: Bool = false
    public var debugReductionPredictMode: Bool = false
    public var debugScrollToCheckpoint: Bool = false
    public var debugShowHudDemo: Bool = false
    public var debugOpenCardDesigner: Bool = false

    // MARK: Reader State
    public var activeChapterId: Int = 1 {
        didSet {
            let clamped = max(activeChapterId, 1)
            if activeChapterId != clamped {
                activeChapterId = clamped
                return
            }
            if oldValue != activeChapterId {
                defaults.set(activeChapterId, forKey: StorageKey.activeChapterId)
            }
        }
    }

    public var showScratchpad: Bool = false

    // MARK: Reduction & Interactive Playgrounds State
    public var selectedReductionId: String? = "lazy-sharing"
    public var reductionSubmode: ReductionSubmode = .equational
    public var selectedPlayground: InteractivePlaygroundKind = .cubeComposer
    public var reductFadingLevel: ReductFadingLevel = .code

    // MARK: Typeclass & Typed Holes State
    public var typeclassSubmode: TypeclassSubmode = .graph
    public var selectedTypeclassId: String? = "Monad"
    public var selectedTypedHoleId: String? = nil

    // MARK: Hackage Explorer State
    public var hackageScope: HackageBrowseScope = .curated
    public var hackageSearchQuery: String = ""
    public var selectedCuratedSignatureId: String? = nil
    public var selectedIndexSignature: HackageIndexSignature? = nil
    public var selectedIndexPackage: HackageIndexPackage? = nil

    // MARK: FP Patterns State
    public var selectedPatternId: String? = nil

    // MARK: Flashcards State
    public var selectedFlashcardDeckChapterId: Int? = nil
    public var selectedFlashcardId: String? = nil
    public var flashcardFilterMode: FlashcardFilterMode = .all

    // MARK: Reader Typography & Surface Preferences (Persisted)
    public var readerAppearance: ReaderAppearance = .light {
        didSet {
            if oldValue != readerAppearance {
                defaults.set(readerAppearance.rawValue, forKey: StorageKey.readerAppearance)
            }
        }
    }

    public var readerFontScale: ReaderFontScale = .standard {
        didSet {
            if oldValue != readerFontScale {
                defaults.set(readerFontScale.rawValue, forKey: StorageKey.readerFontScale)
            }
        }
    }

    public var flashcardPreset: FlashcardSurfacePreset = .atelierPaper {
        didSet {
            if oldValue != flashcardPreset {
                scheduleSaveString(flashcardPreset.rawValue, forKey: StorageKey.flashcardPreset)
            }
        }
    }

    /// Curated default reading column width (views can also use `EditorialMetrics.adaptiveReadingWidth(for:)`).
    public var readerColumnMaxWidth: CGFloat {
        EditorialMetrics.proseMaxWidth
    }

    // MARK: Persisted Study Progress
    public var completedChapterIds: Set<Int> = [] {
        didSet {
            completedChapterCount = completedChapterIds.count
            scheduleSaveJSON(Array(completedChapterIds).sorted(), forKey: StorageKey.completedChapters)
        }
    }

    public var chapterNotes: [Int: String] = [:] {
        didSet {
            let snapshot = Dictionary(uniqueKeysWithValues: chapterNotes.map { (String($0.key), $0.value) })
            scheduleSaveJSON(snapshot, forKey: StorageKey.chapterNotes, debounceMs: 400)
        }
    }

    public var bookmarkedChapterIds: Set<Int> = [] {
        didSet {
            scheduleSaveJSON(Array(bookmarkedChapterIds).sorted(), forKey: StorageKey.bookmarkedChapters)
        }
    }

    /// Mastery level per flashcard ID: 0 = new, 1 = again, 2 = good, 3 = mastered.
    public var flashcardMastery: [String: Int] = [:] {
        didSet {
            masteredFlashcardCount = flashcardMastery.values.reduce(0) { $0 + ($1 == 3 ? 1 : 0) }
            scheduleSaveJSON(flashcardMastery, forKey: StorageKey.flashcardMastery)
        }
    }

    /// Recorded chosen option index per quiz question ID.
    public var quizAnswers: [String: Int] = [:] {
        didSet {
            scheduleSaveJSON(quizAnswers, forKey: StorageKey.quizAnswers)
        }
    }

    // Precomputed O(1) counts so shell & sidebar badges never scan dictionaries during body evaluation.
    public private(set) var completedChapterCount: Int = 0
    public private(set) var masteredFlashcardCount: Int = 0
    public private(set) var solvedCheckpointCount: Int = 0
    public private(set) var predictedReductionStepCount: Int = 0
    public private(set) var solvedPlaygroundPuzzleCount: Int = 0
    public private(set) var savedHighlightCount: Int = 0

    // MARK: Brilliant Learning Momentum & Apple Books Reading State (Persisted)
    public private(set) var learningXP: Int = 0
    public private(set) var dailyStreakDays: Int = 0
    public private(set) var streakFreezeCharges: Int = 1
    public private(set) var lastActiveDayStamp: String? = nil
    public private(set) var awardedXPKeys: Set<String> = []

    public var solvedCheckpointIds: Set<String> = [] {
        didSet {
            solvedCheckpointCount = solvedCheckpointIds.count
            scheduleSaveJSON(Array(solvedCheckpointIds).sorted(), forKey: StorageKey.solvedCheckpointIds)
        }
    }

    public var predictedReductionStepKeys: Set<String> = [] {
        didSet {
            predictedReductionStepCount = predictedReductionStepKeys.count
            scheduleSaveJSON(Array(predictedReductionStepKeys).sorted(), forKey: StorageKey.predictedReductionStepKeys)
        }
    }

    public var solvedPlaygroundPuzzleIds: Set<String> = [] {
        didSet {
            solvedPlaygroundPuzzleCount = solvedPlaygroundPuzzleIds.count
            scheduleSaveJSON(Array(solvedPlaygroundPuzzleIds).sorted(), forKey: StorageKey.solvedPlaygroundPuzzleIds)
        }
    }

    public var savedHighlightKeys: Set<String> = [] {
        didSet {
            savedHighlightCount = savedHighlightKeys.count
            scheduleSaveJSON(Array(savedHighlightKeys).sorted(), forKey: StorageKey.savedHighlightKeys)
        }
    }

    // MARK: Celebration & Raycast Floating HUD Toast State
    public var celebrationMessage: String? = nil
    public var activeHudToast: StudioHudToast? = nil

    // MARK: Initialization

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let rawAppearance = defaults.string(forKey: StorageKey.readerAppearance) {
            let migrated = ReaderAppearance.fromStored(rawAppearance)
            self.readerAppearance = migrated
            if rawAppearance != migrated.rawValue {
                defaults.set(migrated.rawValue, forKey: StorageKey.readerAppearance)
            }
        } else if let legacy = defaults.string(forKey: StorageKey.legacyReaderTheme) {
            let migrated = ReaderAppearance.fromStored(legacy)
            self.readerAppearance = migrated
            defaults.set(migrated.rawValue, forKey: StorageKey.readerAppearance)
        }

        if let rawScale = defaults.string(forKey: StorageKey.readerFontScale) {
            self.readerFontScale = ReaderFontScale.fromStored(rawScale)
        }

        let savedChapter = defaults.integer(forKey: StorageKey.activeChapterId)
        if savedChapter >= 1 {
            self.activeChapterId = savedChapter
        }

        if let completed: [Int] = Self.loadJSON([Int].self, from: defaults, forKey: StorageKey.completedChapters) {
            let set = Set(completed)
            self.completedChapterIds = set
            self.completedChapterCount = set.count
        }
        if let rawNotes: [String: String] = Self.loadJSON([String: String].self, from: defaults, forKey: StorageKey.chapterNotes) {
            var restored: [Int: String] = [:]
            restored.reserveCapacity(rawNotes.count)
            for (key, value) in rawNotes {
                if let intKey = Int(key) {
                    restored[intKey] = value
                }
            }
            self.chapterNotes = restored
        }
        if let bookmarks: [Int] = Self.loadJSON([Int].self, from: defaults, forKey: StorageKey.bookmarkedChapters) {
            self.bookmarkedChapterIds = Set(bookmarks)
        }
        if let mastery: [String: Int] = Self.loadJSON([String: Int].self, from: defaults, forKey: StorageKey.flashcardMastery) {
            self.flashcardMastery = mastery
            self.masteredFlashcardCount = mastery.values.reduce(0) { $0 + ($1 == 3 ? 1 : 0) }
        }
        if let answers: [String: Int] = Self.loadJSON([String: Int].self, from: defaults, forKey: StorageKey.quizAnswers) {
            self.quizAnswers = answers
        }

        let storedXP = defaults.integer(forKey: StorageKey.learningXP)
        if storedXP > 0 {
            self.learningXP = storedXP
        }
        let storedStreak = defaults.integer(forKey: StorageKey.dailyStreakDays)
        if storedStreak > 0 {
            self.dailyStreakDays = storedStreak
        }
        if defaults.object(forKey: StorageKey.streakFreezeCharges) != nil {
            self.streakFreezeCharges = min(max(defaults.integer(forKey: StorageKey.streakFreezeCharges), 0), 2)
        }
        self.lastActiveDayStamp = defaults.string(forKey: StorageKey.lastActiveDayStamp)

        if let xpKeys: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.awardedXPKeys) {
            self.awardedXPKeys = Set(xpKeys)
        }
        if let checkpoints: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.solvedCheckpointIds) {
            let set = Set(checkpoints)
            self.solvedCheckpointIds = set
            self.solvedCheckpointCount = set.count
        }
        if let predicted: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.predictedReductionStepKeys) {
            let set = Set(predicted)
            self.predictedReductionStepKeys = set
            self.predictedReductionStepCount = set.count
        }
        if let solvedPlaygrounds: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.solvedPlaygroundPuzzleIds) {
            let set = Set(solvedPlaygrounds)
            self.solvedPlaygroundPuzzleIds = set
            self.solvedPlaygroundPuzzleCount = set.count
        }
        if let highlights: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.savedHighlightKeys) {
            let set = Set(highlights)
            self.savedHighlightKeys = set
            self.savedHighlightCount = set.count
        }
        if let rawPreset = defaults.string(forKey: StorageKey.flashcardPreset) {
            self.flashcardPreset = FlashcardSurfacePreset.fromStored(rawPreset)
        } else if let encodedPreset: String = Self.loadJSON(String.self, from: defaults, forKey: StorageKey.flashcardPreset) {
            self.flashcardPreset = FlashcardSurfacePreset.fromStored(encodedPreset)
        } else if let legacyPreset = Self.loadLegacyFlashcardPreset(from: defaults, forKey: StorageKey.legacyFlashcardStyle) {
            self.flashcardPreset = legacyPreset
        }
    }

    // MARK: - Deep-Link Navigation Helpers

    public func jumpToReduction(_ id: String) {
        reductionSubmode = .equational
        selectedReductionId = id
        activeMode = .reduction
    }

    public func jumpToPlayground(_ kind: InteractivePlaygroundKind) {
        reductionSubmode = .playgrounds
        selectedPlayground = kind
        activeMode = .reduction
    }

    public func jumpToTypeclass(_ id: String) {
        typeclassSubmode = .graph
        selectedTypeclassId = id
        activeMode = .typeclass
    }

    public func jumpToTypedHole(_ id: String) {
        typeclassSubmode = .typedHoles
        selectedTypedHoleId = id
        activeMode = .typeclass
    }

    public func jumpToHackage(query: String) {
        hackageSearchQuery = query
        hackageScope = .curated
        activeMode = .hackage
    }

    public func jumpToChapter(_ id: Int) {
        activeChapterId = max(id, 1)
        pendingScrollSectionId = nil
        activeMode = .reader
    }

    public func jumpToSection(chapterId: Int, sectionId: String) {
        activeChapterId = max(chapterId, 1)
        pendingScrollSectionId = sectionId
        activeMode = .reader
    }

    public func jumpToHackageCurated(id: String) {
        hackageScope = .curated
        hackageSearchQuery = ""
        selectedCuratedSignatureId = id
        activeMode = .hackage
    }

    public func jumpToHackagePackage(name: String) {
        hackageScope = .packages
        hackageSearchQuery = name
        activeMode = .hackage
    }

    public func jumpToPattern(_ id: String) {
        selectedPatternId = id
        activeMode = .patterns
    }

    public func jumpToFlashcards(chapterId: Int? = nil) {
        selectedFlashcardDeckChapterId = chapterId
        activeMode = .flashcards
    }

    public func jumpToFlashcard(id: String, chapterId: Int? = nil) {
        selectedFlashcardDeckChapterId = chapterId
        flashcardFilterMode = .all
        selectedFlashcardId = id
        activeMode = .flashcards
    }

    public func openReductionPredictChallenge(scenarioId: String? = nil) {
        if let scenarioId {
            selectedReductionId = scenarioId
        }
        reductionSubmode = .equational
        prefersReductionPredictMode = true
        activeMode = .reduction
    }

    // MARK: - Brilliant Recommended Next Action

    public var recommendedNextAction: RecommendedNextAction {
        if !completedChapterIds.contains(activeChapterId) {
            let num = String(format: "%02d", activeChapterId)
            return RecommendedNextAction(
                title: "精读第 \(num) 章",
                subtitle: "完成本章检查点与核心推导，巩固纯函数式直觉",
                icon: "book.closed",
                mode: .reader,
                targetId: "chapter:\(activeChapterId)",
                xpHint: 30
            )
        }

        if let nextUnread = (1...20).first(where: { !completedChapterIds.contains($0) }) {
            let num = String(format: "%02d", nextUnread)
            return RecommendedNextAction(
                title: "精读第 \(num) 章",
                subtitle: "沿着 5 阶段路线继续推进 Haskell 知识体系",
                icon: "book.closed",
                mode: .reader,
                targetId: "chapter:\(nextUnread)",
                xpHint: 30
            )
        }

        if predictedReductionStepCount < 10 {
            let target = selectedReductionId ?? "lazy-sharing"
            return RecommendedNextAction(
                title: "规约预测挑战",
                subtitle: "主动预测 Call-by-Need 下一步规约，检验惰性求值心智模型",
                icon: "arrow.triangle.branch",
                mode: .reduction,
                targetId: "reduction:\(target)",
                xpHint: 15
            )
        }

        return RecommendedNextAction(
            title: "复习概念卡片",
            subtitle: "用 3 分钟快速巩固核心类型签名与法则直觉",
            icon: "rectangle.on.rectangle.angled",
            mode: .flashcards,
            targetId: "flashcards:all",
            xpHint: 10
        )
    }

    /// Executes the 1-tap Brilliant "继续精进" guided jump cleanly.
    public func executeRecommendedNextAction() {
        let next = recommendedNextAction
        switch next.mode {
        case .reader:
            if next.targetId.hasPrefix("chapter:"),
               let id = Int(next.targetId.dropFirst("chapter:".count)) {
                jumpToChapter(id)
            } else {
                activeMode = .reader
            }
        case .reduction:
            let scenarioId = next.targetId.hasPrefix("reduction:")
                ? String(next.targetId.dropFirst("reduction:".count))
                : nil
            openReductionPredictChallenge(scenarioId: scenarioId)
        case .flashcards:
            jumpToFlashcards(chapterId: nil)
        case .typeclass, .hackage, .patterns:
            activeMode = next.mode
        }
    }

    // MARK: - Study Progress, Apple Books Reading & Brilliant Momentum Helpers

    public func isChapterCompleted(_ chapterId: Int) -> Bool {
        completedChapterIds.contains(chapterId)
    }

    public func isBookmarked(_ chapterId: Int) -> Bool {
        bookmarkedChapterIds.contains(chapterId)
    }

    public func isHighlighted(_ key: String) -> Bool {
        savedHighlightKeys.contains(key)
    }

    public func isCheckpointSolved(_ id: String) -> Bool {
        solvedCheckpointIds.contains(id)
    }

    public func isReductionStepPredicted(_ key: String) -> Bool {
        predictedReductionStepKeys.contains(key)
    }

    public func isPlaygroundSolved(_ id: String) -> Bool {
        solvedPlaygroundPuzzleIds.contains(id)
    }

    public func toggleChapterCompleted(_ chapterId: Int, chapterTitle: String? = nil) {
        if completedChapterIds.contains(chapterId) {
            completedChapterIds.remove(chapterId)
            showHud(
                icon: "arrow.uturn.backward.circle",
                message: "已取消第 \(String(format: "%02d", chapterId)) 章已读标记",
                tone: .neutral
            )
        } else {
            completedChapterIds.insert(chapterId)
            let label = chapterTitle.map { "已完成第 \(String(format: "%02d", chapterId)) 章 · \($0)" }
                ?? "已完成第 \(String(format: "%02d", chapterId)) 章精读"
            let awarded = awardXP(
                30,
                reason: "第 \(String(format: "%02d", chapterId)) 章精读达成",
                awardKey: "chapter-complete::\(chapterId)",
                showHudToast: false
            )
            triggerCelebration(awarded ? "\(label) (+30 XP)" : label)
        }
    }

    @discardableResult
    public func toggleChapterBookmarked(_ chapterId: Int) -> Bool {
        if bookmarkedChapterIds.contains(chapterId) {
            bookmarkedChapterIds.remove(chapterId)
            return false
        } else {
            bookmarkedChapterIds.insert(chapterId)
            return true
        }
    }

    @discardableResult
    public func toggleHighlight(_ key: String) -> Bool {
        if savedHighlightKeys.contains(key) {
            savedHighlightKeys.remove(key)
            showHud(icon: "highlighter", message: "已取消要点高亮", tone: .neutral)
            return false
        } else {
            savedHighlightKeys.insert(key)
            showHud(icon: "highlighter", message: "已高亮要点", badge: "书摘", tone: .accent)
            return true
        }
    }

    public func toggleFocusReadingMode() {
        isFocusReadingMode.toggle()
        showHud(
            icon: isFocusReadingMode ? "book.pages" : "sidebar.left",
            message: isFocusReadingMode ? "专注阅读模式" : "已恢复常规工作区",
            tone: isFocusReadingMode ? .accent : .neutral
        )
    }

    public func markCheckpointSolved(_ id: String, xp: Int = 20) {
        let inserted = solvedCheckpointIds.insert(id).inserted
        let awarded = awardXP(
            xp,
            reason: "检查点已掌握",
            awardKey: "checkpoint::\(id)",
            showHudToast: true
        )
        if inserted && !awarded {
            showHud(icon: "checkmark.seal.fill", message: "检查点已掌握", tone: .jade)
        }
    }

    public func markReductionStepPredicted(_ key: String, xp: Int = 15) {
        let inserted = predictedReductionStepKeys.insert(key).inserted
        let awarded = awardXP(
            xp,
            reason: "规约步预测正确",
            awardKey: "reduction-predict::\(key)",
            showHudToast: true
        )
        if inserted && !awarded {
            showHud(icon: "checkmark.circle.fill", message: "规约步预测正确", tone: .jade)
        }
    }

    public func markPlaygroundSolved(_ id: String, xp: Int = 25) {
        let inserted = solvedPlaygroundPuzzleIds.insert(id).inserted
        let awarded = awardXP(
            xp,
            reason: "交互工坊挑战达成",
            awardKey: "playground::\(id)",
            showHudToast: true
        )
        if inserted && !awarded {
            showHud(icon: "checkmark.seal.fill", message: "交互工坊挑战达成", tone: .jade)
        }
    }

    @discardableResult
    public func awardXP(
        _ points: Int,
        reason: String,
        awardKey: String? = nil,
        showHudToast: Bool = true
    ) -> Bool {
        let delta = max(0, points)
        guard delta > 0 else { return false }

        if let awardKey, !awardKey.isEmpty {
            if awardedXPKeys.contains(awardKey) {
                return false
            }
            awardedXPKeys.insert(awardKey)
            scheduleSaveJSON(Array(awardedXPKeys).sorted(), forKey: StorageKey.awardedXPKeys)
        }

        let previousBucket = learningXP / 150
        learningXP += delta
        defaults.set(learningXP, forKey: StorageKey.learningXP)

        // Earn a forgiving Streak Freeze charge every 150 XP (capped at 2 charges)
        let nextBucket = learningXP / 150
        if nextBucket > previousBucket && streakFreezeCharges < 2 {
            streakFreezeCharges = min(2, streakFreezeCharges + 1)
            defaults.set(streakFreezeCharges, forKey: StorageKey.streakFreezeCharges)
        }

        updateDailyStreakForToday()

        if showHudToast {
            showHud(
                icon: "sparkles",
                message: reason,
                badge: "+\(delta) XP",
                tone: .jade
            )
        }
        return true
    }

    private func updateDailyStreakForToday(now: Date = Date()) {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        let todayStamp = Self.dayStampString(for: todayStart, calendar: calendar)

        if lastActiveDayStamp == todayStamp {
            if dailyStreakDays == 0 {
                dailyStreakDays = 1
                defaults.set(dailyStreakDays, forKey: StorageKey.dailyStreakDays)
            }
            return
        }

        if let previousStamp = lastActiveDayStamp,
           let previousDate = Self.parseDayStamp(previousStamp, calendar: calendar) {
            let dayDelta = calendar.dateComponents([.day], from: previousDate, to: todayStart).day ?? 0
            if dayDelta == 1 {
                dailyStreakDays = max(1, dailyStreakDays + 1)
            } else if dayDelta == 2 && streakFreezeCharges > 0 {
                // Forgiving Brilliant-style streak freeze preserves momentum across a 1-day gap
                streakFreezeCharges -= 1
                defaults.set(streakFreezeCharges, forKey: StorageKey.streakFreezeCharges)
                dailyStreakDays = max(1, dailyStreakDays + 1)
            } else if dayDelta > 1 {
                dailyStreakDays = 1
            } else {
                dailyStreakDays = max(1, dailyStreakDays)
            }
        } else {
            dailyStreakDays = max(1, dailyStreakDays)
        }

        lastActiveDayStamp = todayStamp
        defaults.set(dailyStreakDays, forKey: StorageKey.dailyStreakDays)
        defaults.set(todayStamp, forKey: StorageKey.lastActiveDayStamp)
    }

    private static func dayStampString(for date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    private static func parseDayStamp(_ stamp: String, calendar: Calendar) -> Date? {
        let parts = stamp.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]) else {
            return nil
        }
        return calendar.date(from: DateComponents(year: y, month: m, day: d))
    }

    public func saveChapterNote(_ note: String, for chapterId: Int) {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            chapterNotes.removeValue(forKey: chapterId)
        } else {
            chapterNotes[chapterId] = note
        }
    }

    public func setFlashcardMastery(_ level: Int, for cardId: String) {
        let clamped = min(max(level, 0), 3)
        flashcardMastery[cardId] = clamped
        if clamped == 3 && masteredFlashcardCount > 0 && masteredFlashcardCount % 6 == 0 {
            triggerCelebration("已掌握 \(masteredFlashcardCount) 张核心概念卡片")
        }
    }

    /// Selects one of the 4 curated matte flashcard presets with tactile haptic and a subtle Raycast HUD toast.
    public func selectFlashcardPreset(_ preset: FlashcardSurfacePreset) {
        guard flashcardPreset != preset else { return }
        flashcardPreset = preset
        StudioHaptics.selection()
        showHud(
            icon: preset.iconName,
            message: "卡片主题：\(preset.displayName)",
            tone: .accent,
            durationSeconds: 1.35
        )
    }

    public func recordQuizAnswer(_ optionIndex: Int, for questionId: String, isCorrect: Bool? = nil) {
        quizAnswers[questionId] = optionIndex
        if isCorrect == true {
            triggerCelebration("回答正确，类型与语义验证通过")
        }
    }

    // MARK: - Raycast Floating HUD Toast Trigger (1.6s Tactile Auto-Dismiss)

    public func showHud(
        icon: String,
        message: String,
        badge: String? = nil,
        tone: StudioHudTone = .neutral,
        durationSeconds: Double = 1.6
    ) {
        hudDismissTask?.cancel()
        let toast = StudioHudToast(icon: icon, message: message, badge: badge, tone: tone)
        activeHudToast = toast
        let toastId = toast.id
        let safeDuration = durationSeconds.isFinite ? min(max(durationSeconds, 0.5), 60.0) : 1.6
        let sleepNanos = UInt64(safeDuration * 1_000_000_000)
        hudDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: sleepNanos)
            guard !Task.isCancelled else { return }
            if self?.activeHudToast?.id == toastId {
                self?.activeHudToast = nil
            }
        }
    }

    public func dismissHud() {
        hudDismissTask?.cancel()
        activeHudToast = nil
    }

    // MARK: - Celebration Trigger

    public func triggerCelebration(_ message: String) {
        celebrationDismissTask?.cancel()
        celebrationMessage = message
        celebrationDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.celebrationMessage = nil
        }
    }

    public func dismissCelebration() {
        celebrationDismissTask?.cancel()
        celebrationMessage = nil
    }

    // MARK: - Debounced Async Persistence

    private func scheduleSaveString(
        _ value: String,
        forKey key: String,
        debounceMs: UInt64 = 160
    ) {
        pendingSaveTasks[key]?.cancel()
        let userDefaults = defaults
        pendingSaveTasks[key] = Task(priority: .utility) {
            if debounceMs > 0 {
                try? await Task.sleep(nanoseconds: debounceMs * 1_000_000)
            }
            guard !Task.isCancelled else { return }
            userDefaults.set(value, forKey: key)
        }
    }

    private func scheduleSaveJSON<T: Encodable & Sendable>(
        _ value: T,
        forKey key: String,
        debounceMs: UInt64 = 180
    ) {
        pendingSaveTasks[key]?.cancel()
        let userDefaults = defaults
        pendingSaveTasks[key] = Task(priority: .utility) {
            if debounceMs > 0 {
                try? await Task.sleep(nanoseconds: debounceMs * 1_000_000)
            }
            guard !Task.isCancelled else { return }
            let encoded = await Task.detached(priority: .utility) {
                try? JSONEncoder().encode(value)
            }.value
            guard !Task.isCancelled, let encoded else { return }
            userDefaults.set(encoded, forKey: key)
        }
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, from defaults: UserDefaults, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private struct LegacyFlashcardStylePayload: Decodable {
        let preset: String?
    }

    private static func loadLegacyFlashcardPreset(from defaults: UserDefaults, forKey key: String) -> FlashcardSurfacePreset? {
        if let raw = defaults.string(forKey: key) {
            return FlashcardSurfacePreset.fromStored(raw)
        }
        guard let data = defaults.data(forKey: key) else { return nil }
        if let payload = try? JSONDecoder().decode(LegacyFlashcardStylePayload.self, from: data),
           let rawPreset = payload.preset {
            return FlashcardSurfacePreset.fromStored(rawPreset)
        }
        if let rawString = try? JSONDecoder().decode(String.self, from: data) {
            return FlashcardSurfacePreset.fromStored(rawString)
        }
        return nil
    }
}
