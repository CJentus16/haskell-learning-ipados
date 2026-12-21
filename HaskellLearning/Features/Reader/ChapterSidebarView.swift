import SwiftUI

// MARK: - Chapter Sidebar Filter

private enum ChapterFilterKind: String, CaseIterable, Identifiable {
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

// MARK: - Isolated Sidebar Expansion State (Zero Full-List Re-render on Tap)

@MainActor
@Observable
private final class ChapterSidebarExpansionModel {
    /// Active chapter is expanded by default unless the learner explicitly collapses it.
    var collapsedChapterId: Int? = nil

    func isExpanded(chapterId: Int, isActive: Bool, hasSections: Bool) -> Bool {
        guard isActive && hasSections else { return false }
        return collapsedChapterId != chapterId
    }

    func ensureExpanded(for chapterId: Int) {
        if collapsedChapterId == chapterId {
            collapsedChapterId = nil
        }
    }

    func toggle(for chapterId: Int) {
        if collapsedChapterId == chapterId {
            collapsedChapterId = nil
        } else {
            collapsedChapterId = chapterId
        }
    }
}

private struct PreparedSidebarSectionRow: Identifiable, Equatable {
    let id: String
    let index: Int
    let indexText: String
    let cleanTitle: String
    let hasInlineMarkdown: Bool
}

// MARK: - Chapter Sidebar View

public struct ChapterSidebarView: View {
    @Binding private var selectedSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    @State private var searchText: String = ""
    @State private var activeFilterId: String = ChapterFilterKind.all.rawValue
    @State private var cachedGroups: [ChapterStageGroup] = []
    @State private var expansionModel = ChapterSidebarExpansionModel()
    @State private var stageIndexByChapterId: [Int: Int] = [:]
    @State private var preparedSectionsByChapterId: [Int: [PreparedSidebarSectionRow]] = [:]

    public init(selectedSectionId: Binding<String?> = .constant(nil)) {
        self._selectedSectionId = selectedSectionId
    }

    private var activeFilter: ChapterFilterKind {
        ChapterFilterKind(rawValue: activeFilterId) ?? .all
    }

    private var isUnfiltered: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && activeFilter == .all
    }

    private var displayedGroups: [ChapterStageGroup] {
        if isUnfiltered {
            return repository.chapterStageGroups
        }
        return cachedGroups
    }

    private var filterSignature: String {
        if isUnfiltered {
            return "all|\(repository.chapters.count)"
        }
        return "\(searchText)|\(activeFilterId)|\(repository.chapters.count)|\(store.completedChapterCount)|\(store.bookmarkedChapterIds.count)"
    }

