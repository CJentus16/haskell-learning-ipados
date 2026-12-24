import Foundation
import QuartzCore
import SwiftUI
import UIKit

// MARK: - Chapter Sidebar View (120fps Opaque Flat ScrollView + Isolated Per-Row State)

public struct ChapterSidebarView: View {
    // Kept as a non-tracking `let` solely for backwards-compatible initializer parity;
    // section navigation commits directly via `store.requestReaderScroll(chapterId:anchorId:)`.
    private let legacySelectedSectionId: Binding<String?>

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var searchText: String = ""
    @State private var activeFilterId: String = ChapterFilterKind.all.rawValue
    @State private var cachedFilteredGroups: [PreparedSidebarStageGroup] = []
    @State private var selectionStore = ChapterSidebarSelectionStore()

    public init(selectedSectionId: Binding<String?> = .constant(nil)) {
        self.legacySelectedSectionId = selectedSectionId
    }

    private var activeFilter: ChapterFilterKind {
        ChapterFilterKind(rawValue: activeFilterId) ?? .all
    }

    private var isUnfiltered: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && activeFilter == .all
    }

    private var basePreparedGroups: [PreparedSidebarStageGroup] {
        ChapterSidebarPreparedIndexCache.groups(
            from: repository.chapterStageGroups,
            chapterCount: repository.chapters.count,
            fontScale: fontScale,
            isHighContrast: palette.isHighContrast
        )
    }

    private var displayedGroups: [PreparedSidebarStageGroup] {
        if isUnfiltered {
            return basePreparedGroups
        }
        return cachedFilteredGroups
    }

    /// Deliberately avoids reading `store.completedChapterCount` or `store.bookmarkedChapterIds`
    /// while unfiltered so bookmark/completion/font-scale updates never trigger redundant filter tasks.
    private var filterSignature: String {
        if isUnfiltered {
            return "all"
        }
        let baseSig = "\(repository.chapters.count)|\(fontScale.rawValue)|\(palette.isHighContrast)"
        return "\(searchText)|\(activeFilterId)|\(baseSig)|\(store.completedChapterCount)|\(store.bookmarkedChapterIds.count)"
    }

    private var prewarmSignature: String {
        "\(repository.chapters.count)|\(palette.isHighContrast)"
    }

    public var body: some View {
        let groups = displayedGroups
        let firstGroupId = groups.first?.id

        VStack(spacing: 0) {
            pinnedSearchHeader
            HairlineDivider()
            sidebarScrollContent(groups: groups, firstGroupId: firstGroupId)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground.ignoresSafeArea())
        .onAppear {
            selectionStore.updateChapterOrderIndex(from: basePreparedGroups)
        }
        .onChange(of: repository.chapters.count) { _, _ in
            selectionStore.updateChapterOrderIndex(from: basePreparedGroups)
        }
        .task(id: prewarmSignature) {
            await prewarmOtherFontScales()
        }
        .task(id: filterSignature) {
            await performDebouncedFilterRebuild()
        }
    }

    // Pinned top header keeps `StudioLiquidFilterChipBar` (offscreen `.mask`, nested horizontal
    // `ScrollView`, and `.onGeometryChange`) completely outside the vertical scrolling TOC!
    private var pinnedSearchHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            ChapterSidebarSearchBar(text: $searchText)

            ChapterSidebarHeaderPanel(
                totalChapters: repository.chapters.count,
                activeFilterId: $activeFilterId
            )
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private func sidebarScrollContent(
        groups: [PreparedSidebarStageGroup],
        firstGroupId: String?
    ) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !repository.isCoreLoaded && groups.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(palette.accent)
                        Text("正在载入精读目录…")
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 28)
                } else if groups.isEmpty {
                    StudioSidebarEmptyState(
                        systemImage: "doc.text.magnifyingglass",
                        title: "未找到匹配章节",
                        message: "",
                        resetLabel: "重置筛选"
                    ) {
                        searchText = ""
                        activeFilterId = ChapterFilterKind.all.rawValue
                    }
                } else {
                    ForEach(groups) { group in
                        let isFirstGroup = (group.id == firstGroupId)
                        ChapterSidebarStageHeaderLeaf(
                            stageLabel: group.stageLabel,
                            countText: group.countText,
                            palette: palette,
                            fontScale: fontScale
                        )
                        .equatable()
                        .padding(.horizontal, 14)
                        .padding(.top, isFirstGroup ? 6 : 14)
                        .padding(.bottom, 6)

                        ForEach(group.chapters) { chapterMeta in
                            ChapterSidebarChapterBlock(
                                meta: chapterMeta,
                                rowState: selectionStore.chapterState(
                                    for: chapterMeta.id,
                                    hasSections: chapterMeta.hasSections
                                ),
                                statusState: selectionStore.statusState(for: chapterMeta.id),
                                selectionStore: selectionStore,
                                actionRouter: selectionStore.actionRouter,
                                palette: palette,
                                fontScale: fontScale,
                                legibilityWeight: legibilityWeight,
                                reduceMotion: reduceMotion
                            )
                            .padding(.bottom, 2)
                        }
                    }
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 24)
            .background {
                ChapterSidebarScrollViewVisibilityProbe(
                    helper: selectionStore.scrollHelper,
                    backgroundUIColor: UIColor(palette.sidebarBackground)
                )
            }
        }
        .background(palette.sidebarBackground)
        .scrollDismissesKeyboard(.interactively)
        .background {
            // Isolated zero-layout observers keep `store.activeChapterId`,
            // `store.completedChapterIds`, `store.bookmarkedChapterIds`, and
            // `store.lastReadSectionIdByChapter` completely out of `ChapterSidebarView.body`.
            ChapterSidebarActiveChapterObserver(selectionStore: selectionStore)
            ChapterSidebarStatusSyncObserver(selectionStore: selectionStore)
            ChapterSidebarLastReadSyncObserver(selectionStore: selectionStore)
        }
    }

    private func prewarmOtherFontScales() async {
        let stageGroups = repository.chapterStageGroups
        let chapterCount = repository.chapters.count
        guard !stageGroups.isEmpty else { return }
        let activeScale = fontScale
        let highContrast = palette.isHighContrast
        // Wait calmly past initial launch paint before prewarming the other 2 font scales off-main-thread.
        try? await Task.sleep(nanoseconds: 950_000_000)
        guard !Task.isCancelled else { return }
        await Task.detached(priority: .utility) {
            ChapterSidebarPreparedIndexCache.prewarmOtherScales(
                stageGroups: stageGroups,
                chapterCount: chapterCount,
                activeFontScale: activeScale,
                isHighContrast: highContrast
            )
        }.value
    }

    private func performDebouncedFilterRebuild() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            try? await Task.sleep(nanoseconds: 90_000_000)
            guard !Task.isCancelled else { return }
        }
        rebuildFilteredGroups()
    }

    private func rebuildFilteredGroups() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filter = activeFilter

        if query.isEmpty && filter == .all {
            if !cachedFilteredGroups.isEmpty {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    cachedFilteredGroups = []
                }
            }
            return
        }

        let bookmarked = store.bookmarkedChapterIds
        let completed = store.completedChapterIds
        let sourceGroups = basePreparedGroups

        var filtered: [PreparedSidebarStageGroup] = []
        filtered.reserveCapacity(sourceGroups.count)

        for group in sourceGroups {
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
                return chapter.searchHaystack.contains(query)
            }

            if !matched.isEmpty {
                filtered.append(
                    PreparedSidebarStageGroup(
                        id: group.id,
                        stageLabel: group.stageLabel,
                        countText: "\(matched.count) 章",
                        chapters: matched
                    )
                )
            }
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            cachedFilteredGroups = filtered
        }
    }
}

