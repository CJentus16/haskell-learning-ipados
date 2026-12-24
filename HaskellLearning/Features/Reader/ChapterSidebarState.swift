import Foundation
import SwiftUI
import UIKit

// MARK: - Chapter Sidebar Filter

enum ChapterFilterKind: String, CaseIterable, Identifiable, Hashable {
    case all
    case bookmarked
    case unread

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全部"
        case .bookmarked: return "已收藏"
        case .unread: return "未读"
        }
    }
}

// MARK: - Precomputed Lightweight Sidebar Models (Zero `Chapter` Structs or Markdown Parsing in `body`)

struct ChapterSidebarIndexKey: Equatable, Hashable, Sendable {
    let chapterCount: Int
    let fontScale: ReaderFontScale
    let isHighContrast: Bool
}

struct PreparedSidebarSectionMeta: Identifiable, Equatable, Sendable {
    let id: String
    let chapterId: Int
    let index: Int
    let indexText: String
    let cleanTitle: String
    let hasInlineMarkdown: Bool
    let attributedTitle: AttributedString
    let accessibilityLabel: String
    let indexKey: ChapterSidebarIndexKey

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.chapterId == rhs.chapterId && lhs.indexKey == rhs.indexKey
    }
}

struct PreparedSidebarChapterMeta: Identifiable, Equatable, Sendable {
    let id: Int
    let numberText: String
    let title: String
    let subtitle: String
    let readingMinutes: Int
    let readingTimeText: String
    let sectionCount: Int
    let difficulty: String
    let stageTitle: String
    let searchHaystack: String
    let accessibilitySummary: String
    let sections: [PreparedSidebarSectionMeta]
    let indexKey: ChapterSidebarIndexKey

    var hasSections: Bool {
        !sections.isEmpty
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.indexKey == rhs.indexKey
    }
}

struct PreparedSidebarStageGroup: Identifiable, Equatable, Sendable {
    let id: String
    let stageLabel: String
    let countText: String
    let chapters: [PreparedSidebarChapterMeta]
}

