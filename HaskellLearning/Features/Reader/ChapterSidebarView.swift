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

// MARK: - Chapter Sidebar View

public struct ChapterSidebarView: View {
    @Binding private var selectedSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var searchText: String = ""
    @State private var activeFilterId: String = ChapterFilterKind.all.rawValue
    @State private var expandedChapterIds: Set<Int> = []
    @State private var cachedGroups: [ChapterStageGroup] = []

    public init(selectedSectionId: Binding<String?> = .constant(nil)) {
        self._selectedSectionId = selectedSectionId
    }

    private var activeFilter: ChapterFilterKind {
        ChapterFilterKind(rawValue: activeFilterId) ?? .all
    }

    private var completedCount: Int {
        store.completedChapterCount
    }

    private var totalChapters: Int {
        repository.chapters.count
    }

    private var progressFraction: Double {
        guard totalChapters > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completedCount) / Double(totalChapters)))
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

    private var displayedGroups: [ChapterStageGroup] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && activeFilter == .all {
            return repository.chapterStageGroups
        }
        return cachedGroups
    }

    private var filterSignature: String {
        "\(searchText)|\(activeFilterId)|\(repository.chapters.count)|\(store.completedChapterCount)|\(store.bookmarkedChapterIds.count)"
    }

    public var body: some View {
        List {
            // Unified Studio Sidebar Header & Filter Chips
            Section {
                StudioSidebarHeader(
                    subtitle: "Haskell 纯函数式专著",
                    progress: progressFraction
                ) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(palette.verified)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text("\(completedCount)/\(totalChapters)")
                            .font(EditorialFonts.monoNumeral)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("已完成 \(completedCount) 章，共 \(totalChapters) 章")
                } controls: {
                    StudioSidebarFilterStrip(
                        options: filterOptions,
                        selection: $activeFilterId
                    )
                }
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
                            .font(EditorialFonts.captionProse)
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
                            chapterRow(chapter)

                            if isChapterExpanded(chapter) {
                                ForEach(chapter.sections) { section in
                                    sectionOutlineRow(section, in: chapter)
                                }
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
        .studioSidebarStyle(title: "精读")
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "搜索章节、小节或主题…"
        )
        .onAppear {
            expandedChapterIds.insert(store.activeChapterId)
            rebuildFilteredGroups()
        }
        .onChange(of: store.activeChapterId) { _, newChapterId in
            expandedChapterIds.insert(newChapterId)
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

    // MARK: - Chapter Row

    private func isChapterExpanded(_ chapter: Chapter) -> Bool {
        store.activeChapterId == chapter.id
            && expandedChapterIds.contains(chapter.id)
            && !chapter.sections.isEmpty
    }

    private func chapterRow(_ chapter: Chapter) -> some View {
        let isActive = store.activeChapterId == chapter.id
        let isCompleted = store.completedChapterIds.contains(chapter.id)
        let isBookmarked = store.bookmarkedChapterIds.contains(chapter.id)
        let isExpanded = isChapterExpanded(chapter)
        let subtitle = "\(chapter.difficulty) · \(chapter.readingMinutes) 分钟 · \(chapter.sections.count) 节"

        return StudioSidebarRow(
            title: chapter.title,
            subtitle: subtitle,
            isSelected: isActive,
            action: { selectChapter(chapter) }
        ) {
            StudioSidebarIndexBadge(
                chapter.formattedNumber,
                isSelected: isActive,
                isCompleted: isCompleted
            )
        } trailing: {
            HStack(spacing: 6) {
                if isBookmarked {
                    Image(systemName: "bookmark.fill")
                        .font(.caption2)
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                }

                if isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.verified)
                        .accessibilityHidden(true)
                }

                if isActive && !chapter.sections.isEmpty {
                    Button {
                        toggleExpanded(chapter.id)
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isExpanded ? "折叠本章小节目录" : "展开本章小节目录")
                }
            }
        }
        .contextMenu {
            Button {
                store.toggleChapterCompleted(chapter.id, chapterTitle: chapter.title)
            } label: {
                Label(
                    isCompleted ? "取消已读标记" : "标记本章已读",
                    systemImage: isCompleted ? "xmark.circle" : "checkmark.circle"
                )
            }

            Button {
                store.toggleChapterBookmarked(chapter.id)
            } label: {
                Label(
                    isBookmarked ? "取消收藏" : "收藏本章",
                    systemImage: isBookmarked ? "bookmark.slash" : "bookmark"
                )
            }

            Divider()

            Button {
                openWindow(id: "chapter-window", value: chapter.id)
            } label: {
                Label("在新窗口打开", systemImage: "macwindow.badge.plus")
            }
        }
        .accessibilityLabel(
            chapterAccessibilityLabel(
                chapter: chapter,
                isCompleted: isCompleted,
                isBookmarked: isBookmarked
            )
        )
        .accessibilityHint("轻点阅读本章，长按或右键打开章节操作菜单")
    }

    // MARK: - In-Chapter Section Outline Row (Zero Raw Backticks)

    private func sectionOutlineRow(_ section: ChapterSection, in chapter: Chapter) -> some View {
        let isSectionSelected = selectedSectionId == section.id

        return Button {
            store.activeChapterId = chapter.id
            store.activeMode = .reader
            selectedSectionId = section.id
        } label: {
            HStack(alignment: .center, spacing: 8) {
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(isSectionSelected ? palette.accent : palette.hairline)
                    .frame(width: 2, height: 14)
                    .accessibilityHidden(true)

                EditorialInlineText(
                    section.heading,
                    font: EditorialFonts.footnote.weight(EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSectionSelected ? .semibold : .regular,
                        bold: .bold
                    )),
                    color: isSectionSelected ? palette.accent : palette.secondaryInk,
                    codePointSize: 12,
                    lineSpacing: 1.5,
                    lineLimit: 2,
                    showCodeBackground: false
                )

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(isSectionSelected ? palette.accentTint.opacity(0.65) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 1, leading: 26, bottom: 1, trailing: 10))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("小节：\(section.heading)")
        .accessibilityHint("轻点跳转至正文对应小节")
        .accessibilityAddTraits(isSectionSelected ? .isSelected : [])
    }

    // MARK: - Filtering & Actions

    private func rebuildFilteredGroups() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filter = activeFilter

        if query.isEmpty && filter == .all {
            cachedGroups = repository.chapterStageGroups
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

    private func selectChapter(_ chapter: Chapter) {
        let changingChapter = store.activeChapterId != chapter.id
        store.activeChapterId = chapter.id
        store.activeMode = .reader
        if changingChapter {
            selectedSectionId = nil
            if reduceMotion {
                expandedChapterIds.insert(chapter.id)
            } else {
                withAnimation(EditorialMotion.snappy) {
                    _ = expandedChapterIds.insert(chapter.id)
                }
            }
        } else {
            toggleExpanded(chapter.id)
        }
    }

    private func toggleExpanded(_ chapterId: Int) {
        if reduceMotion {
            if expandedChapterIds.contains(chapterId) {
                expandedChapterIds.remove(chapterId)
            } else {
                expandedChapterIds.insert(chapterId)
            }
        } else {
            withAnimation(EditorialMotion.snappy) {
                if expandedChapterIds.contains(chapterId) {
                    expandedChapterIds.remove(chapterId)
                } else {
                    expandedChapterIds.insert(chapterId)
                }
            }
        }
    }

    private func chapterAccessibilityLabel(
        chapter: Chapter,
        isCompleted: Bool,
        isBookmarked: Bool
    ) -> String {
        var parts: [String] = [
            "第 \(chapter.id) 章",
            chapter.title,
            "预计阅读 \(chapter.readingMinutes) 分钟"
        ]
        if isCompleted { parts.append("已精读") }
        if isBookmarked { parts.append("已收藏") }
        return parts.joined(separator: "，")
    }
}
