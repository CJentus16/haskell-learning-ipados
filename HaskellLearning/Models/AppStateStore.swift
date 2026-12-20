import Foundation
import Observation
import SwiftUI

// MARK: - App Navigation Modes

public enum AppMode: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case reader
    case reduction
    case typeclass
    case h99
    case patterns
    case flashcards
    case sandbox
    case hackage

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .reader: return "精读"
        case .reduction: return "归约步进"
        case .typeclass: return "类型类图谱"
        case .h99: return "H-99 练习场"
        case .patterns: return "实战模式"
        case .flashcards: return "概念卡片"
        case .sandbox: return "GHCi 沙盒"
        case .hackage: return "Hackage 速查"
        }
    }

    public var shortTitle: String {
        switch self {
        case .reader: return "精读"
        case .reduction: return "归约"
        case .typeclass: return "图谱"
        case .h99: return "H-99"
        case .patterns: return "模式"
        case .flashcards: return "卡片"
        case .sandbox: return "GHCi"
        case .hackage: return "Hackage"
        }
    }

    public var subtitle: String {
        switch self {
        case .reader: return "LYAH 14 章交互式中文专著"
        case .reduction: return "Call-by-Need 等式规约与 Thunk 追踪"
        case .typeclass: return "代数层级图谱与 Typed Holes 推导"
        case .h99: return "99 道经典 Haskell 实战题库"
        case .patterns: return "生产级纯函数式架构与反模式对比"
        case .flashcards: return "间隔复习与核心类型签名记忆卡"
        case .sandbox: return "全功能离线 / 在线 GHCi 交互工作台"
        case .hackage: return "base 核心签名与 Hackage 包索引"
        }
    }

    public var systemImage: String {
        switch self {
        case .reader: return "book.closed"
        case .reduction: return "arrow.triangle.branch"
        case .typeclass: return "point.3.connected.trianglepath.dotted"
        case .h99: return "terminal"
        case .patterns: return "square.stack.3d.up"
        case .flashcards: return "rectangle.on.rectangle.angled"
        case .sandbox: return "chevron.left.forwardslash.chevron.right"
        case .hackage: return "books.vertical"
        }
    }

    public var shortcutDigit: KeyEquivalent {
        switch self {
        case .reader: return "1"
        case .reduction: return "2"
        case .typeclass: return "3"
        case .h99: return "4"
        case .patterns: return "5"
        case .flashcards: return "6"
        case .sandbox: return "7"
        case .hackage: return "8"
        }
    }
}

// MARK: - App State Store

@MainActor
@Observable
public final class AppStateStore {
    // MARK: Persistence Keys
    private enum StorageKey {
        static let readerTheme = "haskell.readerTheme"
        static let completedChapters = "haskell.completedChapterIds"
        static let solvedH99 = "haskell.solvedH99Ids"
        static let h99Drafts = "haskell.h99Drafts"
        static let chapterNotes = "haskell.chapterNotes"
        static let bookmarkedChapters = "haskell.bookmarkedChapterIds"
        static let flashcardMastery = "haskell.flashcardMastery"
        static let quizAnswers = "haskell.quizAnswers"
        static let ghciEnginePreference = "haskell.ghciEnginePreference"
        static let activeChapterId = "haskell.activeChapterId"
    }

    private let defaults: UserDefaults
    private var celebrationDismissTask: Task<Void, Never>?

    public let runtimeService: HaskellRuntimeService

    // MARK: Navigation & Workspace State
    public var activeMode: AppMode = .reader

    public var activeChapterId: Int = 1 {
        didSet {
            let clamped = min(max(activeChapterId, 1), 14)
            if activeChapterId != clamped {
                activeChapterId = clamped
                return
            }
            defaults.set(activeChapterId, forKey: StorageKey.activeChapterId)
        }
    }

    public var selectedReductionId: String? = "lazy-sharing"
    public var selectedTypeclassId: String? = "Monad"
    public var selectedH99Id: String? = "1"
    public var hackageSearchQuery: String = ""
    public var showGhciInspector: Bool = false
    public var showScratchpad: Bool = false

    // MARK: Reading Theme
    public var readerTheme: ReaderTheme = .paper {
        didSet {
            defaults.set(readerTheme.rawValue, forKey: StorageKey.readerTheme)
        }
    }

    // MARK: Persisted Study Progress
    public var completedChapterIds: Set<Int> = [] {
        didSet { saveJSON(Array(completedChapterIds).sorted(), forKey: StorageKey.completedChapters) }
    }

    public var solvedH99Ids: Set<String> = [] {
        didSet { saveJSON(Array(solvedH99Ids).sorted(), forKey: StorageKey.solvedH99) }
    }

    public var h99Drafts: [String: String] = [:] {
        didSet { saveJSON(h99Drafts, forKey: StorageKey.h99Drafts) }
    }

    public var chapterNotes: [Int: String] = [:] {
        didSet {
            let stringKeyed = Dictionary(uniqueKeysWithValues: chapterNotes.map { (String($0.key), $0.value) })
            saveJSON(stringKeyed, forKey: StorageKey.chapterNotes)
        }
    }

    public var bookmarkedChapterIds: Set<Int> = [] {
        didSet { saveJSON(Array(bookmarkedChapterIds).sorted(), forKey: StorageKey.bookmarkedChapters) }
    }

    /// Mastery level per flashcard ID: 0 = new, 1 = again, 2 = good, 3 = mastered.
    public var flashcardMastery: [String: Int] = [:] {
        didSet { saveJSON(flashcardMastery, forKey: StorageKey.flashcardMastery) }
    }