/// Thread-safe static sidebar index cache keyed by `(chapterCount, fontScale, isHighContrast)`.
/// Off-main-thread prewarm populates the other 2 `ReaderFontScale` buckets after launch settle
/// so toggling `A-` / `标准` / `A+` is a 0ms main-thread cache hit.
enum ChapterSidebarPreparedIndexCache {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var groupsByKey: [ChapterSidebarIndexKey: [PreparedSidebarStageGroup]] = [:]
    }

    private static let cache = CacheBox()

    static func groups(
        from stageGroups: [ChapterStageGroup],
        chapterCount: Int,
        fontScale: ReaderFontScale,
        isHighContrast: Bool
    ) -> [PreparedSidebarStageGroup] {
        guard !stageGroups.isEmpty else { return [] }

        let key = ChapterSidebarIndexKey(
            chapterCount: chapterCount,
            fontScale: fontScale,
            isHighContrast: isHighContrast
        )
        cache.lock.lock()
        if let cached = cache.groupsByKey[key] {
            cache.lock.unlock()
            return cached
        }
        cache.lock.unlock()

        let builtGroups = buildGroups(
            from: stageGroups,
            indexKey: key
        )

        cache.lock.lock()
        if cache.groupsByKey.count >= 8 {
            cache.groupsByKey.removeAll(keepingCapacity: true)
        }
        cache.groupsByKey[key] = builtGroups
        cache.lock.unlock()
        return builtGroups
    }

    /// Calmly builds the remaining `ReaderFontScale` sidebar indices on a background `.utility` core.
    static func prewarmOtherScales(
        stageGroups: [ChapterStageGroup],
        chapterCount: Int,
        activeFontScale: ReaderFontScale,
        isHighContrast: Bool
    ) {
        guard !stageGroups.isEmpty else { return }
        for scale in ReaderFontScale.allCases where scale != activeFontScale {
            let key = ChapterSidebarIndexKey(
                chapterCount: chapterCount,
                fontScale: scale,
                isHighContrast: isHighContrast
            )
            cache.lock.lock()
            let alreadyWarm = cache.groupsByKey[key] != nil
            cache.lock.unlock()
            if alreadyWarm { continue }

            let built = buildGroups(
                from: stageGroups,
                indexKey: key
            )
            cache.lock.lock()
            if cache.groupsByKey.count >= 8 {
                cache.groupsByKey.removeAll(keepingCapacity: true)
            }
            cache.groupsByKey[key] = built
            cache.lock.unlock()
        }
    }

    private static func shortStageTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: "·") {
            let suffix = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !suffix.isEmpty {
                return suffix
            }
        }
        return trimmed
    }

    private static func buildGroups(
        from stageGroups: [ChapterStageGroup],
        indexKey: ChapterSidebarIndexKey
    ) -> [PreparedSidebarStageGroup] {
        let codePointSize = indexKey.fontScale.scaledCodePoints(11.5)
        var builtGroups: [PreparedSidebarStageGroup] = []
        builtGroups.reserveCapacity(stageGroups.count)

        for group in stageGroups {
            var chaptersMeta: [PreparedSidebarChapterMeta] = []
            chaptersMeta.reserveCapacity(group.chapters.count)

            for chapter in group.chapters {
                let preparedSections = buildPreparedSections(
                    for: chapter,
                    codePointSize: codePointSize,
                    indexKey: indexKey
                )
                let readingTimeText = "\(chapter.readingMinutes) 分钟"
                let sectionCount = preparedSections.count
                let subtitle = "\(readingTimeText) · \(sectionCount) 节"
                let sectionHeadings = chapter.sections.map(\.heading).joined(separator: " ")
                let haystack = [
                    chapter.title,
                    chapter.subtitle,
                    chapter.lyahTitle,
                    chapter.partNumber,
                    chapter.formattedNumber,
                    chapter.stageLabel,
                    sectionHeadings
                ].joined(separator: " ").lowercased()

                let summary = "第 \(chapter.id) 章，\(chapter.title)，\(chapter.difficulty)，预计阅读 \(chapter.readingMinutes) 分钟，共 \(sectionCount) 节"

                chaptersMeta.append(
                    PreparedSidebarChapterMeta(
                        id: chapter.id,
                        numberText: chapter.formattedNumber,
                        title: chapter.title,
                        subtitle: subtitle,
                        readingMinutes: chapter.readingMinutes,
                        readingTimeText: readingTimeText,
                        sectionCount: sectionCount,
                        difficulty: chapter.difficulty,
                        stageTitle: chapter.stageLabel,
                        searchHaystack: haystack,
                        accessibilitySummary: summary,
                        sections: preparedSections,
                        indexKey: indexKey
                    )
                )
            }

            builtGroups.append(
                PreparedSidebarStageGroup(
                    id: group.stage,
                    stageLabel: shortStageTitle(group.stageLabel),
                    countText: "\(chaptersMeta.count) 章",
                    chapters: chaptersMeta
                )
            )
        }
        return builtGroups
    }

    private static func buildPreparedSections(
        for chapter: Chapter,
        codePointSize: CGFloat,
        indexKey: ChapterSidebarIndexKey
    ) -> [PreparedSidebarSectionMeta] {
        chapter.sections.enumerated().map { idx, section in
            let cleaned = cleanedSectionOutlineTitle(section.heading)
            let hasInline = cleaned.contains("`") || cleaned.contains("**")
            let attributed = hasInline
                ? EditorialInlineMarkdown.attributedString(
                    cleaned,
                    isHighContrast: indexKey.isHighContrast,
                    codePointSize: codePointSize,
                    showCodeBackground: false
                )
                : AttributedString(cleaned)
            return PreparedSidebarSectionMeta(
                id: section.id,
                chapterId: chapter.id,
                index: idx,
                indexText: String(format: "%02d", idx + 1),
                cleanTitle: cleaned,
                hasInlineMarkdown: hasInline,
                attributedTitle: attributed,
                accessibilityLabel: "第 \(idx + 1) 节：\(cleaned)",
                indexKey: indexKey
            )
        }
    }

    /// Strips redundant leading Chinese numeral prefixes (e.g. "一、", "二、") beside our `01`..`06` index badge.
    private static func cleanedSectionOutlineTitle(_ heading: String) -> String {
        let trimmed = heading.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["一、", "二、", "三、", "四、", "五、", "六、", "七、", "八、", "九、", "十、"]
        for prefix in prefixes where trimmed.hasPrefix(prefix) {
            return String(trimmed.dropFirst(prefix.count))
        }
        return trimmed
    }
}

// MARK: - Per-Row Isolated `@Observable` State (Wave 22/23 Proven Pattern)

/// Narrowly-scoped per-chapter observable state so tapping Chapter B while Chapter A is active
/// invalidates ONLY those 2 chapters (18 of 20 chapter rows execute ZERO `body` evaluations).
@MainActor
@Observable
final class ChapterRowState {
    var isSelected: Bool
    var isExpanded: Bool
    var selectPulseTrigger: Int = 0

