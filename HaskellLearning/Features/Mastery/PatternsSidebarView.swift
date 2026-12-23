import Observation
import SwiftUI

// MARK: - Pre-Indexed Pattern Sidebar Models

private struct IndexedPatternEntry: Identifiable, Hashable {
    let pattern: FPPatternItem

    var id: String { pattern.id }
}

private struct PatternCategoryGroup: Identifiable, Hashable {
    let category: String
    let entries: [IndexedPatternEntry]

    var id: String { category }
}

// MARK: - Per-Row @Observable Selection Isolation (120fps O(1) Invalidation)

/// Narrowly-scoped per-row `@Observable` leaf box for Patterns sidebar rows.
/// Tapping row B while row A is selected mutates ONLY 2 leaf boxes, guaranteeing
/// O(1) SwiftUI invalidation and locked 120fps scrolling/selection.
@MainActor
@Observable
private final class PatternSidebarRowState {
    var isSelected: Bool
    /// Incremented strictly on live interactive selection (`false -> true`) so the unified
    /// pure-GPU `StudioSidebarSelectPulse` plays on tap without re-triggering on scroll cell reuse.
    var selectionPulseToken: Int = 0

    init(isSelected: Bool = false) {
        self.isSelected = isSelected
    }
}

/// Non-observable Patterns sidebar selection coordinator pushing O(1) deltas strictly to
/// affected `PatternSidebarRowState` leaf boxes (zero `PatternsSidebarView.body` invalidation on tap).
@MainActor
private final class PatternsSidebarSelectionStore {
    private var rowStates: [String: PatternSidebarRowState] = [:]
    private var selectedId: String?

    func isAlreadySelected(_ id: String?) -> Bool {
        guard selectedId == id else { return false }
        if let id, let box = rowStates[id], !box.isSelected {
            return false
        }
        return true
    }

    func rowState(id: String) -> PatternSidebarRowState {
        if let existing = rowStates[id] {
            return existing
        }
        let created = PatternSidebarRowState(isSelected: selectedId == id)
        rowStates[id] = created
        return created
    }

    func syncSelection(id: String?, emitPulse: Bool) {
        let prevId = selectedId
        if prevId == id {
            if let id, let box = rowStates[id], !box.isSelected {
                if !emitPulse {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        box.isSelected = true
                    }
                } else {
                    box.isSelected = true
                }
            }
            return
        }

        selectedId = id

        let applyDelta = {
            if let prevId, let prevBox = self.rowStates[prevId], prevBox.isSelected {
                prevBox.isSelected = false
            }
            if let id, let nextBox = self.rowStates[id] {
                if !nextBox.isSelected {
                    nextBox.isSelected = true
                }
                if emitPulse {
                    nextBox.selectionPulseToken &+= 1
                }
            }
        }

        if emitPulse {
            applyDelta()
        } else {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                applyDelta()
            }
        }
    }
}

/// Zero-layout bridge observing `AppStateStore.selectedPatternId` so `PatternsSidebarView.body`
/// and its virtualized `List` NEVER re-evaluate on row selection.
private struct PatternsSidebarSelectionBridge: View {
    @Environment(AppStateStore.self) private var store

    let selectionStore: PatternsSidebarSelectionStore
    let defaultPatternId: String?

    var body: some View {
        let resolvedId = store.selectedPatternId ?? defaultPatternId

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.syncSelection(id: resolvedId, emitPulse: false)
            }
            .onChange(of: resolvedId) { oldId, nextId in
                guard !selectionStore.isAlreadySelected(nextId) else { return }
                selectionStore.syncSelection(id: nextId, emitPulse: oldId != nil)
            }
    }
}

// MARK: - Patterns Sidebar View (Zero-Lag Pinned Header + Flat Virtualized List)