    public var body: some View {
        List {
            // Isolated Header Section — reads `activeChapterId` / momentum stats without invalidating list rows
            Section {
                ChapterSidebarHeaderPanel(
                    stageGroups: repository.chapterStageGroups,
                    stageIndexByChapterId: stageIndexByChapterId,
                    totalChapters: repository.chapters.count,
                    activeFilterId: $activeFilterId
                )
                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 8, trailing: 12))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if !repository.isCoreLoaded && repository.chapters.isEmpty {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(palette.accent)
                        Text("正在载入精读目录…")
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 28)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else if displayedGroups.isEmpty {
                Section {
                    StudioSidebarEmptyState(
                        systemImage: "doc.text.magnifyingglass",
                        title: "未找到匹配章节",
                        message: "尝试清除筛选或搜索其他关键词",
                        resetLabel: "重置筛选"
                    ) {
                        searchText = ""
                        activeFilterId = ChapterFilterKind.all.rawValue
                    }
                }
            } else {
                ForEach(displayedGroups) { group in
                    Section {
                        ForEach(group.chapters) { chapter in
                            ChapterSidebarEntryRow(
                                chapter: chapter,
                                preparedSections: preparedSectionsByChapterId[chapter.id] ?? Self.buildPreparedSections(for: chapter),
                                expansionModel: expansionModel,
                                selectedSectionId: $selectedSectionId
                            )
                            .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }
                    } header: {
                        StudioSidebarSectionHeader(
                            group.stageLabel,
                            countText: "\(group.chapters.count) 章"
                        )
                    }
                }
            }
        }
        .studioSidebarStyle(title: "精读")
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "搜索章节、小节或主题…"
        )
        .onAppear {
            rebuildStaticIndexesIfNeeded()
            rebuildFilteredGroups()
        }
        .onChange(of: repository.chapters.count) { _, _ in
            rebuildStaticIndexesIfNeeded()
        }
        .task(id: filterSignature) {
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildFilteredGroups()
        }
    }

    // MARK: - Static O(1) Metadata Indexing & Filtering

    private func rebuildStaticIndexesIfNeeded() {
        let groups = repository.chapterStageGroups
        guard !groups.isEmpty else { return }
        if stageIndexByChapterId.count == repository.chapters.count,
           preparedSectionsByChapterId.count == repository.chapters.count {
            return
        }

        var stageMap: [Int: Int] = [:]
        stageMap.reserveCapacity(repository.chapters.count)
        var sectionsMap: [Int: [PreparedSidebarSectionRow]] = [:]
        sectionsMap.reserveCapacity(repository.chapters.count)

        for (stageIdx, group) in groups.enumerated() {
            for chapter in group.chapters {
                stageMap[chapter.id] = stageIdx
                sectionsMap[chapter.id] = Self.buildPreparedSections(for: chapter)
            }
        }

        stageIndexByChapterId = stageMap
        preparedSectionsByChapterId = sectionsMap
    }

    private static func buildPreparedSections(for chapter: Chapter) -> [PreparedSidebarSectionRow] {
        chapter.sections.enumerated().map { idx, section in
            let cleaned = cleanedSectionOutlineTitle(section.heading)
            return PreparedSidebarSectionRow(
                id: section.id,
                index: idx,
                indexText: String(format: "%02d", idx + 1),
                cleanTitle: cleaned,
                hasInlineMarkdown: cleaned.contains("`") || cleaned.contains("**")
            )
        }
    }

    /// Strips redundant leading Chinese numeral prefixes (e.g. "一、", "二、") when displayed beside our `01`..`06` index badge.
    private static func cleanedSectionOutlineTitle(_ heading: String) -> String {
        let trimmed = heading.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["一、", "二、", "三、", "四、", "五、", "六、", "七、", "八、", "九、", "十、"]
        for prefix in prefixes where trimmed.hasPrefix(prefix) {
            return String(trimmed.dropFirst(prefix.count))
        }
        return trimmed
    }

    private func rebuildFilteredGroups() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filter = activeFilter

        if query.isEmpty && filter == .all {
            if !cachedGroups.isEmpty {
                cachedGroups = []
            }
            return
        }

        let bookmarked = store.bookmarkedChapterIds
        let completed = store.completedChapterIds

        var groups: [ChapterStageGroup] = []
        groups.reserveCapacity(repository.chapterStageGroups.count)

        for group in repository.chapterStageGroups {
            let matched = group.chapters.filter { chapter in
                switch filter {
                case .all:
                    break
                case .bookmarked:
                    guard bookmarked.contains(chapter.id) else { return false }
                case .unread:
                    guard !completed.contains(chapter.id) else { return false }
                }

                guard !query.isEmpty else { return true }

                if chapter.title.lowercased().contains(query) ||
                    chapter.subtitle.lowercased().contains(query) ||
                    chapter.lyahTitle.lowercased().contains(query) ||
                    chapter.partNumber.lowercased().contains(query) ||
                    chapter.formattedNumber.contains(query) ||
                    chapter.stageLabel.lowercased().contains(query) {
                    return true
                }

                return chapter.sections.contains { section in
                    section.heading.lowercased().contains(query)
                }
            }

            if !matched.isEmpty {
                groups.append(
                    ChapterStageGroup(
                        stage: group.stage,
                        stageLabel: group.stageLabel,
                        chapters: matched
                    )
                )
            }
        }

        cachedGroups = groups
    }
}

// MARK: - Isolated Header Panel (Momentum Strip + Filter Chips)

private struct ChapterSidebarHeaderPanel: View {
    let stageGroups: [ChapterStageGroup]
    let stageIndexByChapterId: [Int: Int]
    let totalChapters: Int
    @Binding var activeFilterId: String

    @Environment(AppStateStore.self) private var store

    private var completedCount: Int {
        store.completedChapterCount
    }

    private var progressFraction: Double {
        guard totalChapters > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completedCount) / Double(totalChapters)))
    }

    private var activeStageIndex: Int {
        if let idx = stageIndexByChapterId[store.activeChapterId] {
            return idx
        }
        return stageGroups.firstIndex(where: { group in
            group.chapters.contains { $0.id == store.activeChapterId }
        }) ?? 0
    }

    private var filterOptions: [StudioSidebarFilterOption] {
        let unreadCount = max(0, totalChapters - completedCount)
        return [
            StudioSidebarFilterOption(
                id: ChapterFilterKind.all.rawValue,
                title: ChapterFilterKind.all.label,
                count: totalChapters
            ),
            StudioSidebarFilterOption(
                id: ChapterFilterKind.bookmarked.rawValue,
                title: ChapterFilterKind.bookmarked.label,
                count: store.bookmarkedChapterIds.count
            ),
            StudioSidebarFilterOption(
                id: ChapterFilterKind.unread.rawValue,
                title: ChapterFilterKind.unread.label,
                count: unreadCount
            )
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BrilliantSidebarMomentumStrip(
                stageGroups: stageGroups,
                activeStageIndex: activeStageIndex,
                completedChapterIds: store.completedChapterIds,
                completedCount: completedCount,
                totalChapters: totalChapters,
                progressFraction: progressFraction
            )

            StudioSidebarFilterStrip(
                options: filterOptions,
                selection: $activeFilterId
            )
        }
    }
}