    init(isSelected: Bool = false, isExpanded: Bool = false) {
        self.isSelected = isSelected
        self.isExpanded = isExpanded
    }
}

/// Narrowly-scoped per-chapter completion/bookmark leaf state so toggling status updates ONLY
/// the affected chapter's leading badge & trailing icons without touching titles or section rows.
@MainActor
@Observable
final class ChapterStatusState {
    var isCompleted: Bool
    var isBookmarked: Bool

    init(isCompleted: Bool = false, isBookmarked: Bool = false) {
        self.isCompleted = isCompleted
        self.isBookmarked = isBookmarked
    }
}

/// Narrowly-scoped per-section observable state so tapping or scrolling between sections updates
/// ONLY the 2 transitioning section rows (never the chapter rows or sidebar root).
@MainActor
@Observable
final class SectionRowState {
    var isActive: Bool

    init(isActive: Bool = false) {
        self.isActive = isActive
    }
}

/// Isolated sidebar selection coordinator & two-phase tap choreography engine.
/// All lookup dictionaries are `@ObservationIgnored` so `ChapterSidebarView.body` NEVER registers
/// a broad dependency on active chapter, expansion, or section changes.
@MainActor
@Observable
final class ChapterSidebarSelectionStore {
    static let accordionSpring: Animation = .easeOut(duration: 0.14)

    @ObservationIgnored private var chapterStates: [Int: ChapterRowState] = [:]
    @ObservationIgnored private var statusStates: [Int: ChapterStatusState] = [:]
    @ObservationIgnored private var sectionStates: [String: SectionRowState] = [:]

    @ObservationIgnored private(set) var currentChapterId: Int = 1
    @ObservationIgnored private var expandedChapterId: Int? = 1
    @ObservationIgnored private var chapterHasSectionsById: [Int: Bool] = [:]

    @ObservationIgnored private var activeSectionIdByChapter: [Int: String] = [:]
    @ObservationIgnored private var syncedStoreLastReadByChapter: [Int: String] = [:]
    @ObservationIgnored private var syncedCompletedIds: Set<Int> = []
    @ObservationIgnored private var syncedBookmarkedIds: Set<Int> = []
    @ObservationIgnored private var didInitialSync: Bool = false

    @ObservationIgnored private var pendingExternalSyncToken: UInt64 = 0
    @ObservationIgnored private var pendingExternalSyncWorkItem: DispatchWorkItem? = nil
    @ObservationIgnored private var chapterOrderIndexById: [Int: Int] = [:]
    @ObservationIgnored private var totalIndexedChapters: Int = 20

    @ObservationIgnored let scrollHelper = SidebarScrollAnchorHelper()
    @ObservationIgnored lazy var actionRouter = ChapterSidebarActionRouter(selectionStore: self)

    // Imperative O(1) UIKit sidebar callbacks (ZERO SwiftUI body re-evaluations on tap/status/section updates)
    @ObservationIgnored var onSelectionOrExpansionChanged: (
        (_ changedChapterIds: Set<Int>, _ expansionChanged: Bool, _ animated: Bool, _ pulseChapterId: Int?) -> Void
    )?
    @ObservationIgnored var onStatusesChanged: ((_ changedChapterIds: Set<Int>) -> Void)?
    @ObservationIgnored var onActiveSectionChanged: ((_ chapterId: Int, _ oldSectionId: String?, _ newSectionId: String?) -> Void)?
    @ObservationIgnored var onScrollToChapterRequested: ((_ chapterId: Int) -> Void)?

    var currentExpandedChapterId: Int? { expandedChapterId }

    func isChapterCompleted(_ chapterId: Int) -> Bool {
        syncedCompletedIds.contains(chapterId)
    }

    func isChapterBookmarked(_ chapterId: Int) -> Bool {
        syncedBookmarkedIds.contains(chapterId)
    }

    func activeSectionId(for chapterId: Int) -> String? {
        activeSectionIdByChapter[chapterId]
    }

    func updateChapterOrderIndex(from groups: [PreparedSidebarStageGroup]) {
        var total = 0
        for group in groups {
            total += group.chapters.count
        }
        guard total > 0, chapterOrderIndexById.count != total else { return }
        var map: [Int: Int] = [:]
        map.reserveCapacity(total)
        var idx = 0
        for group in groups {
            for chapter in group.chapters {
                map[chapter.id] = idx
                idx += 1
            }
        }
        chapterOrderIndexById = map
        totalIndexedChapters = total
    }