// MARK: - Isolated Zero-Layout Store Observers

private struct ChapterSidebarActiveChapterObserver: View {
    let selectionStore: ChapterSidebarSelectionStore

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let activeChapterId = store.activeChapterId
        let scrollRequestNonce = store.readerScrollRequest?.nonce

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.actionRouter.bind(
                    store: store,
                    reduceMotion: reduceMotion,
                    openChapterWindow: { chapterId in
                        openWindow(id: "chapter-window", value: chapterId)
                    }
                )
                selectionStore.syncInitialStateIfNeeded(
                    activeChapterId: activeChapterId,
                    pendingRequest: store.readerScrollRequest
                )
            }
            .onChange(of: reduceMotion) { _, newValue in
                selectionStore.actionRouter.reduceMotion = newValue
            }
            .onChange(of: activeChapterId) { _, newChapterId in
                selectionStore.syncExternalActiveChapter(newChapterId)
            }
            .onChange(of: scrollRequestNonce) { _, _ in
                if let request = store.readerScrollRequest {
                    selectionStore.syncExternalScrollRequest(request)
                }
            }
    }
}

/// Isolated leaf observing ONLY `store.activeMode == .reader` so `ChapterSidebarView.body`
/// never reads `store.activeMode`, while directly hiding/showing the opaque `UIScrollView`
/// inside `CATransaction` so it can never bleed over sibling keep-alive sidebars on iPadOS 17+.
private struct ChapterSidebarScrollViewVisibilityProbe: View {
    let helper: SidebarScrollAnchorHelper
    let backgroundUIColor: UIColor