// MARK: - Isolated Chapter Row (Instant Non-Animated Chapter Switch + Zero Redundant Outline Work)

private struct ChapterSidebarEntryRow: View {
    let chapter: Chapter
    let preparedSections: [PreparedSidebarSectionRow]
    let expansionModel: ChapterSidebarExpansionModel
    @Binding var selectedSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    var body: some View {
        let isActive = store.activeChapterId == chapter.id
        let isCompleted = store.completedChapterIds.contains(chapter.id)
        let isBookmarked = store.bookmarkedChapterIds.contains(chapter.id)
        let isExpanded = expansionModel.isExpanded(
            chapterId: chapter.id,
            isActive: isActive,
            hasSections: !preparedSections.isEmpty
        )
        let subtitle = "\(chapter.readingMinutes) 分钟 · \(chapter.sections.count) 节"

        VStack(alignment: .leading, spacing: 0) {
            StudioSidebarRow(
                title: chapter.title,
                subtitle: subtitle,
                isSelected: isActive,
                titleLineLimit: 3,
                action: { selectChapter() }
            ) {
                StudioSidebarIndexBadge(
                    chapter.formattedNumber,
                    isSelected: isActive,
                    isCompleted: isCompleted
                )
            } trailing: {
                HStack(spacing: 4) {
                    if isBookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.caption2)
                            .foregroundStyle(palette.vermilion)
                            .accessibilityHidden(true)
                    }

                    if isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(palette.verified)
                            .accessibilityHidden(true)
                    }

                    if isActive && !preparedSections.isEmpty {
                        Button {
                            toggleExpanded()
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                .frame(minWidth: 26, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.90, pressedOpacity: 0.78))
                        .hoverEffect(.highlight)
                        .accessibilityLabel(isExpanded ? "折叠本章小节目录" : "展开本章小节目录")
                    }
                }
            }
            .contextMenu {
                Button {
                    StudioHaptics.tap()
                    store.toggleChapterCompleted(chapter.id, chapterTitle: chapter.title)
                } label: {
                    Label(
                        isCompleted ? "取消已读标记" : "标记本章已读",
                        systemImage: isCompleted ? "xmark.circle" : "checkmark.circle"
                    )
                }

                Button {
                    StudioHaptics.tap()
                    let nowBookmarked = store.toggleChapterBookmarked(chapter.id)
                    store.showHud(
                        icon: nowBookmarked ? "bookmark.fill" : "bookmark.slash",
                        message: nowBookmarked ? "已收藏第 \(chapter.formattedNumber) 章" : "已取消收藏第 \(chapter.formattedNumber) 章",
                        tone: nowBookmarked ? .vermilion : .neutral
                    )
                } label: {
                    Label(
                        isBookmarked ? "取消收藏" : "收藏本章",
                        systemImage: isBookmarked ? "bookmark.slash" : "bookmark"
                    )
                }

                Divider()

                Button {
                    StudioHaptics.tap()
                    openWindow(id: "chapter-window", value: chapter.id)
                } label: {
                    Label("在新窗口打开", systemImage: "macwindow.badge.plus")
                }
            }
            .accessibilityLabel(
                chapterAccessibilityLabel(
                    isCompleted: isCompleted,
                    isBookmarked: isBookmarked
                )
            )
            .accessibilityHint("轻点阅读本章，长按或右键打开章节操作菜单")

            if isExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(preparedSections) { section in
                        sectionOutlineRow(section)
                    }
                }
                .padding(.leading, 8)
                .padding(.top, 3)
                .padding(.bottom, 4)
            }
        }
    }

    private func sectionOutlineRow(_ section: PreparedSidebarSectionRow) -> some View {
        let isSectionSelected = selectedSectionId == section.id

        return Button {
            StudioHaptics.selection()
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                if store.activeChapterId != chapter.id {
                    store.activeChapterId = chapter.id
                }
                if store.activeMode != .reader {
                    store.activeMode = .reader
                }
            }
            if selectedSectionId == section.id {
                selectedSectionId = nil
                Task { @MainActor in
                    selectedSectionId = section.id
                }
            } else {
                selectedSectionId = section.id
            }
        } label: {
            HStack(alignment: .center, spacing: 7) {
                RoundedRectangle(cornerRadius: 1.25, style: .continuous)
                    .fill(isSectionSelected ? palette.accent : palette.hairline)
                    .frame(width: isSectionSelected ? 2.5 : 1.5, height: 18)
                    .accessibilityHidden(true)

                Text(section.indexText)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isSectionSelected ? palette.accent : palette.mutedInk)
                    .frame(minWidth: 16, alignment: .leading)
                    .accessibilityHidden(true)

                if section.hasInlineMarkdown {
                    EditorialInlineText(
                        section.cleanTitle,
                        font: EditorialFonts.scaled(
                            12.5,
                            weight: EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: isSectionSelected ? .semibold : .regular,
                                bold: .bold
                            ),
                            scale: fontScale
                        ),
                        color: isSectionSelected ? palette.accent : palette.secondaryInk,
                        codePointSize: 11.5,
                        lineSpacing: 2,
                        lineLimit: 3,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(section.cleanTitle)
                        .font(
                            EditorialFonts.scaled(
                                12.5,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSectionSelected ? .semibold : .regular,
                                    bold: .bold
                                ),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(isSectionSelected ? palette.accent : palette.secondaryInk)
                        .lineSpacing(2 * fontScale.scaleMultiplier)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(isSectionSelected ? palette.accentTint.opacity(0.75) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.86))
        .hoverEffect(.highlight)
        .accessibilityLabel("第 \(section.index + 1) 节：\(section.cleanTitle)")
        .accessibilityHint("轻点跳转至正文对应小节")
        .accessibilityAddTraits(isSectionSelected ? .isSelected : [])
    }

    private func selectChapter() {
        StudioHaptics.selection()
        let changingChapter = store.activeChapterId != chapter.id
        if changingChapter {
            // Break out of StudioSidebarRow's outer `withAnimation` so switching chapters
            // NEVER runs a giant synchronous layout animation across the Reader ScrollView tree.
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                expansionModel.ensureExpanded(for: chapter.id)
                selectedSectionId = nil
                store.activeChapterId = chapter.id
                if store.activeMode != .reader {
                    store.activeMode = .reader
                }
            }
        } else {
            toggleExpanded()
        }
    }

    private func toggleExpanded() {
        StudioHaptics.tap()
        if reduceMotion {
            expansionModel.toggle(for: chapter.id)
        } else {
            withAnimation(EditorialMotion.disclosure) {
                expansionModel.toggle(for: chapter.id)
            }
        }
    }

    private func chapterAccessibilityLabel(
        isCompleted: Bool,
        isBookmarked: Bool
    ) -> String {
        var parts: [String] = [
            "第 \(chapter.id) 章",
            chapter.title,
            chapter.difficulty,
            "预计阅读 \(chapter.readingMinutes) 分钟",
            "共 \(chapter.sections.count) 节"
        ]
        if isCompleted { parts.append("已精读") }
        if isBookmarked { parts.append("已收藏") }
        return parts.joined(separator: "，")
    }
}