    func chapterState(for chapterId: Int, hasSections: Bool) -> ChapterRowState {
        chapterHasSectionsById[chapterId] = hasSections
        if let existing = chapterStates[chapterId] {
            return existing
        }
        let isSelected = (chapterId == currentChapterId)
        let isExpanded = isSelected && hasSections && (expandedChapterId == chapterId)
        let created = ChapterRowState(isSelected: isSelected, isExpanded: isExpanded)
        chapterStates[chapterId] = created
        return created
    }

    func statusState(for chapterId: Int) -> ChapterStatusState {
        if let existing = statusStates[chapterId] {
            return existing
        }
        let created = ChapterStatusState(
            isCompleted: syncedCompletedIds.contains(chapterId),
            isBookmarked: syncedBookmarkedIds.contains(chapterId)
        )
        statusStates[chapterId] = created
        return created
    }

    func sectionState(chapterId: Int, sectionId: String) -> SectionRowState {
        let key = sectionKey(chapterId: chapterId, sectionId: sectionId)
        if let existing = sectionStates[key] {
            return existing
        }
        let isActive = (activeSectionIdByChapter[chapterId] == sectionId)
        let created = SectionRowState(isActive: isActive)
        sectionStates[key] = created
        return created
    }

    // MARK: Frame 0 Synchronous Chapter Tap & Instant Store Commit (Zero DispatchQueue.main.async Hop)

    func handleChapterTap(
        chapterId: Int,
        hasSections: Bool,
        store: AppStateStore?,
        reduceMotion: Bool
    ) {
        chapterHasSectionsById[chapterId] = hasSections
        cancelPendingExternalSync()

        if chapterId == currentChapterId {
            toggleExpanded(for: chapterId, hasSections: hasSections, reduceMotion: reduceMotion)
            return
        }

        StudioHaptics.selection()

        let previousChapterId = currentChapterId
        let previousExpandedId = expandedChapterId
        currentChapterId = chapterId
        expandedChapterId = hasSections ? chapterId : nil

        // Frame 0 (synchronous, < 1ms): flip ONLY the 2 affected leaf `ChapterRowState` boxes
        // AND commit `store.activeChapterId` atomically inside a non-animated transaction so
        // warm chapter switches begin rendering on Frame 0 with zero extra runloop hops.
        var instantTx = Transaction()
        instantTx.disablesAnimations = true
        withTransaction(instantTx) {
            if let prevBox = chapterStates[previousChapterId] {
                if prevBox.isSelected { prevBox.isSelected = false }
                if prevBox.isExpanded { prevBox.isExpanded = false }
            }
            if let prevExpanded = previousExpandedId,
               prevExpanded != previousChapterId,
               let prevExpBox = chapterStates[prevExpanded],
               prevExpBox.isExpanded {
                prevExpBox.isExpanded = false
            }

            let targetBox = chapterState(for: chapterId, hasSections: hasSections)
            if !targetBox.isSelected { targetBox.isSelected = true }
            if targetBox.isExpanded != hasSections { targetBox.isExpanded = hasSections }
            if !reduceMotion {
                targetBox.selectPulseTrigger &+= 1
            }

            if let store {
                if store.activeChapterId != chapterId {
                    store.activeChapterId = chapterId
                }
                if store.activeMode != .reader {
                    store.activeMode = .reader
                }
            }
        }

        var changedIds: Set<Int> = [previousChapterId, chapterId]
        if let previousExpandedId { changedIds.insert(previousExpandedId) }
        onSelectionOrExpansionChanged?(
            changedIds,
            previousExpandedId != expandedChapterId,
            false,
            reduceMotion ? nil : chapterId
        )
    }

    func toggleExpanded(for chapterId: Int, hasSections: Bool, reduceMotion: Bool) {
        guard hasSections else { return }
        StudioHaptics.selection()

        let previousExpanded = expandedChapterId
        let nextExpanded = (expandedChapterId != chapterId)
        expandedChapterId = nextExpanded ? chapterId : nil

        let box = chapterState(for: chapterId, hasSections: hasSections)
        if reduceMotion {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                box.isExpanded = nextExpanded
            }
        } else {
            withAnimation(Self.accordionSpring) {
                box.isExpanded = nextExpanded
            }
        }