    @Environment(AppStateStore.self) private var store

    var body: some View {
        SidebarScrollViewProbe(
            helper: helper,
            backgroundUIColor: backgroundUIColor,
            isActive: store.activeMode == .reader
        )
    }
}

private struct SidebarScrollViewProbe: UIViewRepresentable {
    let helper: SidebarScrollAnchorHelper
    let backgroundUIColor: UIColor
    let isActive: Bool

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.helper = helper
        view.backgroundUIColor = backgroundUIColor
        view.isActiveSlot = isActive
        view.isHidden = true
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.helper = helper
        uiView.backgroundUIColor = backgroundUIColor
        uiView.isActiveSlot = isActive
        uiView.attachIfNeeded()
        uiView.applyOpaqueScrollStyle()
    }

    final class ProbeView: UIView {
        weak var helper: SidebarScrollAnchorHelper?
        var backgroundUIColor: UIColor = .systemBackground
        var isActiveSlot: Bool = true

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
            applyOpaqueScrollStyle()
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            attachIfNeeded()
            applyOpaqueScrollStyle()
        }

        func applyOpaqueScrollStyle() {
            guard let scrollView = helper?.scrollView else { return }
            scrollView.backgroundColor = backgroundUIColor
            if !scrollView.isOpaque {
                scrollView.isOpaque = true
            }
            if scrollView.delaysContentTouches {
                scrollView.delaysContentTouches = false
            }
            if !scrollView.canCancelContentTouches {
                scrollView.canCancelContentTouches = true
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let shouldHide = !isActiveSlot
            if scrollView.isHidden != shouldHide {
                scrollView.isHidden = shouldHide
            }
            let targetAlpha: CGFloat = isActiveSlot ? 1.0 : 0.0
            if scrollView.alpha != targetAlpha {
                scrollView.alpha = targetAlpha
            }
            CATransaction.commit()
        }

        func attachIfNeeded() {
            guard let helper, helper.scrollView == nil else { return }
            var cursor = superview
            while let current = cursor {
                if let scrollView = current as? UIScrollView {
                    helper.scrollView = scrollView
                    applyOpaqueScrollStyle()
                    DispatchQueue.main.async { [weak helper] in
                        helper?.flushPendingSnapIfReady()
                    }
                    return
                }
                cursor = current.superview
            }
        }
    }
}

private struct ChapterSidebarStatusSyncObserver: View {
    let selectionStore: ChapterSidebarSelectionStore
    @Environment(AppStateStore.self) private var store

    var body: some View {
        let completedIds = store.completedChapterIds
        let bookmarkedIds = store.bookmarkedChapterIds

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.syncChapterStatuses(
                    completedIds: completedIds,
                    bookmarkedIds: bookmarkedIds
                )
            }
            .onChange(of: completedIds) { _, newCompleted in
                selectionStore.syncChapterStatuses(
                    completedIds: newCompleted,
                    bookmarkedIds: store.bookmarkedChapterIds
                )
            }
            .onChange(of: bookmarkedIds) { _, newBookmarked in
                selectionStore.syncChapterStatuses(
                    completedIds: store.completedChapterIds,
                    bookmarkedIds: newBookmarked
                )
            }
    }
}