// MARK: - Brilliant Guided Path Momentum Strip (5-Stage Path + Streak/XP + 1-Tap Touch Jump)

private struct BrilliantSidebarMomentumStrip: View {
    let stageGroups: [ChapterStageGroup]
    let activeStageIndex: Int
    let completedChapterIds: Set<Int>
    let completedCount: Int
    let totalChapters: Int
    let progressFraction: Double

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Namespace private var stagePathNamespace

    private var stageCount: Int {
        max(stageGroups.count, 5)
    }

    private var activeStageTitle: String {
        guard stageGroups.indices.contains(activeStageIndex) else {
            return "基础奠基"
        }
        let raw = stageGroups[activeStageIndex].stageLabel
        if let separatorRange = raw.range(of: "·") {
            let suffix = raw[separatorRange.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !suffix.isEmpty {
                return suffix
            }
        }
        return raw
    }

    private func isStageCompleted(at index: Int) -> Bool {
        guard stageGroups.indices.contains(index) else { return false }
        let chapters = stageGroups[index].chapters
        return !chapters.isEmpty && chapters.allSatisfy { completedChapterIds.contains($0.id) }
    }

    var body: some View {
        let nextAction = store.recommendedNextAction

        VStack(alignment: .leading, spacing: 10) {
            // 1. Top Momentum Bar: Chapter ratio + Crisp SF-Symbol Streak & XP Pill (ZERO emojis)
            HStack(alignment: .center, spacing: 4) {
                HStack(spacing: 4) {
                    Text("精读路径")
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    Text("\(completedCount)/\(totalChapters)")
                        .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(
                            totalChapters > 0 && completedCount >= totalChapters
                                ? palette.jade
                                : palette.secondaryInk
                        )
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: completedCount
                        )
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    HStack(spacing: 2.5) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(store.dailyStreakDays > 0 ? palette.ink : palette.mutedInk)
                            .symbolEffect(.bounce, value: store.dailyStreakDays)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text("\(store.dailyStreakDays) 天")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.ink)
                            .contentTransition(.numericText())
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                value: store.dailyStreakDays
                            )
                            .lineLimit(1)
                    }

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.75, height: 10)
                        .accessibilityHidden(true)