        var changedIds: Set<Int> = [chapterId]
        if let previousExpanded { changedIds.insert(previousExpanded) }
        onSelectionOrExpansionChanged?(changedIds, true, !reduceMotion, nil)
    }

    // MARK: Frame 0 Instant Section Tap

    func handleSectionTap(
        chapterId: Int,
        sectionId: String,
        store: AppStateStore?,
        reduceMotion: Bool
    ) {
        StudioHaptics.selection()

        cancelPendingExternalSync()

        if currentChapterId != chapterId {
            applyChapterSelection(to: chapterId, expandIfPossible: true, reduceMotion: true)
        }

        setActiveSection(sectionId, for: chapterId, animated: !reduceMotion)

        guard let store else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if store.activeMode != .reader {
                store.activeMode = .reader
            }
            store.requestReaderScroll(chapterId: chapterId, anchorId: sectionId)
        }
    }

    // MARK: External Store Synchronization (Deep Links, Hackage/Typeclass Jumps, Scroll Persistence)

    func syncInitialStateIfNeeded(
        activeChapterId: Int,
        pendingRequest: ReaderScrollRequest?
    ) {
        guard !didInitialSync else { return }
        didInitialSync = true

        let targetChapterId = pendingRequest?.chapterId ?? activeChapterId
        if targetChapterId != currentChapterId {
            applyChapterSelection(to: targetChapterId, expandIfPossible: true, reduceMotion: true)
            scheduleExternalScrollIfNeeded(for: targetChapterId)
        } else {
            let canExpand = chapterHasSectionsById[targetChapterId] ?? true
            let didChangeExpansion = canExpand && (expandedChapterId != targetChapterId)
            if canExpand {
                expandedChapterId = targetChapterId
            }
            if let box = chapterStates[targetChapterId] {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    if !box.isSelected { box.isSelected = true }
                    if canExpand && !box.isExpanded {
                        box.isExpanded = true
                    }
                }
            }
            if didChangeExpansion {
                onSelectionOrExpansionChanged?([targetChapterId], true, false, nil)
            }
        }

        if let pendingRequest {
            setActiveSection(pendingRequest.anchorId, for: pendingRequest.chapterId, animated: false)
        }
    }

    func syncExternalActiveChapter(_ newChapterId: Int) {
        guard newChapterId != currentChapterId else {
            cancelPendingExternalSync()
            return
        }

        // Defer sidebar accordion update & off-screen snap slightly until Reader's 110ms GPU
        // chapter-switch transition settles, coalescing rapid keyboard/external jumps cleanly.
        scheduleDeferredExternalSync(chapterId: newChapterId, sectionId: nil)
    }

    func syncExternalScrollRequest(_ request: ReaderScrollRequest) {
        if request.chapterId == currentChapterId && activeSectionIdByChapter[request.chapterId] == request.anchorId {
            return
        }
        scheduleDeferredExternalSync(chapterId: request.chapterId, sectionId: request.anchorId)
    }

    private func cancelPendingExternalSync() {
        pendingExternalSyncWorkItem?.cancel()
        pendingExternalSyncWorkItem = nil
        pendingExternalSyncToken &+= 1
    }

    private func scheduleDeferredExternalSync(chapterId: Int, sectionId: String?) {
        pendingExternalSyncWorkItem?.cancel()
        pendingExternalSyncToken &+= 1
        let token = pendingExternalSyncToken

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.pendingExternalSyncToken == token else { return }
            self.pendingExternalSyncWorkItem = nil

            let chapterChanged = (chapterId != self.currentChapterId)
            if chapterChanged {
                // Non-animated single-frame swap after Reader settles (zero spring frames / zero hitch).
                self.applyChapterSelection(to: chapterId, expandIfPossible: true, reduceMotion: true)
            }
            if let sectionId {
                self.setActiveSection(sectionId, for: chapterId, animated: false)
            }
            if chapterChanged {
                self.scheduleExternalScrollIfNeeded(for: chapterId)
            }
        }
        pendingExternalSyncWorkItem = work
        // 220ms settle debounce coalesces rapid external/keyboard switches cleanly after the 110ms Reader dissolve.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
    }

    private func scheduleExternalScrollIfNeeded(for chapterId: Int) {
        if let onScrollToChapterRequested {
            onScrollToChapterRequested(chapterId)
            return
        }
        let index = chapterOrderIndexById[chapterId] ?? max(0, chapterId - 1)
        scrollHelper.snapChapterIntoViewIfNeeded(
            chapterIndex: index,
            totalChapters: totalIndexedChapters
        )
    }

    func syncChapterStatuses(completedIds: Set<Int>, bookmarkedIds: Set<Int>) {
        let completedDelta = syncedCompletedIds.symmetricDifference(completedIds)
        let bookmarkedDelta = syncedBookmarkedIds.symmetricDifference(bookmarkedIds)
        guard !completedDelta.isEmpty || !bookmarkedDelta.isEmpty else { return }

        let affectedIds = completedDelta.union(bookmarkedDelta)
        syncedCompletedIds = completedIds
        syncedBookmarkedIds = bookmarkedIds

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            for chapterId in affectedIds {
                guard let statusBox = statusStates[chapterId] else { continue }
                let nextCompleted = completedIds.contains(chapterId)
                let nextBookmarked = bookmarkedIds.contains(chapterId)
                if statusBox.isCompleted != nextCompleted {
                    statusBox.isCompleted = nextCompleted
                }
                if statusBox.isBookmarked != nextBookmarked {
                    statusBox.isBookmarked = nextBookmarked
                }
            }
        }

        onStatusesChanged?(affectedIds)
    }

    func syncLastReadSections(_ newMap: [Int: String], isInitialSync: Bool = false) {
        guard newMap != syncedStoreLastReadByChapter else { return }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            for (chapterId, newSectionId) in newMap {
                if syncedStoreLastReadByChapter[chapterId] != newSectionId {
                    if isInitialSync && activeSectionIdByChapter[chapterId] != nil {
                        continue
                    }
                    setActiveSection(newSectionId, for: chapterId, animated: false)
                }
            }
            for chapterId in syncedStoreLastReadByChapter.keys where newMap[chapterId] == nil {
                setActiveSection(nil, for: chapterId, animated: false)
            }
        }

        syncedStoreLastReadByChapter = newMap
    }

    // MARK: Private Helpers

    private func applyChapterSelection(
        to chapterId: Int,
        expandIfPossible: Bool,
        reduceMotion: Bool
    ) {
        let previousChapterId = currentChapterId
        let previousExpandedId = expandedChapterId
        let hasSections = chapterHasSectionsById[chapterId] ?? true
        let shouldExpand = expandIfPossible && hasSections

        currentChapterId = chapterId
        expandedChapterId = shouldExpand ? chapterId : nil

        let mutate = { [self] in
            if let prevBox = chapterStates[previousChapterId] {
                if prevBox.isSelected { prevBox.isSelected = false }
                if prevBox.isExpanded { prevBox.isExpanded = false }
            }
            if let prevExpanded = previousExpandedId,
               prevExpanded != previousChapterId,
               let prevExpBox = chapterStates[prevExpanded],
               prevExpBox.isExpanded {
                prevExpBox.isExpanded = false
            }

            let targetBox = chapterState(for: chapterId, hasSections: hasSections)
            if !targetBox.isSelected { targetBox.isSelected = true }
            if targetBox.isExpanded != shouldExpand { targetBox.isExpanded = shouldExpand }
        }

        if reduceMotion {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx, mutate)
        } else {
            withAnimation(Self.accordionSpring, mutate)
        }

        var changedIds: Set<Int> = [previousChapterId, chapterId]
        if let previousExpandedId { changedIds.insert(previousExpandedId) }
        onSelectionOrExpansionChanged?(changedIds, previousExpandedId != expandedChapterId, !reduceMotion, nil)
    }

    private func setActiveSection(_ sectionId: String?, for chapterId: Int, animated: Bool) {
        let previousSectionId = activeSectionIdByChapter[chapterId]
        guard previousSectionId != sectionId else { return }

        activeSectionIdByChapter[chapterId] = sectionId

        let mutate = { [self] in
            if let previousSectionId,
               let oldBox = sectionStates[sectionKey(chapterId: chapterId, sectionId: previousSectionId)],
               oldBox.isActive {
                oldBox.isActive = false
            }
            if let sectionId {
                let newBox = sectionState(chapterId: chapterId, sectionId: sectionId)
                if !newBox.isActive {
                    newBox.isActive = true
                }
            }
        }

        if animated {
            withAnimation(.easeOut(duration: 0.14), mutate)
        } else {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx, mutate)
        }

        onActiveSectionChanged?(chapterId, previousSectionId, sectionId)
    }

    private func sectionKey(chapterId: Int, sectionId: String) -> String {
        "\(chapterId)::\(sectionId)"
    }
}

