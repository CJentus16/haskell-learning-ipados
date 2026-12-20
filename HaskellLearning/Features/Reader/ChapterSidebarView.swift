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

    private var filterOptions: [EditorialCatalogFilterOption] {
        let unreadCount = max(0, totalChapters - completedCount)
        return [
            EditorialCatalogFilterOption(
                id: ChapterFilterKind.all.rawValue,
                title: ChapterFilterKind.all.label,
                count: totalChapters
            ),
            EditorialCatalogFilterOption(
                id: ChapterFilterKind.bookmarked.rawValue,
                title: ChapterFilterKind.bookmarked.label,
                count: store.bookmarkedChapterIds.count
            ),
            EditorialCatalogFilterOption(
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
        VStack(spacing: 0) {
            EditorialCatalogHeader(
                eyebrow: "LYAH · 精读目录",
                title: "Haskell 函数式精读",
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
                VStack(spacing: 8) {
                    EditorialCatalogSearchBar(
                        text: $searchText,
                        placeholder: "搜索章节、小节或主题…"
                    )

                    EditorialCatalogFilterStrip(
                        options: filterOptions,
                        selection: $activeFilterId
                    )
                }
            }

            HairlineDivider()

            if !repository.isCoreLoaded && repository.chapters.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在载入精读目录…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.folio)
            } else if displayedGroups.isEmpty {
                EditorialEmptyCatalogState(
                    systemImage: "doc.text.magnifyingglass",
                    title: "未找到匹配章节",
                    message: "尝试清除筛选或搜索其他关键词",
                    resetLabel: "重置筛选"
                ) {
                    searchText = ""
                    activeFilterId = ChapterFilterKind.all.rawValue
                }
                .background(palette.folio)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(displayedGroups) { group in
                            stageSection(group)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .background(palette.folio)
            }
        }
        .background(palette.folio)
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

    // MARK: - Stage Section

    private func stageSection(_ group: ChapterStageGroup) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            EditorialCatalogSectionHeader(
                group.stageLabel,
                countText: "\(group.chapters.count) 章"
            )
            .accessibilityAddTraits(.isHeader)

            ForEach(group.chapters) { chapter in
                chapterRowBlock(chapter)
            }
        }
    }

    // MARK: - Chapter Row + Expandable Section Anchors

    private func chapterRowBlock(_ chapter: Chapter) -> some View {
        let isActive = store.activeChapterId == chapter.id
        let isCompleted = store.completedChapterIds.contains(chapter.id)
        let isBookmarked = store.bookmarkedChapterIds.contains(chapter.id)
        let isExpanded = isActive && expandedChapterIds.contains(chapter.id)

        var tags: [String] = ["\(chapter.readingMinutes) 分钟", "\(chapter.sections.count) 节"]
        if isCompleted {
            tags.append("已精读")
        }

        return VStack(alignment: .leading, spacing: 3) {
            EditorialCatalogRow(
                title: chapter.title,
                subtitle: chapter.lyahTitle.isEmpty ? nil : chapter.lyahTitle,
                tags: tags,
                isSelected: isActive,
                action: { selectChapter(chapter) },
                leading: {
                    EditorialCatalogIndexBadge(
                        chapter.formattedNumber,
                        isSelected: isActive,
                        isCompleted: isCompleted
                    )
                },
                trailing: {
                    HStack(spacing: 4) {
                        if isBookmarked {
                            Image(systemName: "bookmark.fill")
                                .font(.caption2)
                                .foregroundStyle(palette.accent)
                                .accessibilityHidden(true)
                        }

                        if isActive && !chapter.sections.isEmpty {
                            Button {
                                toggleExpanded(chapter.id)
                            } label: {
                                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                            .accessibilityLabel(isExpanded ? "折叠本章小节目录" : "展开本章小节目录")
                        }
                    }
                }
            )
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

            // Expandable in-chapter section anchors when active
            if isExpanded && !chapter.sections.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(chapter.sections.enumerated()), id: \.element.id) { index, section in
                        let isSectionSelected = selectedSectionId == section.id
                        Button {
                            store.activeChapterId = chapter.id
                            store.activeMode = .reader
                            selectedSectionId = section.id
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(String(format: "%02d", index + 1))
                                    .font(EditorialFonts.monoBadge)
                                    .foregroundStyle(isSectionSelected ? palette.accent : palette.mutedInk)
                                    .frame(width: 18, alignment: .trailing)

                                Text(section.heading)
                                    .font(EditorialFonts.footnote)
                                    .fontWeight(EditorialFonts.weight(
                                        for: legibilityWeight,
                                        regular: isSectionSelected ? .semibold : .regular,
                                        bold: .bold
                                    ))
                                    .foregroundStyle(isSectionSelected ? palette.accent : palette.secondaryInk)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                Spacer(minLength: 4)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .fill(isSectionSelected ? palette.canvas : Color.clear)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("第 \(index + 1) 节：\(section.heading)")
                        .accessibilityHint("轻点跳转至正文对应小节")
                        .accessibilityAddTraits(isSectionSelected ? .isSelected : [])
                    }
                }
                .padding(.leading, 22)
                .padding(.vertical, 3)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 1)
                        .padding(.leading, 18)
                        .padding(.vertical, 5)
                        .accessibilityHidden(true)
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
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
            withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                _ = expandedChapterIds.insert(chapter.id)
            }
        } else {
            toggleExpanded(chapter.id)
        }
    }

    private func toggleExpanded(_ chapterId: Int) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
            if expandedChapterIds.contains(chapterId) {
                expandedChapterIds.remove(chapterId)
            } else {
                expandedChapterIds.insert(chapterId)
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