                    HStack(spacing: 2.5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .symbolEffect(.bounce, value: store.learningXP)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text("\(store.learningXP) XP")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.accent)
                            .contentTransition(.numericText())
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                value: store.learningXP
                            )
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(palette.linen, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("连续学习 \(store.dailyStreakDays) 天，累计 \(store.learningXP) 经验值")
            }
            .minimumScaleFactor(0.85)

            // 2. 5-Stage Visual Guided Path Nodes (Sage completed · Indigo active · Clean monochrome connectors)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(0..<stageCount, id: \.self) { index in
                        let completed = isStageCompleted(at: index)
                        let active = index == activeStageIndex

                        stageNode(completed: completed, active: active)

                        if index < stageCount - 1 {
                            let connectorPassed = completed || index < activeStageIndex
                            Capsule(style: .continuous)
                                .fill(
                                    completed
                                        ? palette.jade.opacity(0.55)
                                        : (connectorPassed ? palette.accent.opacity(0.45) : palette.hairline)
                                )
                                .frame(height: 1.5)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 4)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .animation(
                    EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                    value: activeStageIndex
                )

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("阶段 \(min(activeStageIndex + 1, stageCount))/\(stageCount) · \(activeStageTitle)")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: activeStageIndex
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)

                    Spacer(minLength: 4)

                    if store.solvedCheckpointCount > 0 {
                        Text("\(store.solvedCheckpointCount) 检查点")
                            .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.jade)
                            .contentTransition(.numericText())
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                value: store.solvedCheckpointCount
                            )
                            .lineLimit(1)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("学习路径共 \(stageCount) 阶段，当前在第 \(min(activeStageIndex + 1, stageCount)) 阶段 \(activeStageTitle)")

            // 3. Subtle Continuous Progress Hairline (GPU-scaled, zero layout thrashing)
            let clampedProgress = min(max(progressFraction, 0.0), 1.0)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(palette.linen)
                Capsule()
                    .fill(clampedProgress >= 1.0 ? palette.jade : palette.accent)
                    .scaleEffect(x: clampedProgress > 0 ? max(0.03, clampedProgress) : 0.0001, y: 1, anchor: .leading)
                    .opacity(clampedProgress > 0 ? 1 : 0)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                        value: clampedProgress
                    )
            }
            .frame(height: 3)
            .accessibilityHidden(true)

            // 4. 1-Tap Touch "继续精进" Guided Action Pill (Calm monochrome surface + Signature Indigo anchor)
            Button {
                StudioHaptics.impact()
                store.executeRecommendedNextAction()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: nextAction.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)

                    Text(nextAction.title)
                        .font(
                            EditorialFonts.scaled(
                                12.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .layoutPriority(1)

                    Spacer(minLength: 4)

                    Text("+\(nextAction.xpHint) XP")
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: nextAction.xpHint
                        )
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(palette.folio, in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .fixedSize()

                    Image(systemName: "arrow.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                .background(palette.linen, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.88))
            .hoverEffect(.highlight)
            .accessibilityLabel("继续精进：\(nextAction.title)，可获得 \(nextAction.xpHint) 经验值")
            .accessibilityHint("轻点立即前往推荐学习步骤")
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
    }

    @ViewBuilder
    private func stageNode(completed: Bool, active: Bool) -> some View {
        if completed {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.jade)
                .accessibilityHidden(true)
        } else if active {
            Capsule(style: .continuous)
                .fill(palette.accent)
                .frame(width: 18, height: 7)
                .matchedGeometryEffect(id: "sidebarActiveStageCapsule", in: stagePathNamespace)
                .accessibilityHidden(true)
        } else {
            Capsule(style: .continuous)
                .fill(palette.linen)
                .frame(width: 8, height: 7)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                )
                .accessibilityHidden(true)
        }
    }
}