// MARK: - Reference-Stable Action Router (Zero Fresh Closures in `Equatable` Rows)

@MainActor
final class ChapterSidebarActionRouter {
    weak var store: AppStateStore?
    private unowned let selectionStore: ChapterSidebarSelectionStore
    var reduceMotion: Bool = false
    var openChapterWindow: ((Int) -> Void)?

    init(selectionStore: ChapterSidebarSelectionStore) {
        self.selectionStore = selectionStore
    }

    func bind(
        store: AppStateStore,
        reduceMotion: Bool,
        openChapterWindow: @escaping (Int) -> Void
    ) {
        self.store = store
        self.reduceMotion = reduceMotion
        self.openChapterWindow = openChapterWindow
    }

    func selectChapter(id: Int, hasSections: Bool) {
        selectionStore.handleChapterTap(
            chapterId: id,
            hasSections: hasSections,
            store: store,
            reduceMotion: reduceMotion
        )
    }

    func toggleExpand(chapterId: Int, hasSections: Bool) {
        selectionStore.toggleExpanded(
            for: chapterId,
            hasSections: hasSections,
            reduceMotion: reduceMotion
        )
    }

    func selectSection(chapterId: Int, sectionId: String) {
        selectionStore.handleSectionTap(
            chapterId: chapterId,
            sectionId: sectionId,
            store: store,
            reduceMotion: reduceMotion
        )
    }

