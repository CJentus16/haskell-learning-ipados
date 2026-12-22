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

// MARK: - Isolated Sidebar Expansion State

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

/// Flattened 1-to-1 sibling list row descriptor so expanded sub-sections render as direct native `List` rows
/// instead of growing a single composite `UICollectionViewCell` (eliminates scroll jitter and gesture stalls).
private enum ChapterSidebarFlatItem: Identifiable {
    case chapter(Chapter)
    case section(chapterId: Int, section: PreparedSidebarSectionRow)

    var id: String {
        switch self {
        case .chapter(let chapter):
            return "ch-\(chapter.id)"
        case .section(let chapterId, let section):
            return "\(chapterId)::\(section.id)"
        }
    }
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
        let activeChapterId = store.activeChapterId
        let collapsedChapterId = expansionModel.collapsedChapterId

        VStack(spacing: 0) {
            ChapterSidebarSearchBar(text: $searchText)
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 8)

            HairlineDivider()

            List {
            // Ultra-lightweight isolated header: 1-line reading progress + slim hairline bar + flat filter pills
            Section {
                ChapterSidebarHeaderPanel(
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
                    let items = flatItems(
                        for: group,
                        activeChapterId: activeChapterId,
                        collapsedChapterId: collapsedChapterId
                    )
                    Section {
                        ForEach(items) { item in
                            switch item {
                            case .chapter(let chapter):
                                let isActive = chapter.id == activeChapterId
                                let sections = preparedSections(for: chapter)
                                let isExpanded = isActive && !sections.isEmpty && collapsedChapterId != chapter.id

                                ChapterSidebarChapterRow(
                                    chapter: chapter,
                                    isActive: isActive,
                                    isExpanded: isExpanded,
                                    hasSections: !sections.isEmpty,
                                    onSelectChapter: {
                                        selectChapter(chapter, isCurrentlyActive: isActive)
                                    },
                                    onToggleExpand: {
                                        toggleExpanded(for: chapter.id)
                                    }
                                )
                                .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)

                            case .section(let chapterId, let section):
                                ChapterSidebarSectionRow(
                                    chapterId: chapterId,
                                    section: section,
                                    selectedSectionId: $selectedSectionId
                                )
                                .listRowInsets(EdgeInsets(top: 1, leading: 16, bottom: 1, trailing: 8))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                            }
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
        }
        .studioSidebarStyle()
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

    // MARK: - Flat Sibling Row Construction & Static Indexing

    private func flatItems(
        for group: ChapterStageGroup,
        activeChapterId: Int,
        collapsedChapterId: Int?
    ) -> [ChapterSidebarFlatItem] {
        var result: [ChapterSidebarFlatItem] = []
        result.reserveCapacity(group.chapters.count + 6)
        for chapter in group.chapters {
            result.append(.chapter(chapter))
            if chapter.id == activeChapterId && collapsedChapterId != chapter.id {
                let sections = preparedSections(for: chapter)
                for section in sections {
                    result.append(.section(chapterId: chapter.id, section: section))
                }
            }
        }
        return result
    }

    private func preparedSections(for chapter: Chapter) -> [PreparedSidebarSectionRow] {
        if let cached = preparedSectionsByChapterId[chapter.id] {
            return cached
        }
        return Self.buildPreparedSections(for: chapter)
    }

    private func selectChapter(_ chapter: Chapter, isCurrentlyActive: Bool) {
        StudioHaptics.selection()
        if !isCurrentlyActive {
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
            toggleExpanded(for: chapter.id)
        }
    }

    private func toggleExpanded(for chapterId: Int) {
        StudioHaptics.tap()
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            expansionModel.toggle(for: chapterId)
        }
    }

    private func rebuildStaticIndexesIfNeeded() {
        let groups = repository.chapterStageGroups
        guard !groups.isEmpty else { return }
        if preparedSectionsByChapterId.count == repository.chapters.count {
            return
        }

        var sectionsMap: [Int: [PreparedSidebarSectionRow]] = [:]
        sectionsMap.reserveCapacity(repository.chapters.count)

        for group in groups {
            for chapter in group.chapters {
                sectionsMap[chapter.id] = Self.buildPreparedSections(for: chapter)
            }
        }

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

    /// Strips redundant leading Chinese numeral prefixes (e.g. "一、", "二、") beside our `01`..`06` index badge.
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

// MARK: - Calm Lightweight Sidebar Header (1-Line Reading Progress + Flat Filter Pills, Zero Layout Churn)

private struct ChapterSidebarHeaderPanel: View {
    let totalChapters: Int
    @Binding var activeFilterId: String

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    var body: some View {
        let completedCount = store.completedChapterCount
        let bookmarkedCount = store.bookmarkedChapterIds.count
        let unreadCount = max(0, totalChapters - completedCount)
        let progress = totalChapters > 0
            ? min(1.0, max(0.0, Double(completedCount) / Double(totalChapters)))
            : 0.0
        let isAllDone = totalChapters > 0 && completedCount >= totalChapters

        VStack(alignment: .leading, spacing: 9) {
            // 1. Calm 1-line reading progress
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("已精读 \(completedCount) / \(totalChapters) 章")
                    .font(
                        EditorialFonts.scaled(
                            12.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                            scale: fontScale
                        ).monospacedDigit()
                    )
                    .foregroundStyle(isAllDone ? palette.jade : palette.secondaryInk)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("\(Int((progress * 100).rounded()))%")
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isAllDone ? palette.jade : palette.mutedInk)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("精读进度：已完成 \(completedCount) 章，共 \(totalChapters) 章")

            // 2. Slim hairline progress track (zero GeometryReader, zero animation storms)
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(palette.linen)
                Capsule(style: .continuous)
                    .fill(isAllDone ? palette.jade : palette.accent)
                    .scaleEffect(x: progress > 0 ? max(0.025, progress) : 0.0001, y: 1, anchor: .leading)
                    .opacity(progress > 0 ? 1 : 0)
            }
            .frame(height: 2.5)
            .accessibilityHidden(true)

            // 3. Flat zero-jitter filter pills (全部 | 已收藏 | 未读)
            HStack(spacing: 6) {
                filterPill(kind: .all, count: totalChapters)
                filterPill(kind: .bookmarked, count: bookmarkedCount)
                filterPill(kind: .unread, count: unreadCount)
            }
        }
        .padding(.vertical, 2)
    }

    private func filterPill(kind: ChapterFilterKind, count: Int) -> some View {
        let isSelected = activeFilterId == kind.rawValue

        return Button {
            guard !isSelected else { return }
            StudioHaptics.selection()
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                activeFilterId = kind.rawValue
            }
        } label: {
            HStack(spacing: 3) {
                Text(kind.label)
                    .font(
                        EditorialFonts.scaled(
                            12,
                            weight: EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: isSelected ? .semibold : .medium,
                                bold: .bold
                            ),
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)

                Text("\(count)")
                    .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .opacity(isSelected ? 0.90 : 0.72)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? palette.accent : palette.linen)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.clear : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("\(kind.label)，共 \(count) 章")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Compact Single-Row Chapter Cell (Sibling Chevron Button, Zero Nested Buttons)

private struct ChapterSidebarChapterRow: View {
    let chapter: Chapter
    let isActive: Bool
    let isExpanded: Bool
    let hasSections: Bool
    let onSelectChapter: () -> Void
    let onToggleExpand: () -> Void

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.openWindow) private var openWindow
    @Environment(\.legibilityWeight) private var legibilityWeight

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(chapter.id)
        let isBookmarked = store.bookmarkedChapterIds.contains(chapter.id)
        let subtitle = "\(chapter.readingMinutes) 分钟 · \(chapter.sections.count) 节"

        HStack(alignment: .center, spacing: 4) {
            Button(action: onSelectChapter) {
                HStack(alignment: .center, spacing: 8) {
                    Text(chapter.formattedNumber)
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                        .foregroundStyle(
                            isActive
                                ? palette.accentForeground
                                : (isCompleted ? palette.verified : palette.mutedInk)
                        )
                        .frame(minWidth: 26, minHeight: 24)
                        .padding(.horizontal, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(
                                    isActive
                                        ? palette.accent
                                        : (isCompleted ? palette.verifiedTint : palette.linen)
                                )
                        )

                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(chapter.title)
                            .font(
                                EditorialFonts.scaled(
                                    14,
                                    weight: EditorialFonts.weight(
                                        for: legibilityWeight,
                                        regular: isActive ? .semibold : .medium,
                                        bold: .bold
                                    ),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(isActive ? palette.accent : palette.ink)
                            .lineSpacing(1.5)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(subtitle)
                            .font(EditorialFonts.scaled(12, scale: fontScale))
                            .foregroundStyle(isActive ? palette.secondaryInk : palette.mutedInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.90)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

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
                }
                .padding(.leading, 9)
                .padding(.trailing, (isActive && hasSections) ? 2 : 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(chapterAccessibilityLabel(isCompleted: isCompleted, isBookmarked: isBookmarked))
            .accessibilityHint("轻点阅读本章，长按或右键打开章节操作菜单")
            .accessibilityAddTraits(isActive ? .isSelected : [])

            if isActive && hasSections {
                Button(action: onToggleExpand) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 30, height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(isExpanded ? "折叠本章小节目录" : "展开本章小节目录")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                .fill(isActive ? palette.accentTint : Color.clear)
        )
        .overlay(alignment: .leading) {
            if isActive {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 2.5, height: 18)
                    .padding(.leading, 2.5)
                    .accessibilityHidden(true)
            }
        }
        .hoverEffect(.highlight)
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

// MARK: - Native Sibling Sub-Section Row (Zero Gesture Blocking, Instant Jump)

private struct ChapterSidebarSectionRow: View {
    let chapterId: Int
    let section: PreparedSidebarSectionRow
    @Binding var selectedSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    var body: some View {
        let activeSectionId = selectedSectionId ?? store.lastReadSectionId(for: chapterId)
        let isSectionSelected = activeSectionId == section.id

        Button {
            StudioHaptics.selection()
            let wasAlreadySelected = selectedSectionId == section.id
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                if store.activeChapterId != chapterId {
                    store.activeChapterId = chapterId
                }
                if store.activeMode != .reader {
                    store.activeMode = .reader
                }
                selectedSectionId = wasAlreadySelected ? nil : section.id
            }
            if wasAlreadySelected {
                Task { @MainActor in
                    var reselectTx = Transaction()
                    reselectTx.disablesAnimations = true
                    withTransaction(reselectTx) {
                        selectedSectionId = section.id
                    }
                }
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
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(isSectionSelected ? palette.accentTint.opacity(0.75) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel("第 \(section.index + 1) 节：\(section.cleanTitle)")
        .accessibilityHint("轻点跳转至正文对应小节")
        .accessibilityAddTraits(isSectionSelected ? .isSelected : [])
    }
}


// MARK: - Isolated Sidebar Search Leaf (Zero Sidebar Body Re-Evaluation on Tab Switch)

private struct ChapterSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: "搜索章节、小节或主题…",
            accessibilityIdentifier: "chapter-sidebar-search",
            isActiveWorkspace: store.activeMode == .reader
        )
    }
}