public struct PatternsSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectionStore = PatternsSidebarSelectionStore()
    @State private var searchText: String = ""
    @State private var selectedCategory: String = "ALL"
    @State private var filterSettleToken: UInt64 = 0
    @State private var indexedEntries: [IndexedPatternEntry] = []
    @State private var unfilteredGroups: [PatternCategoryGroup] = []
    @State private var searchHaystacksById: [String: String] = [:]
    @State private var groupedSections: [PatternCategoryGroup] = []
    @State private var lastAppliedFilterKey: String = ""
    @State private var lastAppliedSearchText: String = ""
    @State private var cachedCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部", count: 0)
    ]

    public init() {}

    private var allPatterns: [FPPatternItem] {
        repository.fpPatterns
    }

    private func buildCategoryOptions() -> [StudioSidebarFilterOption] {
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部", count: allPatterns.count)
        ]
        for category in repository.fpPatternCategories {
            options.append(StudioSidebarFilterOption(id: category, title: category))
        }
        return options
    }

    @discardableResult
    private func rebuildIndexIfNeeded() -> Bool {
        let patterns = allPatterns
        guard indexedEntries.count != patterns.count else { return false }

        var built: [IndexedPatternEntry] = []
        built.reserveCapacity(patterns.count)
        var order: [String] = []
        var buckets: [String: [IndexedPatternEntry]] = [:]

        for item in patterns {
            let entry = IndexedPatternEntry(pattern: item)
            built.append(entry)
            let cat = item.category
            if buckets[cat] == nil {
                order.append(cat)
                buckets[cat] = []
            }
            buckets[cat, default: []].append(entry)
        }

        let defaultGroups = order.map { cat in
            PatternCategoryGroup(category: cat, entries: buckets[cat] ?? [])
        }
        let options = buildCategoryOptions()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexedEntries = built
            unfilteredGroups = defaultGroups
            cachedCategoryOptions = options
            if !searchHaystacksById.isEmpty {
                searchHaystacksById.removeAll(keepingCapacity: true)
            }
        }
        return true
    }

    private var filterTaskKey: String {
        "\(selectedCategory)|\(searchText)|\(indexedEntries.count)"
    }

    public var body: some View {
        VStack(spacing: 0) {
            pinnedHeader
            HairlineDivider()
            patternList
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
        .background(
            PatternsSidebarSelectionBridge(
                selectionStore: selectionStore,
                defaultPatternId: allPatterns.first?.id
            )
        )
        .onAppear {
            let didRebuild = rebuildIndexIfNeeded()
            if didRebuild || lastAppliedFilterKey != filterTaskKey {
                rebuildGroups()
            }
            ensureInitialSelectionIfNeeded()
        }
        .onChange(of: allPatterns.count) { _, _ in
            if rebuildIndexIfNeeded() {
                rebuildGroups()
            }
            ensureInitialSelectionIfNeeded()
        }
        .task(id: allPatterns.count) {
            guard !allPatterns.isEmpty else { return }
            PreparedPatternPresentationCache.shared.prewarmAllIfNeeded(
                patterns: allPatterns,
                typeclassNodes: repository.typeclassGraph.nodes
            )
        }
        .task(id: filterTaskKey) {
            guard !indexedEntries.isEmpty, filterTaskKey != lastAppliedFilterKey else { return }
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let searchChanged = trimmed != lastAppliedSearchText
            if searchChanged && !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 130_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildGroups()
        }
    }

    // MARK: - Extracted Sidebar Sections & Selection Helpers

    private var pinnedHeader: some View {
        // Stationary top header pinned ABOVE `List` (zero `.searchable`, zero `.numericText()`, zero `matchedGeometryEffect`)
        VStack(alignment: .leading, spacing: 9) {
            PatternsSidebarSearchBar(text: $searchText)

            StudioLiquidFilterChipBar(
                items: cachedCategoryOptions,
                selection: selectedCategory,
                title: { $0.title },
                badgeCount: { $0.count },
                accessibilityId: { "patterns_category_\($0.id)" },
                onSelect: { option in
                    guard selectedCategory != option.id else { return }
                    selectedCategory = option.id
                    filterSettleToken &+= 1
                }
            )
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var patternList: some View {
        List {
            if groupedSections.isEmpty {
                Section {
                    StudioSidebarEmptyState(
                        systemImage: "square.stack.3d.up",
                        title: "无匹配模式",
                        message: "请尝试清空关键词或切换回“全部”分类。"
                    ) {
                        searchText = ""
                        selectedCategory = "ALL"
                        filterSettleToken &+= 1
                    }
                }
            } else {
                ForEach(groupedSections) { group in
                    if selectedCategory == "ALL" {
                        Section {
                            patternRows(for: group.entries)
                        } header: {
                            StudioSidebarSectionHeader(group.category, countText: "\(group.entries.count)")
                        }
                    } else {
                        Section {
                            patternRows(for: group.entries)
                        }
                    }
                }
            }
        }
        .studioSidebarStyle()
        .studioSidebarFilterSettle(trigger: filterSettleToken, reduceMotion: reduceMotion)
    }

    private func patternRows(for entries: [IndexedPatternEntry]) -> some View {
        ForEach(entries) { entry in
            PatternSidebarRow(
                num: entry.pattern.num,
                title: entry.pattern.title,
                category: entry.pattern.category,
                difficulty: entry.pattern.difficulty,
                rowState: selectionStore.rowState(id: entry.id),
                action: {
                    selectPattern(entry.pattern)
                }
            )
        }
    }

    private func ensureInitialSelectionIfNeeded() {
        guard store.selectedPatternId == nil, let first = allPatterns.first else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.selectedPatternId = first.id
        }
    }

    private func selectPattern(_ pattern: FPPatternItem) {
        StudioHaptics.selection()
        selectionStore.syncSelection(id: pattern.id, emitPulse: true)
        guard store.selectedPatternId != pattern.id else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.selectedPatternId = pattern.id
        }
    }

    /// Ranks a matched pattern for search auto-sync (lower is stronger):
    /// 0 = exact id/num/title/enTitle, 1 = prefix match, 2 = title/enTitle/id contains, 3 = body-only match.
    private static func searchMatchRank(for pattern: FPPatternItem, query: String) -> Int {
        let id = pattern.id.lowercased()
        let num = pattern.num.lowercased()
        let title = pattern.title.lowercased()
        let enTitle = pattern.enTitle.lowercased()

        if id == query || num == query || title == query || enTitle == query {
            return 0
        }
        if title.hasPrefix(query) || enTitle.hasPrefix(query) || id.hasPrefix(query) || num.hasPrefix(query) {
            return 1
        }
        if title.contains(query) || enTitle.contains(query) || id.contains(query) {
            return 2
        }
        return 3
    }

    /// Rebuilds grouped sections from pre-indexed entries inside a non-animated transaction
    /// (so `List` rows never animate chaotically), then cleanly updates `store.selectedPatternId`
    /// so `PatternsDetailView` performs its pure-GPU `0.15s .easeOut` opacity cross-fade.
    private func rebuildGroups() {
        let taskKey = filterTaskKey
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = trimmed.lowercased()

        if query.isEmpty {
            applyUnfilteredGroups(taskKey: taskKey)
            return
        }

        ensureSearchHaystacksBuilt()
        let filtered = filterGroupsForQuery(query)
        commitGroupedSections(
            filtered.groups,
            taskKey: taskKey,
            appliedSearch: trimmed,
            targetId: filtered.targetId
        )
    }

    /// O(1) fast path when query is empty: reuse pre-bucketed `unfilteredGroups` directly.
    private func applyUnfilteredGroups(taskKey: String) {
        let nextGroups: [PatternCategoryGroup]
        if selectedCategory == "ALL" {
            nextGroups = unfilteredGroups
        } else if let bucket = unfilteredGroups.first(where: { $0.category == selectedCategory }) {
            nextGroups = [bucket]
        } else {
            nextGroups = []
        }

        let currentId = store.selectedPatternId
        let currentStillVisible = currentId.map { id in
            nextGroups.contains { group in
                group.entries.contains { $0.id == id }
            }
        } ?? false
        let targetId: String? = currentStillVisible ? nil : nextGroups.first?.entries.first?.id

        commitGroupedSections(
            nextGroups,
            taskKey: taskKey,
            appliedSearch: "",
            targetId: targetId
        )
    }

    /// Lazily builds lowercased search haystacks ONLY on the first non-empty search query (0ms on Frame 1).
    private func ensureSearchHaystacksBuilt() {
        guard searchHaystacksById.count != indexedEntries.count else { return }
        var map: [String: String] = [:]
        map.reserveCapacity(indexedEntries.count)
        for entry in indexedEntries {
            let item = entry.pattern
            let takeaways = item.keyTakeaways.joined(separator: " ")
            map[item.id] = "\(item.id) \(item.num) \(item.title) \(item.enTitle) \(item.category) \(item.summary) \(takeaways)".lowercased()
        }
        searchHaystacksById = map
    }

    private func filterGroupsForQuery(_ query: String) -> (groups: [PatternCategoryGroup], targetId: String?) {
        var order: [String] = []
        var buckets: [String: [IndexedPatternEntry]] = [:]
        let currentSelectedId = store.selectedPatternId
        var currentSelectionVisible = false
        var currentSelectionRank: Int? = nil
        var bestRankedId: String? = nil
        var bestRank = Int.max

        for entry in indexedEntries {
            if selectedCategory != "ALL" && entry.pattern.category != selectedCategory {
                continue
            }
            let haystack = searchHaystacksById[entry.id] ?? ""
            if !haystack.contains(query) {
                continue
            }
            let rank = Self.searchMatchRank(for: entry.pattern, query: query)
            if rank < bestRank {
                bestRank = rank
                bestRankedId = entry.id
            }
            if entry.id == currentSelectedId {
                currentSelectionRank = rank
            }

            let category = entry.pattern.category
            if buckets[category] == nil {
                order.append(category)
                buckets[category] = []
            }
            buckets[category, default: []].append(entry)
            if entry.id == currentSelectedId {
                currentSelectionVisible = true
            }
        }

        let nextGroups = order.map { cat in
            PatternCategoryGroup(category: cat, entries: buckets[cat] ?? [])
        }
        let targetId: String? = {
            guard let bestRankedId else { return nil }
            if !currentSelectionVisible {
                return bestRankedId
            }
            if let currentRank = currentSelectionRank, bestRank < currentRank && bestRank <= 2 {
                return bestRankedId
            }
            return nil
        }()

        return (nextGroups, targetId)
    }

    private func commitGroupedSections(
        _ nextGroups: [PatternCategoryGroup],
        taskKey: String,
        appliedSearch: String,
        targetId: String?
    ) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            groupedSections = nextGroups
            lastAppliedFilterKey = taskKey
            lastAppliedSearchText = appliedSearch
            if let targetId, store.selectedPatternId != targetId {
                store.selectedPatternId = targetId
            }
        }
    }
}