    func toggleCompleted(chapterId: Int, title: String) {
        guard let store else { return }
        let willBeCompleted = !store.completedChapterIds.contains(chapterId)
        if willBeCompleted {
            StudioHaptics.success()
        } else {
            StudioHaptics.tap()
        }
        store.toggleChapterCompleted(chapterId, chapterTitle: title)
    }

    func toggleBookmarked(chapterId: Int, numberText: String) {
        guard let store else { return }
        StudioHaptics.tap()
        let nowBookmarked = store.toggleChapterBookmarked(chapterId)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已收藏第 \(numberText) 章",
            removedMessage: "已取消收藏第 \(numberText) 章"
        )
    }

    func openInNewWindow(chapterId: Int) {
        StudioHaptics.tap()
        openChapterWindow?(chapterId)
    }
}

// MARK: - Pre-Blended 100% Opaque Adaptive Sidebar Fills (Zero Transparency Layers During 120Hz Scroll)

enum SidebarOpaqueColors {
    private static func dynamicOpaque(light: UInt32, dark: UInt32) -> Color {
        let l = UIColor(
            red: CGFloat((light >> 16) & 0xFF) / 255.0,
            green: CGFloat((light >> 8) & 0xFF) / 255.0,
            blue: CGFloat(light & 0xFF) / 255.0,
            alpha: 1.0
        )
        let d = UIColor(
            red: CGFloat((dark >> 16) & 0xFF) / 255.0,
            green: CGFloat((dark >> 8) & 0xFF) / 255.0,
            blue: CGFloat(dark & 0xFF) / 255.0,
            alpha: 1.0
        )
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? d : l
        })
    }

    static let selectedRowStd = dynamicOpaque(light: 0xE2E4EB, dark: 0x1D2436)
    static let selectedRowHC = dynamicOpaque(light: 0xD5D8E5, dark: 0x2E3649)

    static let activeSectionStd = dynamicOpaque(light: 0xE6E7EC, dark: 0x1A1F2F)
    static let activeSectionHC = dynamicOpaque(light: 0xDDDEE7, dark: 0x272D3C)

    static let completedBadgeStd = dynamicOpaque(light: 0xE3E9E3, dark: 0x152727)
    static let completedBadgeHC = dynamicOpaque(light: 0xD5DED7, dark: 0x213A37)

    static let inactiveSectionRailStd = dynamicOpaque(light: 0xDFDEDB, dark: 0x23262C)
    static let inactiveSectionRailHC = dynamicOpaque(light: 0xBCBBB9, dark: 0x484B51)

    static func selectedRowFill(isHighContrast: Bool) -> Color {
        isHighContrast ? selectedRowHC : selectedRowStd
    }

    static func activeSectionFill(isHighContrast: Bool) -> Color {
        isHighContrast ? activeSectionHC : activeSectionStd
    }

    static func completedBadgeFill(isHighContrast: Bool) -> Color {
        isHighContrast ? completedBadgeHC : completedBadgeStd
    }

    static func inactiveSectionRail(isHighContrast: Bool) -> Color {
        isHighContrast ? inactiveSectionRailHC : inactiveSectionRailStd
    }

    // Direct 100% opaque `UIColor` tokens for pure-UIKit recycled sidebar cells
    private static func opaqueHex(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: 1.0
        )
    }

    private static let selectedRowLightStdUI = opaqueHex(0xE2E4EB)
    private static let selectedRowDarkStdUI = opaqueHex(0x1D2436)
    private static let selectedRowLightHCUI = opaqueHex(0xD5D8E5)
    private static let selectedRowDarkHCUI = opaqueHex(0x2E3649)

    private static let activeSectionLightStdUI = opaqueHex(0xE6E7EC)
    private static let activeSectionDarkStdUI = opaqueHex(0x1A1F2F)
    private static let activeSectionLightHCUI = opaqueHex(0xDDDEE7)
    private static let activeSectionDarkHCUI = opaqueHex(0x272D3C)

    private static let completedBadgeLightStdUI = opaqueHex(0xE3E9E3)
    private static let completedBadgeDarkStdUI = opaqueHex(0x152727)
    private static let completedBadgeLightHCUI = opaqueHex(0xD5DED7)
    private static let completedBadgeDarkHCUI = opaqueHex(0x213A37)

    private static let inactiveSectionRailLightStdUI = opaqueHex(0xDFDEDB)
    private static let inactiveSectionRailDarkStdUI = opaqueHex(0x23262C)
    private static let inactiveSectionRailLightHCUI = opaqueHex(0xBCBBB9)
    private static let inactiveSectionRailDarkHCUI = opaqueHex(0x484B51)

    static func selectedRowUIColor(isDark: Bool, isHighContrast: Bool) -> UIColor {
        switch (isDark, isHighContrast) {
        case (false, false): return selectedRowLightStdUI
        case (false, true): return selectedRowLightHCUI
        case (true, false): return selectedRowDarkStdUI
        case (true, true): return selectedRowDarkHCUI
        }
    }

    static func activeSectionUIColor(isDark: Bool, isHighContrast: Bool) -> UIColor {
        switch (isDark, isHighContrast) {
        case (false, false): return activeSectionLightStdUI
        case (false, true): return activeSectionLightHCUI
        case (true, false): return activeSectionDarkStdUI
        case (true, true): return activeSectionDarkHCUI
        }
    }

    static func completedBadgeUIColor(isDark: Bool, isHighContrast: Bool) -> UIColor {
        switch (isDark, isHighContrast) {
        case (false, false): return completedBadgeLightStdUI
        case (false, true): return completedBadgeLightHCUI
        case (true, false): return completedBadgeDarkStdUI
        case (true, true): return completedBadgeDarkHCUI
        }
    }

    static func inactiveSectionRailUIColor(isDark: Bool, isHighContrast: Bool) -> UIColor {
        switch (isDark, isHighContrast) {
        case (false, false): return inactiveSectionRailLightStdUI
        case (false, true): return inactiveSectionRailLightHCUI
        case (true, false): return inactiveSectionRailDarkStdUI
        case (true, true): return inactiveSectionRailDarkHCUI
        }
    }
}


