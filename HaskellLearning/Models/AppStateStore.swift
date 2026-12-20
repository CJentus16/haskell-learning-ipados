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
        case .reader: return "18 章交互式纯函数式精读专著"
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

    public var shortcutDigit: KeyEquivalent {
        switch self {
        case .reader: return "1"
        case .reduction: return "2"
        case .typeclass: return "3"
        case .hackage: return "4"
        case .patterns: return "5"
        case .flashcards: return "6"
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

// MARK: - App State Store

@MainActor
@Observable
public final class AppStateStore {
    // MARK: Persistence Keys
    private enum StorageKey {
        static let readerAppearance = "haskell.readerAppearance"
        static let readerFontScale = "haskell.readerFontScale"
        static let readerUseSerif = "haskell.readerUseSerif"
        static let readerComfortableWidth = "haskell.readerComfortableWidth"
        static let legacyReaderTheme = "haskell.readerTheme"
        static let completedChapters = "haskell.completedChapterIds"
        static let chapterNotes = "haskell.chapterNotes"
        static let bookmarkedChapters = "haskell.bookmarkedChapterIds"
        static let flashcardMastery = "haskell.flashcardMastery"
        static let quizAnswers = "haskell.quizAnswers"
        static let activeChapterId = "haskell.activeChapterId"
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var celebrationDismissTask: Task<Void, Never>?
    @ObservationIgnored private var pendingSaveTasks: [String: Task<Void, Never>] = [:]

    // MARK: Root Navigation & Workspace State
    public var activeMode: AppMode = .reader
    public var initialHideSidebar: Bool = false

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

    // MARK: Reduction State
    public var selectedReductionId: String? = "lazy-sharing"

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
    public var readerAppearance: ReaderAppearance = .system {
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

    public var readerUseSerif: Bool = true {
        didSet {
            if oldValue != readerUseSerif {
                defaults.set(readerUseSerif, forKey: StorageKey.readerUseSerif)
            }
        }
    }

    /// `true` = 专注栏宽 (680pt), `false` = 舒展栏宽 (780pt).
    public var readerComfortableWidth: Bool = true {
        didSet {
            if oldValue != readerComfortableWidth {
                defaults.set(readerComfortableWidth, forKey: StorageKey.readerComfortableWidth)
            }
        }
    }

    public var readerColumnMaxWidth: CGFloat {
        readerComfortableWidth ? EditorialMetrics.proseFocusedWidth : EditorialMetrics.proseSpaciousWidth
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

    // MARK: Celebration Toast State
    public var celebrationMessage: String? = nil

    // MARK: Initialization

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let rawAppearance = defaults.string(forKey: StorageKey.readerAppearance),
           let savedAppearance = ReaderAppearance(rawValue: rawAppearance) {
            self.readerAppearance = savedAppearance
        } else if let legacy = defaults.string(forKey: StorageKey.legacyReaderTheme) {
            self.readerAppearance = (legacy == "ink") ? .dark : .light
        }

        if let rawScale = defaults.string(forKey: StorageKey.readerFontScale),
           let savedScale = ReaderFontScale(rawValue: rawScale) {
            self.readerFontScale = savedScale
        }

        if defaults.object(forKey: StorageKey.readerUseSerif) != nil {
            self.readerUseSerif = defaults.bool(forKey: StorageKey.readerUseSerif)
        }

        if defaults.object(forKey: StorageKey.readerComfortableWidth) != nil {
            self.readerComfortableWidth = defaults.bool(forKey: StorageKey.readerComfortableWidth)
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
    }

    // MARK: - Deep-Link Navigation Helpers

    public func jumpToReduction(_ id: String) {
        selectedReductionId = id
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
        activeMode = .reader
    }

    public func jumpToPattern(_ id: String) {
        selectedPatternId = id
        activeMode = .patterns
    }

    public func jumpToFlashcards(chapterId: Int? = nil) {
        selectedFlashcardDeckChapterId = chapterId
        activeMode = .flashcards
    }

    // MARK: - Study Progress Helpers

    public func toggleChapterCompleted(_ chapterId: Int, chapterTitle: String? = nil) {
        if completedChapterIds.contains(chapterId) {
            completedChapterIds.remove(chapterId)
        } else {
            completedChapterIds.insert(chapterId)
            let label = chapterTitle.map { "已完成第 \(String(format: "%02d", chapterId)) 章 · \($0)" }
                ?? "已完成第 \(String(format: "%02d", chapterId)) 章精读"
            triggerCelebration(label)
        }
    }

    public func toggleChapterBookmarked(_ chapterId: Int) {
        if bookmarkedChapterIds.contains(chapterId) {
            bookmarkedChapterIds.remove(chapterId)
        } else {
            bookmarkedChapterIds.insert(chapterId)
        }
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

    public func recordQuizAnswer(_ optionIndex: Int, for questionId: String, isCorrect: Bool? = nil) {
        quizAnswers[questionId] = optionIndex
        if isCorrect == true {
            triggerCelebration("回答正确，类型与语义验证通过")
        }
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

    // MARK: - Debounced Async JSON Persistence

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
}