// MARK: - Isolated Fluid Tactile Pattern Sidebar Row

private struct PatternSidebarRowContent: View, Equatable {
    let num: String
    let title: String
    let isSelected: Bool
    let selectionPulseToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let selectionSpring: Animation? = reduceMotion
            ? nil
            : .spring(response: 0.28, dampingFraction: 0.84)

        HStack(alignment: .center, spacing: 9) {
            Text(num)
                .font(EditorialFonts.monoNumeral)
                .fontWeight(.semibold)
                .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedInk)
                .frame(minWidth: 26, minHeight: 24)
                .padding(.horizontal, 4)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(isSelected ? palette.accent : palette.linen)
                )
                .scaleEffect(reduceMotion ? 1.0 : (isSelected ? 1.0 : 0.965))
                .animation(selectionSpring, value: isSelected)
                .background {
                    StudioSidebarSelectPulse(
                        trigger: selectionPulseToken,
                        reduceMotion: reduceMotion,
                        accentColor: palette.accent,
                        baseSize: 16
                    )
                }

            Text(title)
                .font(EditorialFonts.scaled(
                    14,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ),
                    scale: fontScale
                ))
                .foregroundStyle(isSelected ? palette.accent : palette.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(selectionSpring, value: isSelected)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(
                            palette.tintedSelectionBorder.opacity(palette.isHighContrast ? 1.0 : 0.55),
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                )
                .scaleEffect(x: (reduceMotion || isSelected) ? 1.0 : 0.985, y: 1.0, anchor: .leading)
                .opacity(isSelected ? 1 : 0)
                .animation(selectionSpring, value: isSelected)
        )
        .overlay(alignment: .leading) {
            StudioSidebarSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                accentColor: palette.accent
            )
            .padding(.leading, 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

private struct PatternSidebarRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let num: String
    let title: String
    let category: String
    let difficulty: String
    let rowState: PatternSidebarRowState
    let action: () -> Void

    var body: some View {
        let isSelected = rowState.isSelected
        let selectionPulseToken = rowState.selectionPulseToken

        Button(action: action) {
            PatternSidebarRowContent(
                num: num,
                title: title,
                isSelected: isSelected,
                selectionPulseToken: selectionPulseToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("模式 \(num)，\(title)，\(category)，难度\(difficulty)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Isolated Sidebar Search Leaf (Zero Patterns Body Re-Evaluation on Tab Switch)

private struct PatternsSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: "搜索模式、反模式或关键词",
            accessibilityIdentifier: "patterns_sidebar_search",
            isActiveWorkspace: store.activeMode == .patterns
        )
    }
}