    /// Recorded chosen option index per quiz question ID.
    public var quizAnswers: [String: Int] = [:] {
        didSet { saveJSON(quizAnswers, forKey: StorageKey.quizAnswers) }
    }

    // MARK: GHCi Session State
    public var ghciDraftCode: String = "map (*2) [1..5]"
    public var ghciCommand: GhciCommand = .eval
    public var ghciHistory: [GhciHistoryEntry] = []

    public var ghciEnginePreference: GhciEnginePreference = .auto {
        didSet {
            defaults.set(ghciEnginePreference.rawValue, forKey: StorageKey.ghciEnginePreference)
        }
    }

    public var isEvaluatingGhci: Bool = false

    // MARK: Celebration Toast State
    public var celebrationMessage: String? = nil

    // MARK: Initialization

    public init(
        defaults: UserDefaults = .standard,
        runtimeService: HaskellRuntimeService = .shared
    ) {
        self.defaults = defaults
        self.runtimeService = runtimeService

        // Restore persisted preferences and study progress.
        if let rawTheme = defaults.string(forKey: StorageKey.readerTheme),
           let savedTheme = ReaderTheme(rawValue: rawTheme) {
            self.readerTheme = savedTheme
        }

        let savedChapter = defaults.integer(forKey: StorageKey.activeChapterId)
        if (1...14).contains(savedChapter) {
            self.activeChapterId = savedChapter
        }

        if let rawPref = defaults.string(forKey: StorageKey.ghciEnginePreference),
           let savedPref = GhciEnginePreference(rawValue: rawPref) {
            self.ghciEnginePreference = savedPref
        }

        if let completed: [Int] = Self.loadJSON([Int].self, from: defaults, forKey: StorageKey.completedChapters) {
            self.completedChapterIds = Set(completed)
        }
        if let solved: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.solvedH99) {
            self.solvedH99Ids = Set(solved)
        }
        if let drafts: [String: String] = Self.loadJSON([String: String].self, from: defaults, forKey: StorageKey.h99Drafts) {
            self.h99Drafts = drafts
        }
        if let rawNotes: [String: String] = Self.loadJSON([String: String].self, from: defaults, forKey: StorageKey.chapterNotes) {
            var restored: [Int: String] = [:]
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
        }
        if let answers: [String: Int] = Self.loadJSON([String: Int].self, from: defaults, forKey: StorageKey.quizAnswers) {
            self.quizAnswers = answers
        }
    }

    // MARK: - Deep-Link Navigation Helpers

    public func openInGhci(
        code: String,
        command: GhciCommand = .eval,
        autoRun: Bool = true
    ) {
        ghciDraftCode = code
        ghciCommand = command

        if activeMode != .sandbox {
            showGhciInspector = true
        }

        if autoRun {
            Task {
                await evaluateGhci(code: code, command: command)
            }
        }
    }

    public func jumpToReduction(_ id: String) {
        selectedReductionId = id
        activeMode = .reduction
    }

    public func jumpToTypeclass(_ id: String) {
        selectedTypeclassId = id
        activeMode = .typeclass
    }

    public func jumpToH99(_ id: String) {
        selectedH99Id = id
        activeMode = .h99
    }

    public func jumpToHackage(query: String) {
        hackageSearchQuery = query
        activeMode = .hackage
    }

    public func jumpToChapter(_ id: Int) {
        activeChapterId = min(max(id, 1), 14)
        activeMode = .reader
    }

    // MARK: - GHCi Execution Actions

    public func evaluateGhci(code: String? = nil, command: GhciCommand? = nil) async {
        let targetCode = (code ?? ghciDraftCode).trimmingCharacters(in: .whitespacesAndNewlines)
        let targetCommand = command ?? ghciCommand
        guard !targetCode.isEmpty else { return }

        isEvaluatingGhci = true
        defer { isEvaluatingGhci = false }

        let result = await runtimeService.evaluate(
            code: targetCode,
            command: targetCommand,
            preference: ghciEnginePreference
        )

        let entry = GhciHistoryEntry(
            command: targetCommand,
            input: targetCode,
            result: result
        )
        ghciHistory.append(entry)

        // Keep history lean for memory & scroll performance.
        if ghciHistory.count > 120 {
            ghciHistory.removeFirst(ghciHistory.count - 120)
        }
    }

    public func clearGhciHistory() {
        ghciHistory.removeAll()
    }

    public func resetGhciSession() {
        Task {
            await runtimeService.resetSession()
        }
        ghciHistory.removeAll()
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

    public func toggleH99Solved(_ problemId: String) {
        if solvedH99Ids.contains(problemId) {
            solvedH99Ids.remove(problemId)
        } else {
            solvedH99Ids.insert(problemId)
            triggerCelebration("已标记 H-99 #\(problemId) 完成")
        }
    }

    public func saveH99Draft(_ code: String, for problemId: String) {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            h99Drafts.removeValue(forKey: problemId)
        } else {
            h99Drafts[problemId] = code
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
        if clamped == 3 {
            let masteredCount = flashcardMastery.values.filter { $0 == 3 }.count
            if masteredCount > 0 && masteredCount % 6 == 0 {
                triggerCelebration("已掌握 \(masteredCount) 张核心概念卡片")
            }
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
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            self?.celebrationMessage = nil
        }
    }

    public func dismissCelebration() {
        celebrationDismissTask?.cancel()
        celebrationMessage = nil
    }

    // MARK: - Private JSON Persistence Helpers

    private func saveJSON<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, from defaults: UserDefaults, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
