import SwiftUI

// MARK: - Sidebar Filter

private enum ChapterSidebarFilter: String, CaseIterable, Identifiable {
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

// MARK: - Stage Group Model

private struct ChapterStageGroup: Identifiable {
    let stage: String
    let stageLabel: String
    let chapters: [Chapter]

    var id: String { stage }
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
    @State private var activeFilter: ChapterSidebarFilter = .all
    @State private var expandedChapterIds: Set<Int> = []
    @FocusState private var isSearchFocused: Bool

    public init(selectedSectionId: Binding<String?> = .constant(nil)) {
        self._selectedSectionId = selectedSectionId
    }

    private var completedCount: Int {
        store.completedChapterIds.count
    }

    private var totalChapters: Int {
        max(repository.chapters.count, 14)
    }

    private var progressFraction: Double {
        guard totalChapters > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completedCount) / Double(totalChapters)))
    }

    private var filteredChapters: [Chapter] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return repository.chapters.filter { chapter in
            switch activeFilter {
            case .all:
                break
            case .bookmarked:
                guard store.bookmarkedChapterIds.contains(chapter.id) else { return false }
            case .unread:
                guard !store.completedChapterIds.contains(chapter.id) else { return false }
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
    }

    private var groupedStages: [ChapterStageGroup] {
        var order: [String] = []
        var labels: [String: String] = [:]
        var buckets: [String: [Chapter]] = [:]

        for chapter in filteredChapters {
            if buckets[chapter.stage] == nil {
                order.append(chapter.stage)
                labels[chapter.stage] = chapter.stageLabel
                buckets[chapter.stage] = []
            }
            buckets[chapter.stage, default: []].append(chapter)
        }

        return order.map { stage in
            ChapterStageGroup(
                stage: stage,
                stageLabel: labels[stage] ?? stage,
                chapters: buckets[stage] ?? []
            )
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            sidebarHeader
            HairlineDivider()

            if !repository.isCoreLoaded && repository.chapters.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("正在载入 14 章精读目录…")
                        .font(EditorialFonts.captionProse)
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas)
            } else if groupedStages.isEmpty {
                emptySearchState
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(groupedStages) { group in
                            stageSection(group)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 14)
                    .padding(.bottom, 28)
                }
                .background(palette.canvas)
            }
        }
        .background(palette.canvas)
        .onAppear {
            expandedChapterIds.insert(store.activeChapterId)
        }
        .onChange(of: store.activeChapterId) { _, newChapterId in
            expandedChapterIds.insert(newChapterId)
        }
    }

    // MARK: - Header & Search

    private var sidebarHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Editorial masthead & reading progress
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LYAH · 精读目录")
                        .font(EditorialFonts.monoNumeral)
                        .foregroundStyle(palette.accent)
                    Text("Haskell 函数式精读")
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(palette.ink)
                }

                Spacer(minLength: 6)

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
            }

            // Hairline completion progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.hairline)
                    Capsule()
                        .fill(palette.verified)
                        .frame(width: max(0, geo.size.width * CGFloat(progressFraction)))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: progressFraction)
                }
            }
            .frame(height: 3)
            .accessibilityHidden(true)

            // Search Field
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.footnote)
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                TextField("搜索章节、小节或主题…", text: $searchText)
                    .font(EditorialFonts.captionProse)
                    .foregroundStyle(palette.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .focused($isSearchFocused)
                    .accessibilityLabel("搜索章节或小节")

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("清除搜索内容")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                    .strokeBorder(
                        isSearchFocused ? palette.accent : palette.hairline,
                        lineWidth: isSearchFocused ? 1.25 : 1
                    )
            )

            // Filter Strip
            HStack(spacing: 6) {
                ForEach(ChapterSidebarFilter.allCases) { filter in
                    let isSelected = activeFilter == filter
                    Button {
                        if reduceMotion {
                            activeFilter = filter
                        } else {
                            withAnimation(.easeOut(duration: 0.16)) {
                                activeFilter = filter
                            }
                        }
                    } label: {
                        Text(filterLabel(for: filter))
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .fill(isSelected ? palette.accentTint : palette.folio)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.accent.opacity(0.45) : palette.hairline,
                                        lineWidth: palette.isHighContrast ? 1.25 : 0.75
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("筛选：\(filter.label)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(palette.canvas)
    }

    private func filterLabel(for filter: ChapterSidebarFilter) -> String {
        switch filter {
        case .all:
            return "全部 \(repository.chapters.count)"
        case .bookmarked:
            return "收藏 \(store.bookmarkedChapterIds.count)"
        case .unread:
            let unread = max(0, repository.chapters.count - store.completedChapterIds.count)
            return "未读 \(unread)"
        }
    }

    // MARK: - Stage Section

    private func stageSection(_ group: ChapterStageGroup) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(group.stageLabel)
                    .font(EditorialFonts.monoBadge)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 1)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 2)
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

        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 10) {
                // Active indicator & chapter number + 6pt Sage completion dot
                VStack(alignment: .center, spacing: 5) {
                    Text(chapter.formattedNumber)
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(isActive ? .semibold : .regular)
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk)

                    if isCompleted {
                        Circle()
                            .fill(palette.verified)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                    } else {
                        Circle()
                            .strokeBorder(palette.hairline, lineWidth: 1)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: 22)
                .padding(.top, 2)

                // Title & metadata
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(chapter.title)
                            .font(EditorialFonts.captionProse)
                            .fontWeight(
                                EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isActive ? .semibold : .medium,
                                    bold: .bold
                                )
                            )
                            .foregroundStyle(isActive ? palette.ink : palette.ink.opacity(0.92))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 4)

                        if isBookmarked {
                            Image(systemName: "bookmark.fill")
                                .font(.caption2)
                                .foregroundStyle(palette.accent)
                                .accessibilityHidden(true)
                        }
                    }

                    HStack(spacing: 8) {
                        Text("\(chapter.readingMinutes) 分钟")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.mutedInk)

                        Text("·")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)

                        Text("\(chapter.sections.count) 节")
                            .font(EditorialFonts.monoBadge)
                            .foregroundStyle(palette.mutedInk)

                        if isCompleted {
                            Text("· 已精读")
                                .font(EditorialFonts.monoBadge)
                                .foregroundStyle(palette.verified)
                        }

                        Spacer(minLength: 4)

                        if isActive && !chapter.sections.isEmpty {
                            Button {
                                toggleExpanded(chapter.id)
                            } label: {
                                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .frame(width: 24, height: 22)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                            .accessibilityLabel(isExpanded ? "折叠本章小节目录" : "展开本章小节目录")
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                    .fill(isActive ? palette.accentTint : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous)
                    .strokeBorder(
                        isActive ? palette.accent.opacity(palette.isHighContrast ? 0.65 : 0.30) : Color.clear,
                        lineWidth: palette.isHighContrast ? 1.25 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius + 2, style: .continuous))
            .onTapGesture {
                selectChapter(chapter)
            }
            .hoverEffect(.highlight)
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
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                chapterAccessibilityLabel(
                    chapter: chapter,
                    isCompleted: isCompleted,
                    isBookmarked: isBookmarked
                )
            )
            .accessibilityHint("轻点阅读本章，长按或右键打开章节操作菜单")
            .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)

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
                                    .fontWeight(isSectionSelected ? .semibold : .regular)
                                    .foregroundStyle(isSectionSelected ? palette.accent : palette.secondaryInk)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                Spacer(minLength: 4)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                                    .fill(isSectionSelected ? palette.folio : Color.clear)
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
                .padding(.vertical, 4)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 1)
                        .padding(.leading, 18)
                        .padding(.vertical, 6)
                        .accessibilityHidden(true)
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: - Empty Search State

    private var emptySearchState: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.title2)
                .foregroundStyle(palette.mutedInk)
            Text("未找到匹配章节")
                .font(EditorialFonts.cardTitle)
                .foregroundStyle(palette.ink)
            Text("尝试清除筛选或搜索其他关键词")
                .font(EditorialFonts.footnote)
                .foregroundStyle(palette.secondaryInk)

            Button("重置筛选") {
                searchText = ""
                activeFilter = .all
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
        .background(palette.canvas)
    }

    // MARK: - Actions

    private func selectChapter(_ chapter: Chapter) {
        let changingChapter = store.activeChapterId != chapter.id
        store.activeChapterId = chapter.id
        store.activeMode = .reader
        if changingChapter {
            selectedSectionId = nil
            if reduceMotion {
                expandedChapterIds.insert(chapter.id)
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    expandedChapterIds.insert(chapter.id)
                }
            }
        } else {
            toggleExpanded(chapter.id)
        }
    }

    private func toggleExpanded(_ chapterId: Int) {
        let update = {
            if expandedChapterIds.contains(chapterId) {
                expandedChapterIds.remove(chapterId)
            } else {
                expandedChapterIds.insert(chapterId)
            }
        }
        if reduceMotion {
            update()
        } else {
            withAnimation(.easeOut(duration: 0.18)) {
                update()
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