/// Zero-KVO, zero-callback helper holding a weak reference to the sidebar's `UIScrollView`.
/// External chapter jumps snap off-screen chapters directly via `UIScrollView.setContentOffset(..., animated: false)`
/// in <0.1ms (ZERO `ScrollViewReader` layout pass and ZERO `UIScrollViewScrollAnimation` ticks).
@MainActor
final class SidebarScrollAnchorHelper {
    weak var scrollView: UIScrollView?
    private var pendingSnap: (chapterIndex: Int, totalChapters: Int)? = nil

    func snapChapterIntoViewIfNeeded(chapterIndex: Int, totalChapters: Int) {
        guard totalChapters > 0 else { return }
        guard let scrollView,
              scrollView.bounds.height > 120,
              scrollView.contentSize.height > 0 else {
            pendingSnap = (chapterIndex, totalChapters)
            return
        }
        pendingSnap = nil

        let viewportHeight = scrollView.bounds.height
        let contentHeight = scrollView.contentSize.height
        guard contentHeight > viewportHeight else { return }

        let topInset = scrollView.adjustedContentInset.top
        let bottomInset = scrollView.adjustedContentInset.bottom
        let minY = -topInset
        let maxY = max(minY, contentHeight - viewportHeight + bottomInset)

        let headerHeight: CGFloat = 8
        let usableHeight = max(contentHeight - headerHeight - 24, CGFloat(totalChapters) * 56)
        let estimatedCenterY = headerHeight + (CGFloat(chapterIndex) + 0.5) * (usableHeight / CGFloat(totalChapters))

        let visibleTop = scrollView.contentOffset.y + topInset + 36
        let visibleBottom = scrollView.contentOffset.y + viewportHeight - 64
        guard estimatedCenterY < visibleTop || estimatedCenterY > visibleBottom else {
            return
        }

        let targetY = min(max(estimatedCenterY - viewportHeight * 0.42, minY), maxY)
        guard abs(targetY - scrollView.contentOffset.y) > 4 else { return }
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: targetY), animated: false)
    }

    func flushPendingSnapIfReady() {
        guard let pending = pendingSnap else { return }
        snapChapterIntoViewIfNeeded(chapterIndex: pending.chapterIndex, totalChapters: pending.totalChapters)
    }
}