private struct ChapterSidebarLastReadSyncObserver: View {
    let selectionStore: ChapterSidebarSelectionStore
    @Environment(AppStateStore.self) private var store

    var body: some View {
        let lastReadMap = store.lastReadSectionIdByChapter

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.syncLastReadSections(lastReadMap, isInitialSync: true)
            }
            .onChange(of: lastReadMap) { _, newMap in
                selectionStore.syncLastReadSections(newMap, isInitialSync: false)
            }
    }
}

// MARK: - Calm Lightweight Sidebar Header (120fps Liquid Filter Chip Bar)

private struct ChapterSidebarHeaderPanel: View {
    let totalChapters: Int
    @Binding var activeFilterId: String

    @Environment(AppStateStore.self) private var store

    var body: some View {
        let completedCount = store.completedChapterCount
        let bookmarkedCount = store.bookmarkedChapterIds.count
        let unreadCount = max(0, totalChapters - completedCount)

        // Pure-GPU 120fps liquid-glide filter chips (全部 | 已收藏 | 未读, ZERO matchedGeometryEffect)
        StudioLiquidFilterChipBar(
            items: ChapterFilterKind.allCases,
            selection: activeFilterId,
            title: \.label,
            badgeCount: { kind in
                switch kind {
                case .all: return totalChapters
                case .bookmarked: return bookmarkedCount
                case .unread: return unreadCount
                }
            },
            accessibilityId: { "chapter_filter_\($0.rawValue)" },
            onSelect: { kind in
                guard activeFilterId != kind.rawValue else { return }
                activeFilterId = kind.rawValue
            }
        )
        .padding(.vertical, 2)
    }
}

// MARK: - Stage Section & Per-Chapter Isolated Block

/// Zero-`@Environment`, single-pass stage section header (no `.minimumScaleFactor` double-pass text fitting).
private struct ChapterSidebarStageHeaderLeaf: View, Equatable {
    let stageLabel: String
    let countText: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        Text(stageLabel)
            .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
            .foregroundStyle(palette.mutedInk)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Observes ONLY its own `ChapterRowState` leaf box (`isSelected`, `isExpanded`).
/// Tapping another chapter never touches this block unless it is the outgoing or incoming chapter.
private struct ChapterSidebarChapterBlock: View {
    let meta: PreparedSidebarChapterMeta
    let rowState: ChapterRowState
    let statusState: ChapterStatusState
    let selectionStore: ChapterSidebarSelectionStore
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let isSelected = rowState.isSelected
        let isExpanded = rowState.isExpanded
        let selectPulseTrigger = rowState.selectPulseTrigger

        VStack(alignment: .leading, spacing: 0) {
            ChapterSidebarChapterRow(
                meta: meta,
                isSelected: isSelected,
                isExpanded: isExpanded,
                selectPulseTrigger: selectPulseTrigger,
                statusState: statusState,
                actionRouter: actionRouter,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
            .padding(.horizontal, 8)

            if isExpanded && meta.hasSections {
                ChapterSidebarSectionList(
                    chapterId: meta.id,
                    sections: meta.sections,
                    selectionStore: selectionStore,
                    actionRouter: actionRouter,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight,
                    reduceMotion: reduceMotion
                )
                .transition(reduceMotion ? .identity : .opacity)
            }
        }
    }
}

// MARK: - Equatable Chapter Row + Isolated Status Leaves

private struct ChapterSidebarChapterRow: View, Equatable {
    let meta: PreparedSidebarChapterMeta
    let isSelected: Bool
    let isExpanded: Bool
    let selectPulseTrigger: Int
    let statusState: ChapterStatusState
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.meta == rhs.meta
            && lhs.isSelected == rhs.isSelected
            && lhs.isExpanded == rhs.isExpanded
            && lhs.selectPulseTrigger == rhs.selectPulseTrigger
            && lhs.statusState === rhs.statusState
            && lhs.actionRouter === rhs.actionRouter
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            Button {
                actionRouter.selectChapter(id: meta.id, hasSections: meta.hasSections)
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    ChapterSidebarNumberBadge(
                        numberText: meta.numberText,
                        isSelected: isSelected,
                        statusState: statusState,
                        palette: palette
                    )

                    ChapterSidebarChapterTitleColumn(
                        title: meta.title,
                        subtitle: meta.subtitle,
                        accessibilitySummary: meta.accessibilitySummary,
                        isSelected: isSelected,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight
                    )
                    .equatable()

                    ChapterSidebarStatusBadges(
                        chapterId: meta.id,
                        statusState: statusState,
                        palette: palette,
                        reduceMotion: reduceMotion
                    )
                }
                .padding(.leading, 9)
                .padding(.trailing, (isSelected && meta.hasSections) ? 0 : 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.78))
            .accessibilityHint("轻点阅读本章，长按或右键打开章节操作菜单")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if isSelected && meta.hasSections {
                Button {
                    actionRouter.toggleExpand(chapterId: meta.id, hasSections: meta.hasSections)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.72))
                .accessibilityLabel(isExpanded ? "折叠本章小节目录" : "展开本章小节目录")
            }
        }
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(SidebarOpaqueColors.selectedRowFill(isHighContrast: palette.isHighContrast))
            }
        }
        .overlay(alignment: .leading) {
            ZStack {
                StudioSidebarSelectionRail(
                    isSelected: isSelected,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent,
                    palette: palette
                )
                if selectPulseTrigger > 0 && !reduceMotion {
                    StudioSidebarSelectPulse(
                        trigger: selectPulseTrigger,
                        reduceMotion: reduceMotion,
                        accentColor: palette.accent,
                        palette: palette
                    )
                }
            }
            .padding(.leading, 2.5)
        }
        .contextMenu {
            ChapterSidebarContextMenuContent(
                meta: meta,
                statusState: statusState,
                actionRouter: actionRouter
            )
        }
    }
}

private struct ChapterSidebarChapterTitleColumn: View, Equatable {
    let title: String
    let subtitle: String
    let accessibilitySummary: String
    let isSelected: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        Text(title)
            .font(
                EditorialFonts.scaled(
                    14,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ),
                    scale: fontScale
                )
            )
            .foregroundStyle(isSelected ? palette.accent : palette.ink)
            .lineSpacing(1.5)
            .lineLimit(2)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)
    }
}

/// Tiny leaf observing ONLY `statusState.isCompleted` for the chapter numeral pill.
private struct ChapterSidebarNumberBadge: View {
    let numberText: String
    let isSelected: Bool
    let statusState: ChapterStatusState
    let palette: EditorialPalette

    var body: some View {
        let isCompleted = statusState.isCompleted

        Text(numberText)
            .font(EditorialFonts.monoNumeral)
            .fontWeight(.semibold)
            .foregroundStyle(
                isSelected
                    ? palette.accentForeground
                    : (isCompleted ? palette.verified : palette.mutedInk)
            )
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent
                            : (isCompleted
                                ? SidebarOpaqueColors.completedBadgeFill(isHighContrast: palette.isHighContrast)
                                : palette.linen)
                    )
            )
            .accessibilityHidden(true)
    }
}

/// Tiny leaf observing ONLY this chapter's bookmark/completion flags so toggling status never
/// rebuilds chapter titles or expanded section lists.
private struct ChapterSidebarStatusBadges: View {
    let chapterId: Int
    let statusState: ChapterStatusState
    let palette: EditorialPalette
    let reduceMotion: Bool

    var body: some View {
        let isBookmarked = statusState.isBookmarked
        let isCompleted = statusState.isCompleted

        if isBookmarked || isCompleted {
            HStack(spacing: 5) {
                if isBookmarked {
                    StudioBookmarkGlyph(
                        isBookmarked: isBookmarked,
                        size: 11,
                        reduceMotion: reduceMotion
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("已收藏")
                }

                if isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.verified)
                        .symbolEffect(.bounce, value: isCompleted)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityLabel("已精读")
                }
            }
        }
    }
}

private struct ChapterSidebarContextMenuContent: View {
    let meta: PreparedSidebarChapterMeta
    let statusState: ChapterStatusState
    let actionRouter: ChapterSidebarActionRouter

    var body: some View {
        let isCompleted = statusState.isCompleted
        let isBookmarked = statusState.isBookmarked

        Button {
            actionRouter.toggleCompleted(chapterId: meta.id, title: meta.title)
        } label: {
            Label(
                isCompleted ? "取消已精读标记" : "标记本章已精读",
                systemImage: isCompleted ? "xmark.circle" : "checkmark.circle"
            )
        }

        Button {
            actionRouter.toggleBookmarked(chapterId: meta.id, numberText: meta.numberText)
        } label: {
            Label(
                isBookmarked ? "取消收藏" : "收藏本章",
                systemImage: isBookmarked ? "bookmark.slash" : "bookmark"
            )
        }

        Divider()

        Button {
            actionRouter.openInNewWindow(chapterId: meta.id)
        } label: {
            Label("在新窗口打开", systemImage: "macwindow.badge.plus")
        }
    }
}

// MARK: - Precomputed Equatable Section List & Rows (Zero Markdown Parsing, Zero `.fixedSize`)

private struct ChapterSidebarSectionList: View {
    let chapterId: Int
    let sections: [PreparedSidebarSectionMeta]
    let selectionStore: ChapterSidebarSelectionStore
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(sections) { section in
                ChapterSidebarSectionRow(
                    chapterId: chapterId,
                    section: section,
                    rowState: selectionStore.sectionState(
                        chapterId: chapterId,
                        sectionId: section.id
                    ),
                    actionRouter: actionRouter,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight,
                    reduceMotion: reduceMotion
                )
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.top, 2)
        .padding(.bottom, 4)
    }
}

private struct ChapterSidebarSectionRow: View {
    let chapterId: Int
    let section: PreparedSidebarSectionMeta
    let rowState: SectionRowState
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let isActive = rowState.isActive

        Button {
            actionRouter.selectSection(chapterId: chapterId, sectionId: section.id)
        } label: {
            ChapterSidebarSectionRowContent(
                section: section,
                isActive: isActive,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight
            )
            .equatable()
        }
        .buttonStyle(ReaderQuietPressButtonStyle(pressedOpacity: 0.78))
        .accessibilityLabel(section.accessibilityLabel)
        .accessibilityHint("轻点跳转至正文对应小节")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

private struct ChapterSidebarSectionRowContent: View, Equatable {
    let section: PreparedSidebarSectionMeta
    let isActive: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.section == rhs.section
            && lhs.isActive == rhs.isActive
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        HStack(alignment: .center, spacing: 7) {
            Capsule(style: .continuous)
                .fill(
                    isActive
                        ? palette.accent
                        : SidebarOpaqueColors.inactiveSectionRail(isHighContrast: palette.isHighContrast)
                )
                .frame(width: isActive ? 2.5 : 1.5, height: 18)
                .accessibilityHidden(true)

            Text(section.indexText)
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(isActive ? palette.accent : palette.mutedInk)
                .frame(minWidth: 16, alignment: .leading)
                .accessibilityHidden(true)

            Group {
                if section.hasInlineMarkdown {
                    Text(section.attributedTitle)
                } else {
                    Text(section.cleanTitle)
                }
            }
            .font(
                EditorialFonts.scaled(
                    12.5,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isActive ? .semibold : .regular,
                        bold: .bold
                    ),
                    scale: fontScale
                )
            )
            .foregroundStyle(isActive ? palette.accent : palette.secondaryInk)
            .lineSpacing(1.5 * fontScale.scaleMultiplier)
            .lineLimit(2)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background {
            if isActive {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(SidebarOpaqueColors.activeSectionFill(isHighContrast: palette.isHighContrast))
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Isolated Sidebar Search Leaf (Zero Sidebar Body Re-Evaluation on Tab Switch)

private struct ChapterSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: "搜索章节或主题",
            accessibilityIdentifier: "chapter-sidebar-search",
            isActiveWorkspace: store.activeMode == .reader
        )
    }
}
